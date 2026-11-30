// crypto.scram: SCRAM-SHA-256 client processing a (malicious) server's server-first and
// server-final messages (src/lualib-src/lua_scram_sha256.cpp, src/common/crypto/scram_sha256.hpp).
// Input = server-first, 0x00, server-final. A real server echoes the client nonce it was sent in
// client-first, so the driver substitutes the client's nonce for each "%N" in the input.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
local scram = require "crypto.scram"
local c = scram.new("user", "pencil")
local first = c:prepare_first_message()
local nonce = first:match(",r=(.*)$") or ""
local sfirst, sfinal = data:match("^([^%z]*)%z?(.*)$")
local function sub(s) return (s:gsub("%%N", function() return nonce end)) end
c:process_server_first(sub(sfirst))
c:prepare_final_message()
c:process_server_final(sub(sfinal))
c:is_authenticated()
)LUA";
#include "moon_lua_host.hpp"
