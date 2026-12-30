-- HJ_4_SheetToProject.lua  |  사운드 리스트(엑셀)를 읽어 트랙, 리전, 이름을 한 번에 만듭니다.
-- 이미 만든 프로젝트에서 다시 실행하면 시트에서 바뀐 것만 반영합니다. 소리는 지우지 않습니다.
-- 창으로 보면서 하려면 HJ_0_SheetPanel을 쓰세요.
local r = reaper
local _, FILE = r.get_action_context()
local C = dofile(FILE:match("^(.*[/\\])") .. "HJ_core.lua")
local M, getx, setx, trim, T = C.M, C.get, C.set, C.trim, "HJ_4 시트 스캔"
local function msg(t) r.MB(t, T, 0) end
local HOME = C.home()
if not HOME then msg("먼저 프로젝트를 저장해 주세요 (Ctrl+S).\n저장한 폴더 옆에 Sources와 Renders를 씁니다."); return end
local again = getx("built") ~= ""
if not again and r.CountTracks(0) > 0 then msg("트랙이 있는 프로젝트예요.\n빈 프로젝트에서 실행해 주세요."); return end

local path = getx("sheet")
if again then
  local a = r.MB("같은 시트를 다시 읽을까요?\n" .. path .. "\n\n'아니요'를 누르면 다른 파일을 고릅니다.", T, 3)
  if a == 2 then return end
  if a == 7 then path = "" end
end
if path == "" then
  local ok, p = r.GetUserFileNameForRead(HOME .. "*.xlsx", "사운드 리스트 고르기 (.xlsx, .csv)", "")
  if not ok then return end
  path = p
end
local S, err = C.parse(path)
if not S then msg(err); return end
local all, seen, owners, count, skip = S.all, S.seen, S.owners, S.count, S.skip
if #all == 0 then msg("읽을 줄이 없어요."); return end

------------------------------------------------------------------ 무엇을 만들지 고르기
local want, prio = getx("want"), getx("prio")
if not again then
  local t = {}
  for _, o in ipairs(owners) do t[#t + 1] = o .. " " .. count[o] end
  local list = ""
  for i, v in ipairs(t) do list = list .. v .. (i == #t and "" or i % 4 == 0 and "\n" or ",  ") end
  msg("시트에서 소리 " .. #all .. "개를 읽었어요.\n\n" .. list)
  local ok, v = r.GetUserInputs(T, 2, "대상 (여러 개는 띄어쓰기),우선순위 (1차 / 2차 / 전부),extrawidth=180", (count["UI"] and "UI" or owners[1]) .. ",전부")
  if not ok then return end
  want, prio = v:match("^(.-),(.*)$")
  want, prio = trim(want), trim(prio)
end
local pick = {}
for w in want:gmatch("%S+") do pick[w:lower()] = true end
local list = {}
for _, a in ipairs(all) do
  if (pick["전부"] or pick["all"] or pick[a.owner:lower()]) and (prio == "" or prio == "전부" or a.prio == prio) then list[#list + 1] = a end
end
if #list == 0 then msg("조건에 맞는 소리가 없어요.\n대상: " .. want .. "\n우선순위: " .. prio); return end

local renamed = C.rename(all, seen)
local R = C.build(list, skip)
local gone = {}
for _, g in ipairs(M.regions()) do if not seen[g.name] then gone[#gone + 1] = g.name end end
table.sort(gone)
setx("sheet", path); setx("want", want); setx("prio", prio)
if not again then r.Main_OnCommand(40295, 0) end  -- 전체 보기

local t = {}
if again then t[1] = "다시 읽었어요.\n\n새 리전 " .. R.new .. "개\n이름 바뀐 리전 " .. renamed .. "개\n새로 넣은 소리 " .. R.placed .. "개"
else t[1] = "준비 끝.\n\n트랙 " .. R.made .. "개\n리전 " .. R.new .. "개\n넣은 소리 " .. R.placed .. "개" end
t[#t + 1] = "아직 빈 리전 " .. R.empty .. "개"
local function some(title, l)
  if #l == 0 then return end
  local s = {}
  for i = 1, math.min(8, #l) do s[i] = "- " .. l[i] end
  if #l > 8 then s[#s + 1] = "… 그 밖에 " .. (#l - 8) .. "개" end
  t[#t + 1] = "\n" .. title .. "\n" .. table.concat(s, "\n")
end
some("확인할 것", skip)
some("시트에 없는 리전 (그대로 둠)", gone)
msg(table.concat(t, "\n"))
