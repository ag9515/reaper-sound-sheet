-- HJ_2_CheckRegions.lua  |  내보내기 전에 리전을 검사합니다. 프로젝트는 바꾸지 않습니다.
local r = reaper
local _, FILE = r.get_action_context()
local M = dofile(FILE:match("^(.*[/\\])") .. "HJ_common.lua")
local bad, empty, n = M.check(HJ_NAMES)                 -- 시트 창에서 열면 목록의 이름들이 들어 있음
local tail = empty > 0 and "\n\n빈 리전 " .. empty .. "개는 소리를 넣기 전까지 내보내지지 않아요." or ""
if n == 0 then r.MB("리전이 없어요.", "HJ_2", 0)
elseif #bad == 0 then r.MB(empty > 0 and "소리가 든 리전 " .. (n - empty) .. "개는 이상 없어요." .. tail or "리전 " .. n .. "개 모두 이상 없어요.", "HJ_2", 0)
else
  local t = {}
  for i = 1, math.min(15, #bad) do t[i] = "- " .. bad[i].text end
  if #bad > 15 then t[#t + 1] = "… 그 밖에 " .. (#bad - 15) .. "개" end
  r.MB("리전 " .. n .. "개, 확인할 것 " .. #bad .. "개\n\n" .. table.concat(t, "\n") .. tail, "HJ_2", 0)
end
