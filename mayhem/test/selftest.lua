-- Known-answer tests for moon's native modules (seri, json, http.core, bson, mongo.driver, crypt,
-- buffer, kcp.core, pb, crypto.scram, navmesh). Each test asserts concrete decoded values.
local tests = {}
local function T(name, fn) tests[#tests + 1] = { name, fn } end
local function eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

T("seri_roundtrip", function()
    local seri = require "seri"
    local s = seri.packs(42, "hello", 3.5, true, nil, { a = 1, [1] = "x", nested = { 7, 8 } })
    eq(type(s), "string")
    local n, str, f, b, z, t = seri.unpack(s)
    eq(n, 42, "int"); eq(str, "hello", "str"); eq(f, 3.5, "float"); eq(b, true, "bool"); eq(z, nil, "nil")
    eq(t.a, 1, "t.a"); eq(t[1], "x", "t[1]"); eq(t.nested[2], 8, "nested")
    local long = string.rep("ab", 40000)
    eq(seri.unpack(seri.packs(long)), long, "long string")
    eq(select("#", seri.unpack(seri.packs(1, 2, 3))), 3, "count")
end)

T("seri_reject_truncated", function()
    local seri = require "seri"
    local s = seri.packs("a fairly long string value")
    eq(pcall(seri.unpack, s:sub(1, 5)), false, "truncated must error")
end)

T("json_decode", function()
    local json = require "json"
    local v = json.decode('{"a":1,"b":[true,false,"x"],"c":{"d":2.5},"e":"\\u00e9"}')
    eq(v.a, 1, "a"); eq(v.b[1], true, "b1"); eq(v.b[3], "x", "b3"); eq(v.c.d, 2.5, "d"); eq(v.e, "\xc3\xa9", "e")
    eq(pcall(json.decode, '{"a":'), false, "bad json must error")
end)

T("json_encode", function()
    local json = require "json"
    eq(json.encode({ 1, 2, 3 }), "[1,2,3]", "array")
    eq(json.encode({ k = "v" }), '{"k":"v"}', "object")
    local v = json.decode(json.encode({ x = { y = "z" }, n = 10 }))
    eq(v.x.y, "z"); eq(v.n, 10)
end)

T("http_parse_request", function()
    local http = require "http.core"
    local r = http.parse_request("GET /a%20b?x=1&y=2 HTTP/1.1\r\nHost: example.com\r\nX-Test: v\r\n\r\n")
    eq(r.method, "GET", "method"); eq(r.path, "/a b", "path"); eq(r.query_string, "x=1&y=2", "qs")
    eq(r.version, "1.1", "version")
    eq(r.headers.host, "example.com", "host"); eq(r.headers["x-test"], "v", "x-test")
    local ok = http.parse_request("garbage")
    eq(ok, false, "bad request")
end)

T("http_parse_response_and_query", function()
    local http = require "http.core"
    local r = http.parse_response("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n")
    eq(r.status_code, "404 Not Found", "status"); eq(r.headers["content-length"], "0", "cl")
    local q = http.parse_query_string("a=1&b=hello%20world")
    eq(q.a, "1", "a"); eq(q.b, "hello world", "b")
    eq(http.urldecode("a%2Fb+c"), "a/b c", "urldecode")
end)

T("bson_roundtrip", function()
    local bson = require "bson"
    local doc = bson.encode({ name = "moon", n = 7, list = { 1, 2, 3 }, sub = { k = "v" } })
    local t = bson.decode(doc)
    eq(t.name, "moon", "name"); eq(t.n, 7, "n"); eq(t.list[3], 3, "list"); eq(t.sub.k, "v", "sub")
end)

T("mongo_reply", function()
    local driver = require "mongo.driver"
    local bson = require "bson"
    -- a request built by op_msg is itself a well-formed OP_MSG; reply() parses it after the length
    local msg = driver.op_msg(99, 0, bson.encode({ ok = 1 }))
    eq(driver.length(msg:sub(1, 4)), #msg - 4, "length")
    local ok, id, d = driver.reply(msg:sub(5))
    eq(ok, true, "ok"); eq(id, 0, "response_to"); eq(bson.decode(d).ok, 1, "doc.ok")
    eq(driver.reply("\0\0"), false, "short reply")
end)

T("crypt_codecs", function()
    local crypt = require "crypt"
    eq(crypt.base64encode("hello"), "aGVsbG8=", "b64enc")
    eq(crypt.base64decode("aGVsbG8="), "hello", "b64dec")
    eq(crypt.hexencode("\1\171"), "01ab", "hexenc")
    eq(crypt.hexdecode("01ab"), "\1\171", "hexdec")
    local key = "12345678"
    eq(crypt.desdecode(key, crypt.desencode(key, "secret message")), "secret message", "des")
    eq(crypt.hexencode(crypt.sha1("abc")), "a9993e364706816aba3e25717850c26c9cd0d89d", "sha1")
end)

T("buffer_unpack", function()
    local buffer = require "buffer"
    local buf = buffer.unsafe_new(64)
    buffer.write_back(buf, "\1\0\2\0\0\0hello")
    local a, b = buffer.unpack(buf, "<HI")
    eq(a, 1, "H"); eq(b, 2, "I")
    eq(buffer.unpack(buf, 6, 5), "hello", "sub")
    buffer.seek(buf, 6)
    eq(buffer.read(buf, 5), "hello", "read")
    eq(pcall(buffer.read, buf, 1), false, "read past end must error")
    buffer.delete(buf)
end)

T("kcp_loopback", function()
    local kcp = require "kcp.core"
    local a, b = kcp.create(1), kcp.create(1)
    kcp.send(a, "ping-pong")
    kcp.update(a)
    local n = 0
    while true do
        local pkt = kcp.output(a)
        if not pkt then break end
        kcp.input(b, pkt); n = n + 1
    end
    if n == 0 then error("no kcp segment produced") end
    kcp.read(b, 5, 9)
    local session, data = kcp.poll_read(b)
    eq(session, 5, "session"); eq(data, "ping-pong", "data")
    kcp.release(a); kcp.release(b)
end)

T("pb_roundtrip", function()
    local pb = require "pb"
    local protoc = assert(load(PROTOC_SRC, "=protoc"))()
    assert(protoc:load([[ syntax = "proto3"; message P { int32 id = 1; string name = 2; repeated int32 v = 3; } ]]))
    eq(pb.encode("P", { id = 150 }), "\8\150\1", "varint wire encoding")
    local bytes = pb.encode("P", { id = 150, name = "moon", v = { 1, 2 } })
    local t = pb.decode("P", bytes)
    eq(t.id, 150, "id"); eq(t.name, "moon", "name"); eq(t.v[2], 2, "v")
end)

T("scram_rfc7677", function()
    -- uses the RFC 7677 test-vector password/salt/iterations; the nonce is random here, so
    -- assert the parser accepts a well-formed server-first and rejects a forged server-final.
    local scram = require "crypto.scram"
    local c = scram.new("user", "pencil")
    local first = c:prepare_first_message()
    local nonce = first:match(",r=(.*)$")
    assert(first:sub(1, 7) == "n=user,", "first message: " .. first)
    c:process_server_first("r=" .. nonce .. "srv,s=W22ZaJ0SNY7soEsUEjb6gQ==,i=4096")
    local fin = c:prepare_final_message()
    assert(fin:find("c=biws,r=" .. nonce .. "srv,p=", 1, true), "final message: " .. fin)
    eq(pcall(c.process_server_final, c, "v=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="), false, "forged signature")
    eq(c:is_authenticated(), false, "not authenticated")
end)

T("navmesh_reject_bad_file", function()
    local navmesh = require "navmesh"
    local path = os.tmpname()
    local f = assert(io.open(path, "wb")); f:write("not a navmesh"); f:close()
    local nm = navmesh.new("", 0)
    local ok, err = nm:load_dynamic(path)
    os.remove(path)
    eq(ok, false, "load_dynamic of garbage"); eq(type(err), "string", "error message")
end)

T("navmesh_load_tilecache", function()
    local navmesh = require "navmesh"
    local nm = navmesh.new("", 0)
    eq(nm:load_dynamic("example/navmesh/nav_test_tilecache.bin"), true, "load example tile cache")
    eq(nm:valid(1e9, 1e9, 1e9), false, "point far outside the mesh is not valid")
end)

local passed, failed = 0, 0
for _, t in ipairs(tests) do
    local ok, err = pcall(t[2])
    if ok then passed = passed + 1; print("ok " .. t[1])
    else failed = failed + 1; print("not ok " .. t[1] .. ": " .. tostring(err)) end
end
print(string.format("SUMMARY %d %d", passed, failed))
