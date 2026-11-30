// http.core: HTTP request/response head parsers, query-string parser and urldecode
// (src/lualib-src/lua_http.cpp, src/common/http_utility.hpp). The first byte picks the function.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
if #data < 1 then return end
local http = require "http.core"
local sel, rest = data:byte(1) % 4, data:sub(2)
if sel == 0 then
    local r = http.parse_request(rest)
    if type(r) == "table" and r.query_string then http.parse_query_string(r.query_string) end
elseif sel == 1 then http.parse_response(rest)
elseif sel == 2 then
    local q = http.parse_query_string(rest)
    if type(q) == "table" then http.create_query_string(q) end
else http.urlencode(http.urldecode(rest)) end
)LUA";
#include "moon_lua_host.hpp"
