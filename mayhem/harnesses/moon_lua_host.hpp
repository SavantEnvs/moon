// Shared Lua host for moon's native Lua modules (mayhem integration).
//
// moon registers its C/C++ modules into every service's lua_State (src/moon/main.cpp
// open_custom_libs). This header does the same for the modules the harnesses/self-test use,
// via package.preload, so a Lua driver can `require` them by moon's own module names.
#pragma once
#include <cstddef>
#include <cstdlib>
#include <cstring>
#include "lua.hpp"

extern "C" {
int luaopen_serialize(lua_State*);
int luaopen_json(lua_State*);
int luaopen_http_core(lua_State*);
int luaopen_buffer(lua_State*);
int luaopen_kcp_core(lua_State*);
int luaopen_crypto_scram(lua_State*);
int luaopen_navmesh(lua_State*);
int luaopen_bson(lua_State*);
int luaopen_mongo_driver(lua_State*);
int luaopen_crypt(lua_State*);
int luaopen_pb(lua_State*);
}

static inline void moon_preload_modules(lua_State* L) {
    luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_PRELOAD_TABLE);
    struct { const char* name; lua_CFunction fn; } mods[] = {
        { "seri", luaopen_serialize },       { "json", luaopen_json },
        { "http.core", luaopen_http_core },  { "buffer", luaopen_buffer },
        { "kcp.core", luaopen_kcp_core },    { "crypto.scram", luaopen_crypto_scram },
        { "navmesh", luaopen_navmesh },      { "bson", luaopen_bson },
        { "mongo.driver", luaopen_mongo_driver }, { "crypt", luaopen_crypt },
        { "pb", luaopen_pb },
    };
    for (auto& m : mods) {
        lua_pushcfunction(L, m.fn);
        lua_setfield(L, -2, m.name);
    }
    lua_pop(L, 1);
}

static inline lua_State* moon_new_state() {
    lua_State* L = luaL_newstate();
    if (!L) abort();
    luaL_openlibs(L);
    moon_preload_modules(L);
    return L;
}

#ifndef MOON_NO_FUZZ_ENTRY
// Each harness defines MOON_FUZZ_DRIVER: a Lua chunk that receives the fuzz input as its
// only argument (a Lua string) and feeds it to one module's decoder. A fresh lua_State per
// input keeps every input independent of the previous ones. The decoders report malformed
// input by raising a Lua error (that is their contract), so the pcall's status is ignored;
// memory/UB errors inside the native code still abort under ASan/UBSan.
extern "C" int LLVMFuzzerTestOneInput(const unsigned char* data, size_t size) {
    lua_State* L = moon_new_state();
    if (luaL_loadbuffer(L, MOON_FUZZ_DRIVER, strlen(MOON_FUZZ_DRIVER), "=driver") != LUA_OK)
        abort(); // the driver itself is broken: a harness bug, fail loudly
    lua_pushlstring(L, reinterpret_cast<const char*>(data), size);
    (void)lua_pcall(L, 1, 0, 0);
    lua_close(L);
    return 0;
}
#endif
