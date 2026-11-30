// bson.decode: BSON document decoder (third/lmongo/lua-bson.c), then re-encode the result.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
local bson = require "bson"
local t = bson.decode(data)
if type(t) == "table" then pcall(bson.encode, t) end
)LUA";
#include "moon_lua_host.hpp"
