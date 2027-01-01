-- HJ_4_SheetToProject.lua  |  Reads a sound list and creates tracks, regions and names in one go.
-- Run it again in the same project to apply only what changed in the sheet. Sounds are never deleted.
-- To work in a window instead, use HJ_0_SheetPanel.
local r = reaper
local _, FILE = r.get_action_context()
local C = dofile(FILE:match("^(.*[/\\])") .. "HJ_core.lua")
local M, getx, setx, trim, T = C.M, C.get, C.set, C.trim, "HJ_4 Sheet to project"
local function msg(t) r.MB(t, T, 0) end
local HOME = C.home()
if not HOME then msg("Save the project first (Ctrl+S).\nSources and Renders folders are made next to it."); return end
local again = getx("built") ~= ""
if not again and r.CountTracks(0) > 0 then msg("This project already has tracks.\nRun this in an empty project."); return end

local path = getx("sheet")
if again and path ~= "" then                 -- empty when the list was pasted into the panel
  local a = r.MB("Read the same sheet again?\n" .. path .. "\n\nPress No to choose another file.", T, 3)
  if a == 2 then return end
  if a == 7 then path = "" end
end
if path == "" then
  local ok, p = r.GetUserFileNameForRead(HOME .. "*.xlsx", "Choose a sound list (.xlsx, .csv)", "")
  if not ok then return end
  path = p
end
local S, err = C.parse(path)
if not S then msg(err); return end
local all, seen, owners, count, skip = S.all, S.seen, S.owners, S.count, S.skip
if #all == 0 then msg("There are no rows to read."); return end

------------------------------------------------------------------ 무엇을 만들지 고르기
local want, prio = getx("want"), getx("prio")
if not again or want == "" then                -- also ask when the tracks were made by HJ_0_SheetPanel
  local t = {}
  for _, o in ipairs(owners) do t[#t + 1] = o .. " " .. count[o] end
  local list = ""
  for i, v in ipairs(t) do list = list .. v .. (i == #t and "" or i % 4 == 0 and "\n" or ",  ") end
  msg("Read " .. #all .. " sounds from the sheet.\n\n" .. list)
  local ok, v = r.GetUserInputs(T, 2, "Categories (separate with spaces),Priority (as in the sheet or all),extrawidth=180", (count["UI"] and "UI" or owners[1]) .. ",all")
  if not ok then return end
  want, prio = v:match("^(.-),(.*)$")
  want, prio = trim(want), trim(prio)
end
local pick = {}
local rest = " " .. want:lower():gsub("%s+", " ") .. " "
local names = {}                               -- longest first, so "Main Boss" is not read as "Main" and "Boss"
for i, o in ipairs(owners) do names[i] = o end
table.sort(names, function(x, y) return #x > #y end)
for _, o in ipairs(names) do
  local w = " " .. o:lower():gsub("%s+", " ") .. " "
  local a, b = rest:find(w, 1, true)
  while a do pick[o:lower()] = true; rest = rest:sub(1, a) .. rest:sub(b); a, b = rest:find(w, 1, true) end
end
for w in rest:gmatch("%S+") do pick[w] = true end  -- what is left: "all", or names not in the sheet
local list = {}
for _, a in ipairs(all) do
  if (pick["전부"] or pick["all"] or pick[a.owner:lower()]) and (prio == "" or prio == "전부" or prio:lower() == "all" or a.prio == prio) then list[#list + 1] = a end
end
if #list == 0 then msg("No sounds match.\nCategory: " .. want .. "\nPriority: " .. prio); return end

local renamed = C.rename(all, seen)
local R = C.build(list, skip)
local gone = {}
for _, g in ipairs(M.regions()) do if not seen[g.name] then gone[#gone + 1] = g.name end end
table.sort(gone)
setx("sheet", path); setx("want", want); setx("prio", prio)
if not again then r.Main_OnCommand(40295, 0) end  -- 전체 보기

local t = {}
if again then t[1] = "Sheet read again.\n\nNew regions: " .. R.new .. "\nRenamed regions: " .. renamed .. "\nSounds placed: " .. R.placed
else t[1] = "Ready.\n\nTracks: " .. R.made .. "\nRegions: " .. R.new .. "\nSounds placed: " .. R.placed end
t[#t + 1] = "Regions still empty: " .. R.empty
local function some(title, l)
  if #l == 0 then return end
  local s = {}
  for i = 1, math.min(8, #l) do s[i] = "- " .. l[i] end
  if #l > 8 then s[#s + 1] = "… and " .. (#l - 8) .. " more" end
  t[#t + 1] = "\n" .. title .. "\n" .. table.concat(s, "\n")
end
some("To check", skip)
some("Regions not in the sheet (left as they are)", gone)
msg(table.concat(t, "\n"))
