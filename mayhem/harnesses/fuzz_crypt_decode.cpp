// crypt: base64 / hex / DES decoders (third/lcrypt/lua-crypt.c). First byte picks the decoder;
// for DES the next 8 bytes are the key.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
if #data < 1 then return end
local crypt = require "crypt"
local sel, rest = data:byte(1) % 3, data:sub(2)
if sel == 0 then crypt.base64decode(rest)
elseif sel == 1 then crypt.hexdecode(rest)
elseif #rest >= 8 then crypt.desdecode(rest:sub(1, 8), rest:sub(9)) end
)LUA";
#include "moon_lua_host.hpp"
