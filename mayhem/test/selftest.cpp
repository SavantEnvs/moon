// Known-answer self-test for moon's native Lua modules: runs a Lua test script (argv[1]) in a
// lua_State with the same modules the fuzz harnesses load. The script prints one "ok <name>" or
// "not ok <name>: <why>" line per test; mayhem/test.sh counts them.
#define MOON_NO_FUZZ_ENTRY
#include "moon_lua_host.hpp"
#include "protoc_lua.h"
#include <cstdio>

int main(int argc, char** argv) {
    if (argc < 2) { fprintf(stderr, "usage: %s selftest.lua\n", argv[0]); return 2; }
    lua_State* L = moon_new_state();
    lua_pushstring(L, PROTOC_SRC);
    lua_setglobal(L, "PROTOC_SRC");
    if (luaL_dofile(L, argv[1]) != LUA_OK) {
        fprintf(stderr, "selftest: %s\n", lua_tostring(L, -1));
        lua_close(L);
        return 1;
    }
    lua_close(L);
    return 0;
}
