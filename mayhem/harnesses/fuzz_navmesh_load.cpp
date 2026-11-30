// navmesh: Detour tile-cache set loader (navmesh:load_dynamic, src/common/navmesh.hpp +
// third/recastnavigation, fastlz tile decompression). The loader takes a file path, so the input is
// written to a fresh os.tmpname() file (mkstemp under $TMPDIR//tmp) and removed afterwards.
// load_static is not fuzzed: it caches every mesh in a process-global map keyed by path, so one
// input's result would depend on earlier inputs.
static const char* MOON_FUZZ_DRIVER = R"LUA(
local data = ...
local navmesh = require "navmesh"
local path = os.tmpname()
local f = assert(io.open(path, "wb"))
f:write(data)
f:close()
local ok, err = pcall(function()
    local nm = navmesh.new("", 0)
    if nm:load_dynamic(path) then
        nm:update(0.1)
        nm:find_straight_path(0, 0, 0, 10, 0, 10)
    end
end)
os.remove(path)
if not ok then error(err) end
)LUA";
#include "moon_lua_host.hpp"
