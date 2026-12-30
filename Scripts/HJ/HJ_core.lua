-- HJ_core.lua  |  Creates tracks and regions from a sheet. Do not run directly.
local r = reaper
local _, FILE = r.get_action_context()
local DIR = FILE:match("^(.*[/\\])")
local M, X = dofile(DIR .. "HJ_common.lua"), dofile(DIR .. "HJ_xlsx.lua")
local S = dofile(DIR .. "HJ_script.lua")
S.use(X)
local C = { M = M, X = X, script = S, slurp = X.slurp }
local EXT, BASE = "HJ_SHEET", "HJ_SHEET"        -- 목록을 저장하는 자리, 트랙 번호를 저장하는 자리
local made = 0

------------------------------------------------------------------ 바꿔도 되는 값
local LEN = { loop = 6, BGM = 10, one = 2 }   -- 아직 소리가 없는 리전의 길이(초)
local GAP, GAP_OWNER = 1, 4                   -- 리전 사이, 대상 사이 간격(초)
local LAYERS = 2                              -- 소리 묶음마다 레이어 트랙 수
local STATE = { ["제작 전"] = { 110, 110, 110 }, ["임시"] = { 200, 150, 60 }, ["제작 중"] = { 70, 130, 200 }, ["완료"] = { 80, 160, 90 },
  ["To do"] = { 110, 110, 110 }, ["Placeholder"] = { 200, 150, 60 }, ["In progress"] = { 70, 130, 200 }, ["Done"] = { 80, 160, 90 } }
local BUS = { SC_UI = { 150, 150, 165 }, SC_SFX = { 105, 150, 110 }, SC_BGM = { 160, 120, 170 }, SC_Voice = { 190, 125, 95 } }
------------------------------------------------------------------

