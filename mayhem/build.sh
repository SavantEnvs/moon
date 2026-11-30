#!/usr/bin/env bash
# mayhem/build.sh — build moon's native Lua modules + the fuzz harnesses and the self-test oracle.
#
# Upstream builds with premake5 (not in the image; its `build` action also runs `git pull`), so this
# compiles the same sources the premake `lua` and `lualib`/`crypt`/`pb`/`mongo` projects compile,
# with the same defines (MAKE_LIB, LUA_USE_LINUX, ASIO_STANDALONE), minus MOON_ENABLE_MIMALLOC
# (the mimalloc submodule is not part of the checkout; moon::buffer falls back to new/delete).
# Re-runnable and offline: every input is in the checkout; outputs go to mayhem/build/ (gitignored
# by upstream's `build/` rule) and /mayhem/<target>{,-standalone}.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
export CC CXX
cd "$SRC"

TARGETS="fuzz_seri_unpack fuzz_http_parse fuzz_json_decode fuzz_bson_decode fuzz_mongo_reply
         fuzz_crypt_decode fuzz_buffer_unpack fuzz_kcp_input fuzz_pb_decode fuzz_scram_server
         fuzz_navmesh_load"

C_SRCS="third/lua/onelua.c third/yyjson/yyjson.c third/kcp/ikcp.c third/fastlz/fastlz.c
        third/lmongo/lua-bson.c third/lmongo/lua-mongo.c third/lcrypt/lua-crypt.c third/lcrypt/lsha1.c
        third/pb/pb.c"
CXX_SRCS="src/lualib-src/lua_serialize.cpp src/lualib-src/lua_json.cpp src/lualib-src/lua_http.cpp
          src/lualib-src/lua_buffer.cpp src/lualib-src/lua_kcp.cpp src/lualib-src/lua_scram_sha256.cpp
          src/lualib-src/lua_navmesh.cpp
          $(ls third/recastnavigation/{Detour,DetourCrowd,DetourTileCache,Recast}/Source/*.cpp)"
RN=third/recastnavigation
INCS="-I$SRC/src -I$SRC/src/common -I$SRC/src/moon -I$SRC/src/moon/core -I$SRC/third -I$SRC/third/lua
      -I$RN/Detour/Include -I$RN/DetourCrowd/Include -I$RN/DetourTileCache/Include -I$RN/Recast/Include"
DEFS="-DMAKE_LIB -DLUA_USE_LINUX -DASIO_STANDALONE -DASIO_NO_DEPRECATED"

# build_lib <outdir> <flags...>: compile every module source into <outdir>/libmoonmods.a
build_lib() {
  local out="$1"; shift
  local flags="$*"
  rm -rf "$out"; mkdir -p "$out"
  { for s in $C_SRCS;   do echo "c $s"; done
    for s in $CXX_SRCS; do echo "cxx $s"; done; } |
  OUT="$out" FLAGS="$flags" INCS="$INCS" DEFS="$DEFS" RELAX="$RELAX" \
  xargs -P "$MAYHEM_JOBS" -L1 bash -c '
    set -e; relax() { [ -n "$RELAX" ] || return 0; case "$1" in
        third/lmongo/*) echo -fno-sanitize=shift-base ;; third/pb/*) echo -fno-sanitize=pointer-overflow ;; esac; }; o="$OUT/$(echo "$1" | tr / _).o"
    if [ "$0" = c ]; then $CC -std=gnu11 $FLAGS $(relax "$1") $DEFS $INCS -c "$1" -o "$o"
    else $CXX -std=c++23 $FLAGS $DEFS $INCS -c "$1" -o "$o"; fi'
  ar rcs "$out/libmoonmods.a" "$out"/*.o
}

mkdir -p mayhem/build
# lua-protobuf's protoc.lua (moon's lualib) embedded for the pb harness / self-test schema compiler.
{ echo 'static const char* PROTOC_SRC = R"PROTOC_LUA('; cat lualib/protoc.lua; echo ')PROTOC_LUA";'; } \
  > mayhem/build/protoc_lua.h

# 1) sanitized + instrumented modules, harnesses (libFuzzer + standalone reproducer)
FUZZ_FLAGS="-O1 $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link"
# Two UBSan checks are relaxed on two vendored files only (ASan and all other UBSan checks stay
# halting): lmongo's little_endian()/get_length() build ints with `byte << 24` (shift-base fires
# on any byte >= 0x80, i.e. most inputs), and lua-protobuf's pb_lslice(NULL, 0) does NULL+0
# (pointer-overflow fires on every decode). Both are benign idioms that would stop every run.
RELAX=1 build_lib mayhem/build/fuzz $FUZZ_FLAGS
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o mayhem/build/lsan_off.o
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o mayhem/build/standalone_main.o
for t in $TARGETS; do
  $CXX -std=c++23 $FUZZ_FLAGS $DEFS $INCS -Imayhem/build -Imayhem/harnesses \
      -c "mayhem/harnesses/$t.cpp" -o "mayhem/build/$t.o"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "mayhem/build/$t.o" mayhem/build/lsan_off.o \
      mayhem/build/fuzz/libmoonmods.a -ldl -lm -o "$SRC/$t"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS "mayhem/build/$t.o" mayhem/build/standalone_main.o mayhem/build/lsan_off.o \
      mayhem/build/fuzz/libmoonmods.a -ldl -lm -o "$SRC/$t-standalone"
done

# 2) the self-test oracle, with normal flags (independent of the sanitized build)
RELAX= build_lib mayhem/build/test -O2 $COVERAGE_FLAGS
$CXX -std=c++23 -O2 $COVERAGE_FLAGS $DEFS $INCS -Imayhem/build -Imayhem/harnesses mayhem/test/selftest.cpp \
    mayhem/build/test/libmoonmods.a -ldl -lm -o mayhem/build/moon_selftest
echo "build.sh: built $(echo $TARGETS | wc -w) targets + mayhem/build/moon_selftest"
