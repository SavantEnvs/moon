// buffer.unpack / read / seek: moon's format-driven binary reader used for socket message framing
// (src/lualib-src/lua_buffer.cpp, src/common/buffer.hpp). Layout: byte0 = format length n (0..15),
// next n bytes = format string, next byte = start position, rest = buffer payload.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
if #data < 2 then return end
local buffer = require "buffer"
local n = data:byte(1) % 16
local fmt = data:sub(2, 1 + n)
local pos = data:byte(2 + n) or 0
local payload = data:sub(3 + n)
local buf = buffer.unsafe_new(64)
local ok, err = pcall(function()
    buffer.write_back(buf, payload)
    buffer.unpack(buf, fmt, pos)
    buffer.unpack(buf, pos, n)
    buffer.seek(buf, pos % 8)
    buffer.read(buf, n)
    buffer.unpack(buf, fmt)
end)
buffer.delete(buf)
)LUA";
#include "moon_lua_host.hpp"
