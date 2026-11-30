// seri.unpack: moon's inter-service / cluster wire format (src/lualib-src/lua_serialize.cpp).
// Decoded values are re-packed and decoded again (round trip through pack/unpack).
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
local seri = require "seri"
local t = table.pack(seri.unpack(data))
local p = seri.pack(table.unpack(t, 1, t.n))
seri.unpack(p)
seri.unpack_one(data)
)LUA";
#include "moon_lua_host.hpp"
