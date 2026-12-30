-- HJ_5_FitRegions.lua  |  Fits each region to the sounds inside it. Empty regions are left as they are.
local r = reaper
local _, FILE = r.get_action_context()
local M = dofile(FILE:match("^(.*[/\\])") .. "HJ_common.lua")
local n, empty = 0, 0
r.Undo_BeginBlock()
for _, g in ipairs(M.regions()) do
  local items = M.items_in(g.a, g.b)
  if #items == 0 then empty = empty + 1
  else
    local a, b = math.huge, 0
    for _, x in ipairs(items) do a = math.min(a, x.a); b = math.max(b, x.b) end
    if math.abs(a - g.a) > 0.0005 or math.abs(b - g.b) > 0.0005 then
      r.SetProjectMarker3(0, g.id, true, a, b, g.name, g.color); n = n + 1
    end
  end
end
r.Undo_EndBlock("HJ_5 Fit regions", -1)
r.UpdateArrange()
r.MB("Regions fitted: " .. n .. "\nEmpty regions left as they are: " .. empty, "HJ_5", 0)
