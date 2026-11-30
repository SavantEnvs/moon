// json.decode (yyjson + moon's Lua table builder, src/lualib-src/lua_json.cpp), then re-encode.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
local json = require "json"
local v = json.decode(data)
if v ~= nil then
    json.encode(v)
    json.pretty_encode(v)
end
)LUA";
#include "moon_lua_host.hpp"
