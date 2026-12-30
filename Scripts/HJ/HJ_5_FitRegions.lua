-- HJ_5_FitRegions.lua  |  리전의 앞뒤를 안에 든 소리 길이에 맞춥니다. 빈 리전은 그대로 둡니다.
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
r.Undo_EndBlock("HJ_5 리전 길이 맞추기", -1)
r.UpdateArrange()
r.MB("길이를 맞춘 리전 " .. n .. "개\n빈 리전 " .. empty .. "개 (그대로 둠)", "HJ_5", 0)
