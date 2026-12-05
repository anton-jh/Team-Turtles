-- Tests WriteFileSafe/ReadFileSafe for every point where writing can be cut
-- off (a crash, or CC:Tweaked force-stopping a running program at shutdown).
--
-- Usage (from the repository root, plain Lua 5.1):
--   lua test/safe_write.lua [srcdir]
--
-- Exits with status 1 if any case fails.
local srcdir = arg[1] or "src"
local failed = false
local files = {}
fs = {
  exists = function(p) return files[p] ~= nil end,
  delete = function(p) files[p] = nil end,
  move = function(a, b) assert(files[a], "no src"); assert(not files[b], "dst exists"); files[b] = files[a]; files[a] = nil end,
  open = function(p, m)
    if m == "w" then files[p] = ""; return { write = function(s) files[p] = files[p] .. s end, close = function() end } end
    return { readAll = function() return files[p] end, close = function() end }
  end,
}
textutils = {
  serialize = function(t) local r = {} for k, v in pairs(t) do r[#r+1] = k .. "=" .. string.format("%q", v) end return "{" .. table.concat(r, ",") .. "}" end,
  unserialize = function(s) local f = loadstring("return " .. s); if not f then return nil end local ok, v = pcall(f); return ok and v or nil end,
}
dofile(srcdir .. "/persistence.lua")
local function check(name, setup, expectV)
  files = {}; setup()
  local v = ReadFileSafe("f")
  local got = v and v.v or "nil"
  if got ~= expectV then failed = true end
  print(string.format("%-55s %s  (got %s; files: %s)", name, got == expectV and "PASS" or "FAIL", got,
    (files["f"] and "f " or "") .. (files["f.tmp"] and "f.tmp" or "")))
end
local old, new = '{v="old"}', '{v="new"}'
check("normal", function() files["f"] = old end, "old")
check("stopped while writing tmp (partial)", function() files["f"] = old; files["f.tmp"] = '{v="ne' end, "old")
check("stopped while writing tmp (empty)", function() files["f"] = old; files["f.tmp"] = '' end, "old")
check("stopped after tmp written, before delete", function() files["f"] = old; files["f.tmp"] = new end, "new")
check("stopped after delete, before move", function() files["f.tmp"] = new end, "new")
check("nothing at all", function() end, "nil")
files = {}; WriteFileSafe("f", new)
local clean = files["f"] == new and not files["f.tmp"]
if not clean then failed = true end
print(string.format("%-55s %s", "WriteFileSafe leaves only the final file", clean and "PASS" or "FAIL"))
if failed then os.exit(1) end
