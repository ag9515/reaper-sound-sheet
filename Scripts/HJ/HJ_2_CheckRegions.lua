-- HJ_2_CheckRegions.lua  |  Checks regions before export. Does not change the project.
local r = reaper
local _, FILE = r.get_action_context()
local M = dofile(FILE:match("^(.*[/\\])") .. "HJ_common.lua")
local bad, empty, n = M.check(HJ_NAMES)                 -- 시트 창에서 열면 목록의 이름들이 들어 있음
local tail = empty > 0 and "\n\nEmpty regions are not exported until they have sound: " .. empty or ""
if n == 0 then r.MB("There are no regions.", "HJ_2", 0)
elseif #bad == 0 then r.MB(empty > 0 and "Regions with sound: " .. (n - empty) .. ". No problems found." .. tail or "All " .. n .. " regions are fine.", "HJ_2", 0)
else
  local t = {}
  for i = 1, math.min(15, #bad) do t[i] = "- " .. bad[i].text end
  if #bad > 15 then t[#t + 1] = "… and " .. (#bad - 15) .. " more" end
  r.MB("Regions: " .. n .. ", things to check: " .. #bad .. "\n\n" .. table.concat(t, "\n") .. tail, "HJ_2", 0)
end
