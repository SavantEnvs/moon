// kcp.core input: KCP segment parser + ACK/window handling + reassembly (src/lualib-src/lua_kcp.cpp,
// third/kcp/ikcp.c). Input = sequence of datagrams, each prefixed by a 2-byte little-endian length.
// update() is not called: it reads the wall clock, which would make results host-dependent.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
local kcp = require "kcp.core"
local k = kcp.create(0x11223344)
pcall(function()
    kcp.read(k, 1, 1)
    local i = 1
    while i + 1 <= #data do
        local len = data:byte(i) | (data:byte(i + 1) << 8)
        local pkt = data:sub(i + 2, i + 1 + len)
        i = i + 2 + len
        kcp.input(k, pkt)
        kcp.poll_read(k)
        while kcp.output(k) do end
    end
end)
kcp.release(k)
)LUA";
#include "moon_lua_host.hpp"