function C.get(k) local _, v = r.GetProjExtState(0, EXT, k); return v or "" end
function C.set(k, v) r.SetProjExtState(0, EXT, k, tostring(v)) end
function C.space(v) EXT = v end                -- 효과음 시트는 HJ_SHEET, 대사 대본은 HJ_VO
function C.peek(space, k) local _, v = r.GetProjExtState(0, space, k); return v or "" end
local function getx(k) return C.peek(BASE, k) end
local function setx(k, v) r.SetProjExtState(0, BASE, k, tostring(v)) end
local function rgb(c) return r.ColorToNative(c[1], c[2], c[3]) | 0x1000000 end
local function trim(v) return (tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
C.trim = trim
function C.color(a)
  if a.who then return rgb(BUS.SC_Voice) end
  return rgb(STATE[a.state] or STATE["제작 전"])
end
function C.length(a) return a.sec or (a.loop or "") ~= "" and LEN.loop or a.kind == "BGM" and LEN.BGM or LEN.one end
function C.home()
  local _, p = r.EnumProjects(-1)
  return (p or "") ~= "" and p:match("^(.*[/\\])") or nil
end

-- 대사 한 줄에 트랙과 길이 정보를 붙임
function C.voice(a)
  a.who = a.who ~= "" and a.who or "Other"
  a.code = (a.code or ""):match("^%w+$") or C.script.code(a.who)
  a.kind, a.class, a.owner, a.group, a.loop, a.state, a.prio = "VO", "SC_Voice", a.code, "Voice", "", "", ""
  a.track = a.who:match("^[%w ]+$") and a.code or a.who .. " (" .. a.code .. ")"
  for _, k in ipairs { "desc", "dir", "ctx", "scene" } do a[k] = a[k] or "" end
  a.text = a.desc
  a.sec = C.script.seconds(a.desc)
  return a
end
-- 이름만 보고 종류와 대상을 어림
function C.guess(name)
  local p = {}
  for x in name:gmatch("[^_]+") do p[#p + 1] = x end
  if p[1] == "SW" then table.remove(p, 1) end
  if #p > 1 and p[#p]:match("^%d+$") then table.remove(p) end
  local o = p[1] or "Etc"
  local kind = o == "UI" and "UI" or (o == "BGM" or o == "MUS") and "BGM" or (o == "VO" or p[2] == "VO") and "VO" or "SFX"
  return { name = name, owner = o, group = p[2] or "Etc", kind = kind, state = "", desc = "",
    class = kind == "UI" and "SC_UI" or kind == "BGM" and "SC_BGM" or kind == "VO" and "SC_Voice" or "SC_SFX" }
end
-- 제목이 다르거나 제목 줄 없이 복사한 시트에서 칸 찾기
local ALIAS = {
  name = { "리소스명", "파일명", "파일이름", "사운드명", "사운드이름", "에셋명", "이름", "name", "filename", "soundname", "assetname", "asset", "resource", "sound", "cue", "event" },
  owner = { "대상", "캐릭터", "오브젝트", "카테고리", "분류", "대분류", "character", "category", "object", "owner", "target" },
  group = { "스킬/구분", "구분", "스킬", "소분류", "중분류", "세부", "group", "skill", "subcategory", "action" },
  desc = { "설명", "내용", "사운드설명", "상세", "description", "desc", "detail", "비고", "메모", "note", "notes" },
  loop = { "loop", "루프", "반복" }, state = { "상태", "진행", "진행상황", "status", "state" },
  class = { "soundclass", "사운드클래스" }, path = { "경로", "폴더", "path", "folder" },
  no = { "no", "no.", "번호" }, kind = { "type", "유형" }, prio = { "priority", "우선순위" },
}
local function plain(v) return (trim(v):gsub("%s+", ""):lower()) end
local function ident(v) return v:match("^%w[%w_%-%. ]*$") and v:match("%a") and not v:match("^SC_") end
local function share(rows, from, j, f)         -- j번째 칸에서 조건에 맞는 값의 비율
  local n, ok = 0, 0
  for i = from, #rows do
    local v = trim(rows[i][j])
    if v ~= "" then n = n + 1; if f(v) then ok = ok + 1 end end
  end
  return n > 0 and ok / n or 0, n
end
local function loose(sheets)
  for _, s in ipairs(sheets) do
    for i = 1, math.min(#s.rows, 30) do
      local cell, c, n = {}, {}, 0
      for j, v in pairs(s.rows[i]) do local w = plain(v); if w ~= "" then cell[w] = cell[w] or j end end
      for k, list in pairs(ALIAS) do
        for _, w in ipairs(list) do
          local j = cell[w]
          if j and not c[k] and (k ~= "name" or share(s.rows, i + 1, j, ident) >= 0.5) then c[k] = j; n = n + 1 end
        end
      end
      if c.name and (n > 1 or next(cell, next(cell)) == nil) then return c, s.rows, i end
    end
  end
  for _, s in ipairs(sheets) do                -- 제목 줄이 없음: 값의 생김새로 찾음
    local w, c, best, long = 0, {}, 0.6, 0
    for _, row in ipairs(s.rows) do for j in pairs(row) do w = math.max(w, j) end end
    for j = 1, w do
      local x = share(s.rows, 1, j, function(v) return ident(v) and v:find("_", 1, true) end)
      if x > best or x >= 0.6 and not c.name then c.name, best = j, x end
    end
    if c.name then
      for j = 1, w do
        if j ~= c.name then
          if share(s.rows, 1, j, function(v) return v:match("^SC_%w") end) > 0.6 then c.class = j
          elseif share(s.rows, 1, j, function(v) return STATE[v] end) > 0.6 then c.state = j
          elseif share(s.rows, 1, j, function(v) return v:match("^/?Content/") end) > 0.6 then c.path = j
          elseif share(s.rows, 1, j, function(v) return plain(v) == "loop" or v == "루프" end) > 0.9 then c.loop = j
          else
            local sum, n = 0, 0
            for _, row in ipairs(s.rows) do local v = trim(row[j]); if v ~= "" then n = n + 1; sum = sum + (utf8.len(v) or #v) end end
            if n > 0 and sum / #s.rows > math.max(long, 2) then c.desc, long = j, sum / #s.rows end
          end
        end
      end
      return c, s.rows, 0
    end
  end
end
local NO = { n = true, no = true, x = true, ["-"] = true, ["0"] = true, ["false"] = true, ["아니오"] = true, ["아니요"] = true, ["없음"] = true }

-- 시트 읽기. { all 목록, seen 이름표, owners, count, skip 문제 }
function C.parse(path, raw)
local sheets, err = X.read(path, raw)
if not sheets then return nil, err end
local HEADS = { { name = "리소스명", no = "No", kind = "유형", owner = "대상", group = "스킬/구분", event = "이벤트", desc = "설명",
  loop = "Loop", prio = "우선순위", state = "상태", class = "Sound Class", memo = "비고", path = "경로" } }
if EXT == "HJ_VO" then
  HEADS = { { name = "파일이름", no = "번호", who = "캐릭터", desc = "대사", dir = "연기메모", ctx = "상황", scene = "장면", code = "영문이름",
    type = "구분", power = "소리세기", takes = "목표테이크", snd = "소리메모" },
    { name = "File Name", no = "No", who = "Character", desc = "Line", dir = "Direction", ctx = "Context", scene = "Scene", code = "Code",
      type = "Type", power = "Level", takes = "Target Takes", snd = "Sound Notes" } }
end
local col, rows, head
for _, s in ipairs(sheets) do
  for i, row in ipairs(s.rows) do
    for _, HEAD in ipairs(HEADS) do
      local c = {}
      for k, title in pairs(HEAD) do for j, v in pairs(row) do if trim(v) == title then c[k] = j end end end
      if c.name and (c.owner and c.group or c.who and c.desc) then col, rows, head = c, s.rows, i; break end
    end
    if col then break end
  end
  if col then break end
end
local free = false
if not col and EXT ~= "HJ_VO" then
  col, rows, head = loose(sheets)
  free = col ~= nil
end
if not col then return nil, (EXT == "HJ_VO" and "Could not find the header row.\nIt needs 'File Name', 'Character' and 'Line' columns."
  or "Could not find the column with sound names.\nIt needs names like SW_UI_Button_Click_01\nunder a header such as 'Name', 'File Name' or 'Asset Name'.") end

local all, seen, owners, count, skip = {}, {}, {}, {}, {}
for i = head + 1, #rows do
  local a = {}
  for k, j in pairs(col) do a[k] = trim(rows[i][j]) end
  if free and a.name ~= "" then                -- 다른 시트의 이름은 파일 이름으로 쓸 수 있게 다듬음
    a.name = a.name:gsub("%.[wW][aA][vV]$", ""):gsub("[%s%-%.]+", "_")
    if not ({ UI = 1, BGM = 1, VO = 1, SFX = 1 })[a.kind or ""] then a.kind = "" end
    local g = C.guess(a.name)
    for k, v in pairs(g) do if (a[k] or "") == "" then a[k] = v end end
    if NO[plain(a.loop)] then a.loop = "" end
  end
  if a.name and a.name ~= "" then
    if not a.name:match("^[%w_]+$") then skip[#skip + 1] = a.name .. " (only letters, numbers and _ are allowed)"
    elseif seen[a.name] then skip[#skip + 1] = a.name .. " (duplicate name)"
    else
      seen[a.name] = true
      if a.who then C.voice(a) end
      a.kind = (a.kind or "") ~= "" and a.kind or "SFX"
      a.class = (a.class or ""):match("^SC_%w+") or (a.kind == "UI" and "SC_UI" or a.kind == "BGM" and "SC_BGM" or a.kind == "VO" and "SC_Voice" or "SC_SFX")
      if a.owner == "" then a.owner = "Common" end
      if a.group == "" then a.group = "Etc" end
      all[#all + 1] = a
      if not count[a.owner] then owners[#owners + 1] = a.owner; count[a.owner] = 0 end
      count[a.owner] = count[a.owner] + 1
    end
  end
end
return { all = all, seen = seen, owners = owners, count = count, skip = skip }
end

------------------------------------------------------------------ 트랙
local function by_guid(k)
  local g = getx("trk:" .. k)
  if g == "" then return nil end
  for i = 0, r.CountTracks(0) - 1 do if r.GetTrackGUID(r.GetTrack(0, i)) == g then return r.GetTrack(0, i), i end end
end
local function add(i, key, name, depth, color)
  r.InsertTrackAtIndex(i, false)
  local t = r.GetTrack(0, i)
  r.GetSetMediaTrackInfo_String(t, "P_NAME", name, true)
  r.SetMediaTrackInfo_Value(t, "I_FOLDERDEPTH", depth)
  if color then r.SetMediaTrackInfo_Value(t, "I_CUSTOMCOLOR", rgb(color)) end
  if key then setx("trk:" .. key, r.GetTrackGUID(t)) end
  made = made + 1
  return t
end
-- 소리 묶음 하나 = 폴더 1 + 레이어 트랙. close는 이 묶음 뒤에 같이 닫을 폴더 수
local function mono(a) return a.kind == "VO" or (a.kind == "SFX" and a.owner ~= "UI") end
local function add_group(i, key, a, color, close)
  add(i, key, a.group .. (mono(a) and " [M]" or " [ST]"), 1, color)
  for n = 1, LAYERS do add(i + n, key .. "/L" .. n, (a.kind == "VO" and "Voice " or "Layer ") .. n, n == LAYERS and -1 - close or 0, color) end
  return i + 1 + LAYERS
end
local function keys(a) return a.class, a.class .. "/" .. a.owner, a.class .. "/" .. a.owner .. "/" .. a.group end


-- 시트에서 이름을 고친 줄: 옛 이름이 시트에서 사라졌고 새 이름의 리전이 없을 때만 이름을 바꿈
function C.rename(all, seen)
  local has, n, map = {}, 0, {}
  for _, g in ipairs(M.regions()) do has[g.name] = g end
  for _, a in ipairs(all) do
    if (a.no or "") ~= "" then
      local old = C.get("no:" .. a.no)
      if old ~= "" and old ~= a.name and not seen[old] then
        map[old] = a.name
        if has[old] and not has[a.name] then
          local g = has[old]
          r.SetProjectMarker3(0, g.id, true, g.a, g.b, a.name, g.color)
          has[a.name], has[old] = g, nil
          n = n + 1
        end
      end
      C.set("no:" .. a.no, a.name)
    end
  end
  return n, map
end

-- 정해 준 대로 리전 이름 바꾸기 { 옛 이름 = 새 이름 }
function C.rename_map(map)
  for _, g in ipairs(M.regions()) do
    if map[g.name] then r.SetProjectMarker3(0, g.id, true, g.a, g.b, map[g.name], g.color) end
  end
end
-- 이 대사의 캐릭터 트랙 (없으면 nil)
function C.voice_track(a) return (by_guid(a.class .. "/" .. a.owner .. "/" .. a.group .. "/L1")) end

-- 리전을 옮길 때 SHEET 트랙의 설명 칸도 같이 옮김
function C.note_item(from)
  local t = by_guid("SHEET")
  if not t then return end
  for i = 0, r.CountTrackMediaItems(t) - 1 do
    local it = r.GetTrackMediaItem(t, i)
    if math.abs(r.GetMediaItemInfo_Value(it, "D_POSITION") - from) < 0.01 then return it end
  end
end
function C.put_note(it, to, len)
  if not it then return end
  r.SetMediaItemInfo_Value(it, "D_POSITION", to)
  if len then r.SetMediaItemInfo_Value(it, "D_LENGTH", math.max(len, 0.9)) end
end
function C.move_note(from, to, len) C.put_note(C.note_item(from), to, len) end
-- 설명, 영상, 참고 트랙이 아닌지
function C.track_ok(t) return t ~= by_guid("SHEET") and t ~= by_guid("VIDEO") and t ~= by_guid("REF") end
-- 캐릭터 트랙 묶음 안에 있는 트랙인지
function C.is_voice(t)
  local v = by_guid("SC_Voice")
  local p = v and r.GetParentTrack(t)
  while p do if p == v then return true end; p = r.GetParentTrack(p) end
  return false
end

-- 트랙과 리전 만들기. 이미 있는 것은 그대로 두고 상태 색과 설명만 새로 고침
function C.build(list, skip)
local HOME = C.home()
made = 0
local tree, order = {}, {}
for _, a in ipairs(list) do
  local b, o, g = keys(a)
  if not tree[b] then tree[b] = { a = a, kids = {} }; order[#order + 1] = b end
  if not tree[o] then tree[o] = { a = a, kids = {} }; table.insert(tree[b].kids, o) end
  if not tree[g] then tree[g] = { a = a }; table.insert(tree[o].kids, g) end
end

r.Undo_BeginBlock()
r.PreventUIRefresh(1)
if not by_guid("SHEET") then
  add(0, "SHEET", "SHEET (notes)", 0, { 70, 70, 70 })
  add(1, "VIDEO", "VIDEO", 0, { 70, 70, 70 })
  local ref = add(2, "REF", "REF (not sent to master)", 0, { 70, 70, 70 })
  r.SetMediaTrackInfo_Value(ref, "B_MAINSEND", 0)
end
for _, b in ipairs(order) do
  local color = BUS[b] or BUS.SC_SFX
  local bus, bi = by_guid(b)
  if not bus then
    local i = r.CountTracks(0)
    add(i, b, b, 1, color); i = i + 1
    for x, o in ipairs(tree[b].kids) do
      add(i, o, tree[o].a.track or tree[o].a.owner, 1, color); i = i + 1
      for y, g in ipairs(tree[o].kids) do
        local close = y == #tree[o].kids and (x == #tree[b].kids and 2 or 1) or 0
        i = add_group(i, g, tree[g].a, color, close)
      end
    end
  else
    for _, o in ipairs(tree[b].kids) do
      local own, oi = by_guid(o)
      if not own then
        _, bi = by_guid(b)
        local i = bi + 1
        add(i, o, tree[o].a.track or tree[o].a.owner, 1, color); i = i + 1
        for y, g in ipairs(tree[o].kids) do i = add_group(i, g, tree[g].a, color, y == #tree[o].kids and 1 or 0) end
      else
        for _, g in ipairs(tree[o].kids) do
          if not by_guid(g) then _, oi = by_guid(o); add_group(oi + 1, g, tree[g].a, color, 0) end
        end
      end
    end
  end
end

------------------------------------------------------------------ 리전과 소리
local function source(name)
  if not HOME then return nil end
  local p = HOME .. "Sources/" .. name .. ".wav"
  if r.file_exists(p) then return p end
end
local function note(a)
  local t = { a.name, (a.who and a.who .. ": " or "") .. (a.desc or "") }
  if a.who then t[3] = a.dir; return table.concat(t, "\n") end
  local l = {}
  for _, k in ipairs { "prio", "state" } do if (a[k] or "") ~= "" then l[#l + 1] = a[k] end end
  if a.loop and a.loop ~= "" then l[#l + 1] = "Loop" end
  t[#t + 1] = table.concat(l, " / ")
  return table.concat(t, "\n")
end
local has, stop = {}, 0
for _, g in ipairs(M.regions()) do has[g.name] = g; stop = math.max(stop, g.b) end

local sheet_t = by_guid("SHEET")
local notes = {}
if sheet_t then
  for i = 0, r.CountTrackMediaItems(sheet_t) - 1 do
    local it = r.GetTrackMediaItem(sheet_t, i)
    notes[#notes + 1] = it
  end
end
local function note_at(p)
  for _, it in ipairs(notes) do if math.abs(r.GetMediaItemInfo_Value(it, "D_POSITION") - p) < 0.01 then return it end end
end
local function put(a, p, wav)
  local _, _, g = keys(a)
  local t = by_guid(g .. "/L1")
  if not t then return nil end
  local src = r.PCM_Source_CreateFromFile(wav)
  if not src then return nil end
  local len = r.GetMediaSourceLength(src)
  local it = r.AddMediaItemToTrack(t)
  r.SetMediaItemTake_Source(r.AddTakeToMediaItem(it), src)
  r.SetMediaItemInfo_Value(it, "D_POSITION", p)
  r.SetMediaItemInfo_Value(it, "D_LENGTH", len)
  r.GetSetMediaItemTakeInfo_String(r.GetActiveTake(it), "P_NAME", a.name, true)
  return len
end

local new, placed, empty, owner = 0, 0, 0, nil
stop = math.max(stop, r.GetProjectLength(0))
local pos = stop > 0 and stop + GAP_OWNER or 1
for _, a in ipairs(list) do
  local color = C.color(a)
  local grp = a.who and a.scene or a.owner       -- 대사는 장면마다, 효과음은 대상마다 띄우고 표시함
  local g = has[a.name]
  if not g then
    if owner and owner ~= grp then pos = pos + GAP_OWNER - GAP end
    if owner ~= grp and grp ~= "" then r.AddProjectMarker2(0, false, pos, 0, grp, -1, 0) end
    owner = grp
    local len = C.length(a)
    local wav = source(a.name)
    local l = wav and put(a, pos, wav)
    if l then len = l; placed = placed + 1 else empty = empty + 1 end
    r.AddProjectMarker2(0, true, pos, pos + len, a.name, -1, color)
    if sheet_t then
      local it = r.AddMediaItemToTrack(sheet_t)
      r.SetMediaItemInfo_Value(it, "D_POSITION", pos)
      r.SetMediaItemInfo_Value(it, "D_LENGTH", math.max(len, 0.9))
      r.GetSetMediaItemInfo_String(it, "P_NOTES", note(a), true)
    end
    pos = pos + math.max(len, 1) + GAP
    new = new + 1
  else
    local stop_at = g.b
    if #M.items_in(g.a, g.b) == 0 then
      local wav = source(a.name)
      local l = wav and put(a, g.a, wav)
      if l then
        placed = placed + 1
        stop_at = g.a + l
        for _, x in pairs(has) do
          if x ~= g and x.a >= g.a and x.a < stop_at + 0.1 then stop_at = nil; break end
        end
        if not stop_at then stop_at = g.a + l; skip[#skip + 1] = a.name .. " (the sound is long and overlaps the next region)" end
      else empty = empty + 1 end
    end
    r.SetProjectMarker3(0, g.id, true, g.a, stop_at, a.name, color)
    local it = note_at(g.a)
    if it then r.GetSetMediaItemInfo_String(it, "P_NOTES", note(a), true) end
  end
  if (a.no or "") ~= "" then C.set("no:" .. a.no, a.name) end
end

setx("built", "1")
if HOME then
r.RecursiveCreateDirectory(HOME .. "Sources", 0)
r.RecursiveCreateDirectory(HOME .. "Renders", 0)
end
r.PreventUIRefresh(-1)
r.Undo_EndBlock("Create tracks and regions from sheet", -1)
r.TrackList_AdjustWindows(false)
r.Main_OnCommand(40047, 0)                    -- 파형 그리기
r.UpdateArrange()
return { made = made, new = new, placed = placed, empty = empty }
end
return C
