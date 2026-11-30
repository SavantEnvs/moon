// mongo.driver.reply / length: MongoDB OP_MSG reply parser (third/lmongo/lua-mongo.c). The reply
// document it returns is decoded with bson.decode, as lualib/moon/db/mongo.lua dispatch_reply does.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
local driver = require "mongo.driver"
local bson = require "bson"
if #data >= 4 then driver.length(data:sub(1, 4)) end
local ok, id, doc = driver.reply(data)
if ok and doc then bson.decode(doc) end
)LUA";
#include "moon_lua_host.hpp"
