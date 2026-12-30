-- HJ_0_SheetPanel.lua  |  효과음 시트와 대사 대본 창
-- 이름을 끌어 타임라인에 놓으면 그 자리에 리전이 생깁니다. 소리 위에 놓으면 소리 길이에 맞춥니다.
-- 엑셀 시트나 대본(워드, 한글, 메모장, 엑셀)을 창에 끌어다 놓으면 목록이 채워집니다. 한 번 더 실행하면 창이 닫힙니다.
-- 추가 확장 프로그램 없이 리퍼 기본 기능만 씁니다.
local r = reaper
local _, FILE = r.get_action_context()
local DIR = FILE:match("^(.*[/\\])")
local C = dofile(DIR .. "HJ_core.lua")
local M, T = C.M, "사운드 시트"
local PREF = "HJ_PANEL"

local C_ = {                                   -- 색
  bg = { 38, 40, 44 }, row = { 46, 49, 54 }, hot = { 58, 62, 69 }, sel = { 52, 84, 122 }, line = { 70, 74, 82 },
  text = { 228, 230, 233 }, dim = { 150, 155, 163 }, btn = { 62, 67, 75 }, btn_hot = { 78, 84, 94 }, key = { 58, 112, 176 },
  flag = { 226, 112, 72 }, scene = { 60, 66, 78 },
  none = { 105, 110, 118 }, empty = { 214, 160, 70 }, sound = { 86, 150, 222 }, done = { 92, 180, 108 }, warn = { 120, 88, 36 },
}
local STATES = { "none", "empty", "sound", "done" }
local LABEL = { none = "리전 없음", empty = "소리 없음", sound = "소리 있음", done = "내보냄" }

-- 대사 대본 쪽
local VL = { none = "리전 없음", empty = "녹음 전", sound = "녹음함", done = "내보냄", odd = "길이 확인", redo = "다시 녹음" }
local SPACE = { sfx = "HJ_SHEET", vo = "HJ_VO" }
local V = { on = false, mark = {}, rec = {}, src = "", sig = "", codes = {}, alias = {}, fix = {} }
local function lab(st) return (V.on and VL or LABEL)[st] end
local function own(a) return a.who or a.owner end

local L = {}                                   -- 목록 전체 (순서대로)
local view, sel, anchor = {}, {}, nil          -- 보이는 줄, 고른 이름, Shift 기준 줄
local owner_f, state_f, find, typing = "", "", "", false
local scroll, note, note_t = 0, "", 0
local list_y, list_h = 0, 0
local sheet, raw, news = "", nil, nil          -- 시트 경로, 마지막으로 읽은 내용, 바뀐 시트
local S = tonumber(r.GetExtState(PREF, "scale")) or 1
local change, tick, slow, ver = -1, 0, 0, nil
local cursor, last_name, last_t = -1, "", 0
local mouse = { cap = 0 }
local drag = nil
local function say(t) note = t; note_t = r.time_precise() end
local function px(n) return math.floor(n * S + 0.5) end

------------------------------------------------------------------ 목록 저장과 불러오기
local function clean(v) return (tostring(v or ""):gsub("[|\r\n\"]", " ")) end
local function split(v) local t = {}; for x in (v .. "|"):gmatch("(.-)|") do t[#t + 1] = x end; return t end
local function save_long(key, list)            -- 긴 목록은 30개씩 나눠 저장
  local n = 0
  for i = 1, #list, 30 do n = n + 1; C.set(key .. n, table.concat(list, "|", i, math.min(#list, i + 29))) end
  C.set(key .. "_n", n)
end
local function load_long(key)
  local t = {}
  for i = 1, tonumber(C.get(key .. "_n")) or 0 do for _, x in ipairs(split(C.get(key .. i))) do t[#t + 1] = x end end
  return t
end
local OWN = { "owner", "group", "class", "kind", "loop", "state", "path" }
local function save()
  local order, own, hide = {}, {}, {}
  for _, a in ipairs(L) do
    order[#order + 1] = a.name
    if a.manual then                           -- 직접 넣거나 붙여넣은 이름은 내용까지 프로젝트에 저장
      local t = { a.name, clean(a.desc), a.auto and "1" or "" }
      for i, k in ipairs(OWN) do t[i + 3] = clean(a[k]) end
      own[#own + 1] = table.concat(t, "|")
    end
    if a.hide then hide[#hide + 1] = a.name end
  end
  save_long("order", order)
  C.set("own_n", #own)
  for i, v in ipairs(own) do C.set("own" .. i, v) end
  save_long("hide", hide)
  C.set("sheet", sheet)
  if V.on then
    local m = {}
    for n, k in pairs(V.mark) do m[#m + 1] = n .. "=" .. k end
    table.sort(m); save_long("mark", m)
    m = {}
    for g in pairs(V.rec) do m[#m + 1] = g end
    table.sort(m); save_long("rec", m)
    C.set("src", V.src); C.set("sig", V.sig)
    for k, t in pairs { codes = V.codes, alias = V.alias, fix = V.fix } do
      local o = {}
      for a, b in pairs(t) do o[#o + 1] = a .. "\t" .. b:gsub("|", "\r") end
      table.sort(o); save_long(k, o)
    end
  end
  ver = string.format("%.3f", r.time_precise())  -- 다른 프로젝트로 바뀌거나 되돌리기 하면 이 값이 달라짐
  C.set("ver", ver)
  r.MarkProjectDirty(0)
end
local function guess(name)                     -- 이름만으로 만든 항목의 종류와 대상
  if V.on then
    local w = name:match("^VO_([^_]+)") or "ETC"
    return C.voice { name = name, who = w, code = w, desc = "" }
  end
  return C.guess(name)
end

local reg, extra = {}, 0                       -- 리전 { 이름 = … }, 목록에 없는 리전 수
local function by_name(list, n) for _, a in ipairs(list) do if a.name == n then return a end end end

-- 시트 내용을 목록에 합칩니다. 직접 정한 순서와 직접 넣은 이름은 지킵니다.
local function merge(sh, map)
  local by, out, used, old = {}, {}, {}, {}
  for _, a in ipairs(sh.all) do by[a.name] = a end
  for _, a in ipairs(L) do
    local n = map[a.name] or a.name
    old[n] = true
    if by[n] then by[n].hide = a.hide; if not used[n] then out[#out + 1] = by[n]; used[n] = true end
    elseif a.manual and not used[n] then out[#out + 1] = a; used[n] = true end
  end
  -- 새 이름은 시트에서 바로 위에 있던 줄 뒤에
  local prev = nil
  for _, a in ipairs(sh.all) do
    if not used[a.name] then
      local at = 0
      if prev then for i, b in ipairs(out) do if b.name == prev then at = i; break end end end
      table.insert(out, at + 1, a); used[a.name] = true
    end
    prev = a.name
  end
  L = out
end

function V.keep_no() for _, a in ipairs(L) do if (a.no or "") ~= "" then C.set("no:" .. a.no, a.name) end end end
function V.remark(map)                         -- 이름이 바뀌면 표시도 따라감
  local m = {}
  for n, k in pairs(V.mark) do m[map[n] or n] = k end
  V.mark = m
end

local function open_sheet(path)
  local s = C.slurp(path, true)
  local sh, err = C.parse(path, s)
  if not sh then r.MB(err, T, 0); return false end
  if #sh.all == 0 then r.MB("읽을 줄이 없어요.", T, 0); return false end
  local before = {}
  for _, a in ipairs(L) do before[a.name] = a.text or true end
  local first = #L == 0
  r.Undo_BeginBlock()
  local n, map = C.rename(sh.all, sh.seen)
  if V.on then
    V.remark(map)
    for k, t in pairs(before) do               -- 녹음한 뒤에 대사가 바뀐 줄
      local a = sh.seen[map[k] or k] and by_name(sh.all, map[k] or k)
      if a and a.text ~= t and reg[k] and reg[k].has then V.mark[a.name] = "redo" end
    end
  end
  merge(sh, map)
  sheet, raw, news = path, s, nil
  save()
  r.Undo_EndBlock("시트 반영", -1)
  local new, now = 0, {}
  for _, a in ipairs(L) do now[a.name] = true; if not before[a.name] then new = new + 1 end end
  if first then say("시트에서 " .. #sh.all .. "개를 읽었어요.")
  else
    local ren, gone = 0, 0
    for _ in pairs(map) do ren = ren + 1 end
    for k in pairs(before) do if not now[k] and not map[k] then gone = gone + 1 end end
    say("시트 반영: 새 이름 " .. (new - ren) .. "개, 바뀐 이름 " .. ren .. "개, 없어진 이름 " .. gone .. "개")
  end
  if #sh.skip > 0 then
    r.MB("이름에 문제가 있어서 빠진 줄 " .. #sh.skip .. "개:\n- " .. table.concat(sh.skip, "\n- ", 1, math.min(10, #sh.skip)), T, 0)
  end
  change = -1
  return true
end

local function load_table(k)
  local t = {}
  for _, x in ipairs(load_long(k)) do
    local a, b = x:match("^(.-)\t(.*)$")
    if a then t[a] = b:gsub("\r", "|") end
  end
  return t
end
function V.sign(s)                             -- 파일 내용이 바뀌었는지 보는 값
  local h = 0
  for i = 1, #s, 4096 do for _, b in ipairs { s:byte(i, i + 4095) } do h = (h * 31 + b) & 0xFFFFFFFF end end
  return #s .. ":" .. h
end
function V.set(on)
  V.on = on; C.space(SPACE[on and "vo" or "sfx"])
end

local function load_project(moved)               -- moved: 다른 프로젝트로 옮겨 옴
  local m = C.peek(SPACE.sfx, "mode")
  if moved and m ~= "" then V.set(m == "vo") end
  V.review, V.job, V.srcnews, V.src_raw, V.mark, V.rec = nil, nil, nil, nil, {}, {}
  L, sel, anchor, news, raw, note = {}, {}, nil, nil, nil, ""
  owner_f, state_f, find, typing = "", "", "", false
  ver = C.get("ver")
  sheet = C.get("sheet")
  local by = {}
  if sheet ~= "" then
    local s, sh = C.slurp(sheet, true), nil
    if s then sh = C.parse(sheet, s) end
    if sh then for _, a in ipairs(sh.all) do by[a.name] = a end; raw = s
    else say((V.on and "script.csv" or "시트 파일") .. "를 못 찾았어요. 창에 다시 끌어다 놓으세요.") end
  end
  if V.on then
    for _, x in ipairs(load_long("mark")) do local n, k = x:match("^(.-)=(.*)$"); if n then V.mark[n] = k end end
    for _, g in ipairs(load_long("rec")) do if g ~= "" then V.rec[g] = true end end
    V.src, V.sig = C.get("src"), C.get("sig")
    V.codes, V.alias, V.fix = load_table("codes"), load_table("alias"), load_table("fix")
    if V.src ~= "" then
      V.src_raw = C.slurp(V.src)
      if V.src_raw and V.sign(V.src_raw) ~= V.sig then V.srcnews = true end
    end
  end
  for i = 1, tonumber(C.get("own_n")) or 0 do
    local p = split(C.get("own" .. i))
    if p[1] ~= "" and not by[p[1]] then
      local a = guess(p[1]); a.desc = p[2] or ""; a.manual = true; a.auto = p[3] == "1" or nil
      if not V.on then for k, key in ipairs(OWN) do if (p[k + 3] or "") ~= "" then a[key] = p[k + 3] end end end
      by[p[1]] = a
    end
  end
  local hide = {}
  for _, n in ipairs(load_long("hide")) do hide[n] = true end
  for _, n in ipairs(load_long("order")) do
    if n ~= "" and by[n] == nil and not by["\0" .. n] then       -- 시트를 못 읽어도 이름은 남김
      if raw == nil then by[n] = guess(n) end
    end
    if by[n] and not by["\0" .. n] then L[#L + 1] = by[n]; by[n].hide = hide[n]; by["\0" .. n] = true end
  end
  if #L == 0 and raw and C.get("order_n") == "" then  -- HJ_4로 만든 프로젝트는 시트 순서 그대로
    merge({ all = C.parse(sheet, raw).all }, {})
    for _, a in ipairs(L) do by["\0" .. a.name] = true end
  end
  -- 프로젝트를 닫아 둔 사이에 시트가 바뀌었으면 알림
  if raw then
    for n in pairs(by) do if n:sub(1, 1) ~= "\0" and not by["\0" .. n] then news = raw; break end end
  end
  change = -1
end

------------------------------------------------------------------ 상태
function V.others()                            -- 다른 탭의 목록에 있는 이름
  local t, o = {}, SPACE[V.on and "sfx" or "vo"]
  for i = 1, tonumber(C.peek(o, "order_n")) or 0 do for _, x in ipairs(split(C.peek(o, "order" .. i))) do t[x] = true end end
  return t
end
-- 말 길이에 비해 너무 길거나 짧은 녹음 찾기. 같은 캐릭터의 말 빠르기를 기준으로 봄
function V.flags()
  local rate = {}
  for _, a in ipairs(L) do
    local g = reg[a.name]
    a.flag, a.rate = nil, nil
    if g and g.has and a.sec and a.text ~= "" and a.text:sub(1, 1) ~= "(" then
      a.rate = (g.b - g.a) / a.sec
      rate[a.code] = rate[a.code] or {}; table.insert(rate[a.code], a.rate)
    end
  end
  for _, t in pairs(rate) do table.sort(t); t.mid = #t >= 4 and t[(#t + 1) // 2] or 1 end
  for _, a in ipairs(L) do
    if a.rate then
      local mid = rate[a.code].mid
      local q = a.rate / mid
      if (q > 2 or q < 0.5) and math.abs(a.rate - mid) * a.sec > 0.8 and V.mark[a.name] ~= "fine" then a.flag = "odd" end
    end
    if V.mark[a.name] == "redo" and reg[a.name] and reg[a.name].has then a.flag = "redo" end
  end
end

local function refresh()
  reg, extra = {}, 0
  local at = {}
  local list = M.regions()
  for _, g in ipairs(list) do reg[g.name] = g end
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    if M.is_audio(it) and r.GetMediaItemInfo_Value(it, "B_MUTE") == 0 then at[#at + 1] = r.GetMediaItemInfo_Value(it, "D_POSITION") end
  end
  for _, g in ipairs(list) do
    for _, p in ipairs(at) do if p >= g.a - 0.0005 and p < g.b then g.has = true; break end end
  end
  local home, known, lost = C.home(), V.others(), false
  for i = #L, 1, -1 do                          -- 되돌리기로 사라진 자동 번호(_02 …)는 목록에서도 뺌
    if L[i].auto and not reg[L[i].name] then table.remove(L, i); lost = true end
  end
  for _, a in ipairs(L) do
    known[a.name] = true
    local g = reg[a.name]
    a.st = not g and "none" or not g.has and "empty"
      or home and r.file_exists(home .. "Renders/" .. a.name .. ".wav") and "done" or "sound"
  end
  for _, g in ipairs(list) do if not known[g.name] then extra = extra + 1 end end
  if V.on then V.flags() end
  if lost then save() end
end
local function filter()
  view = {}
  local q = find:lower()
  for i, a in ipairs(L) do
    if not a.hide and (owner_f == "" or own(a) == owner_f) and (state_f == "" or a.st == state_f or a.flag == state_f)
      and (q == "" or a.name:lower():find(q, 1, true) or (a.desc or ""):lower():find(q, 1, true) or (a.who or ""):lower():find(q, 1, true)) then
      a.i = i; view[#view + 1] = a
    end
  end
end
local function picked()
  local t = {}
  for _, a in ipairs(view) do if sel[a.name] then t[#t + 1] = a end end
  return t
end

------------------------------------------------------------------ 리전 만들기
local function clock(t) return string.format("%d:%05.2f", math.floor(t / 60), t % 60) end
local function free_name(name)                 -- 이미 있으면 다음 번호 (_02, _03 …)
  if not reg[name] then return name end
  local base, n = name:match("^(.-)_(%d+)$")
  if not base then base, n = name, "0" end
  local k = tonumber(n)
  repeat k = k + 1 until not reg[string.format("%s_%02d", base, k)]
  return string.format("%s_%02d", base, k)
end
-- 놓은 소리와 함께 묶을 소리들의 앞뒤. 고른 소리들이면 겹친 것끼리 묶음을 나눔
local function clusters(it)
  local list, picked_one = {}, r.IsMediaItemSelected(it)
  local parent = r.GetParentTrack(r.GetMediaItemTrack(it))
  for i = 0, r.CountMediaItems(0) - 1 do
    local x = r.GetMediaItem(0, i)
    local ok
    if picked_one then ok = r.IsMediaItemSelected(x)
    else ok = x == it or (parent and r.GetParentTrack(r.GetMediaItemTrack(x)) == parent) end
    if ok and M.is_audio(x) then
      local a = r.GetMediaItemInfo_Value(x, "D_POSITION")
      list[#list + 1] = { a = a, b = a + r.GetMediaItemInfo_Value(x, "D_LENGTH"), hit = x == it }
    end
  end
  table.sort(list, function(p, q) return p.a < q.a end)
  local out = {}
  for _, x in ipairs(list) do
    local g = out[#out]
    if g and x.a < g.b - 0.0005 then g.b = math.max(g.b, x.b); g.hit = g.hit or x.hit
    else out[#out + 1] = { a = x.a, b = x.b, hit = x.hit } end
  end
  if picked_one then return out end
  for _, g in ipairs(out) do if g.hit then return { g } end end
  return {}
end
local function crosses(a, b, skip)
  local n, hit = 0, nil
  for _, g in ipairs(M.regions()) do
    if g.id ~= skip and g.a < b - 0.0005 and g.b > a + 0.0005 then n = n + 1; hit = hit or g end
  end
  return hit, n
end
local function at_time(t)
  for _, g in ipairs(M.regions()) do if t >= g.a and t < g.b then return g end end
end
local function has_sound(g) return #M.items_in(g.a, g.b) > 0 end
-- 번호가 늘어난 변형(_02 …)도 목록에 넣음
local function variant(a)
  local v = {}
  for k, w in pairs(a) do v[k] = w end
  v.name, v.manual, v.auto, v.no, v.hide = free_name(a.name), true, true, nil, nil
  for i, b in ipairs(L) do if b == a then table.insert(L, i + 1, v); break end end
  save()
  return v
end
-- 대사: 이름 붙은 소리를 캐릭터 트랙으로 옮기고 소리에도 이름을 적음
function V.settle(a, x, y)
  if not V.on then return end
  local items = M.items_in(x, y)
  if #items == 0 then return end
  V.mark[a.name] = nil
  local t = C.voice_track(a)
  for _, k in ipairs(items) do
    r.GetSetMediaItemTakeInfo_String(r.GetActiveTake(k.it), "P_NAME", a.name, true)
    if t and r.GetParentTrack(k.track) ~= r.GetParentTrack(t) then
      V.rec[r.GetTrackGUID(k.track)] = true    -- 녹음이 들어 있던 트랙은 기억해 둠
      r.MoveMediaItemToTrack(k.it, t)
    end
  end
end
function V.retire(g, keep)                     -- 전 테이크는 지우지 않고 음소거
  for _, k in ipairs(M.items_in(g.a, g.b)) do
    local stay = false
    for _, c in ipairs(keep) do if k.a >= c.a - 0.0005 and k.a < c.b then stay = true end end
    if not stay then r.SetMediaItemInfo_Value(k.it, "B_MUTE", 1) end
  end
end
-- 대사 여러 줄을 소리 여러 조각에 차례로. 붙인 이름 목록과 못 붙인 수를 돌려줌
function V.names(lines, cl)
  local mine, take, todo, left = {}, {}, {}, 0
  for _, a in ipairs(L) do mine[a.name] = true end
  local function hits(g, c) return g.a < c.b - 0.0005 and g.b > c.a + 0.0005 end
  local all = M.regions()
  for i = 1, math.min(#lines, #cl) do take[lines[i].name] = true end
  for i = 1, math.min(#lines, #cl) do
    local block = false
    for _, g in ipairs(all) do
      if hits(g, cl[i]) and not take[g.name] then
        if not mine[g.name] then block = true
        else                                   -- 다른 대사의 소리가 겹쳐 있으면 건드리지 않음
          for _, k in ipairs(M.items_in(g.a, g.b)) do
            local inside = false
            for _, c in ipairs(cl) do if k.a >= c.a - 0.0005 and k.a < c.b then inside = true end end
            if not inside then block = true end
          end
        end
      end
    end
    if block then left = left + 1 else todo[#todo + 1] = { a = lines[i], c = cl[i] } end
  end
  take = {}
  local keep = {}
  for _, o in ipairs(todo) do take[o.a.name] = o; keep[#keep + 1] = o.c end
  for _, g in ipairs(all) do
    local o, over = take[g.name], false
    for _, c in ipairs(keep) do if hits(g, c) then over = true end end
    if o then
      o.note = o.note or C.note_item(g.a)
      V.retire(g, keep)
      r.DeleteProjectMarker(0, g.id, true)
    elseif over and mine[g.name] then r.DeleteProjectMarker(0, g.id, true); reg[g.name] = nil end
  end
  local made = {}
  for _, o in ipairs(todo) do
    local id = r.AddProjectMarker2(0, true, o.c.a, o.c.b, o.a.name, -1, C.color(o.a))
    reg[o.a.name] = { a = o.c.a, b = o.c.b, name = o.a.name, id = id }
    C.put_note(o.note, o.c.a, o.c.b - o.c.a)
    made[#made + 1] = o.a.name
  end
  for _, o in ipairs(todo) do V.settle(o.a, o.c.a, o.c.b) end
  return made, left
end

-- 이름 a를 구간 x~y에. 같은 이름의 빈 리전이 있으면 옮겨 오고, 이미 소리가 있으면 다음 번호로
local function add_region(a, x, y)
  local g = reg[a.name]
  local old = g and has_sound(g)
  if old and V.on then V.retire(g, { { a = x, b = y } }) end
  if g and (V.on or not old) then
    r.SetProjectMarker3(0, g.id, true, x, y, a.name, C.color(a))
    C.move_note(g.a, x, y - x)
    reg[a.name] = { a = x, b = y, name = a.name, id = g.id }
    V.settle(a, x, y)
    return a.name, old and "전 테이크는 음소거" or "빈 리전을 옮겨 옴"
  end
  local b = g and variant(a) or a
  local i = r.AddProjectMarker2(0, true, x, y, b.name, -1, C.color(b))
  reg[b.name] = { a = x, b = y, name = b.name, id = i }
  return b.name, g and "같은 이름이 있어서 번호를 올림" or nil
end
-- 있는 리전 g의 이름을 a로 (구간도 x~y로)
local function assign(g, a, x, y)
  local cur = reg[a.name]
  if cur and cur.id ~= g.id then
    if has_sound(cur) and V.on then
      V.retire(cur, { { a = x, b = y } }); r.DeleteProjectMarker(0, cur.id, true); reg[g.name] = nil
    elseif has_sound(cur) then a = variant(a)
    else
      local known = false
      for _, b in ipairs(L) do if b.name == g.name then known = true end end
      if known then                             -- 두 이름을 맞바꿈
        r.SetProjectMarker3(0, cur.id, true, cur.a, cur.b, g.name, cur.color or 0)
        reg[g.name] = cur
      else r.DeleteProjectMarker(0, cur.id, true) end
    end
  elseif reg[g.name] and reg[g.name].id == g.id then reg[g.name] = nil end
  r.SetProjectMarker3(0, g.id, true, x, y, a.name, C.color(a))
  C.move_note(g.a, x, y - x)
  reg[a.name] = { a = x, b = y, name = a.name, id = g.id }
  V.settle(a, x, y)
  return a.name
end
-- 소리 묶음 하나에 이름 붙이기. 이미 리전 안에 든 소리면 그 리전을 씀
local function name_sound(a, cl)
  local g, n = crosses(cl.a, cl.b)
  if not g then return add_region(a, cl.a, cl.b) end
  if n > 1 or cl.a < g.a - 0.0005 or cl.a >= g.b then return nil end
  local x, y = cl.a, cl.b
  for _, k in ipairs(M.items_in(g.a, g.b)) do   -- 다른 소리도 든 리전이면 길이는 그대로
    if k.a < cl.a - 0.0005 or k.a > cl.b then x, y = g.a, g.b; break end
  end
  if crosses(x, y, g.id) then return nil end
  if g.name == a.name then
    r.SetProjectMarker3(0, g.id, true, x, y, a.name, C.color(a)); C.move_note(g.a, x, y - x)
    return a.name, "소리 길이에 맞춤"
  end
  return assign(g, a, x, y), (g.name ~= "" and g.name or "이름 없는 리전") .. "의 이름을 바꿈"
end

-- 놓기 전에 무슨 일이 생길지 한 줄로
local function preview(list, t, it)
  local a = list[1]
  local cur = a and reg[a.name]
  local again = cur and has_sound(cur) and V.on and " (전 테이크는 음소거)" or cur and has_sound(cur) and " (" .. free_name(a.name):match("_%d+$") .. "로)" or ""
  if it and M.is_audio(it) then
    local n = #clusters(it)
    if #list > 1 then return n > 1 and "고른 소리 " .. n .. "묶음에 차례로" or "한 소리에는 첫 이름만" end
    return "이 소리에 이름 붙이기" .. again
  end
  local g = at_time(t)
  if g and #list == 1 then
    if g.name == a.name then return "이미 그 이름" end
    return "이름 바꾸기: " .. (g.name ~= "" and g.name or "이름 없음") .. again
  end
  if #list > 1 then return clock(t) .. "부터 " .. #list .. "개 늘어놓기" end
  return clock(t) .. (cur and again == "" and " 로 빈 리전 옮기기" or " 에 새 리전") .. again
end

local function drop(list, t, it)
  refresh()
  r.Undo_BeginBlock()
  local made, left, why = {}, 0, nil
  local g = at_time(t)
  if it and M.is_audio(it) then                -- 소리 위에 놓음
    local cl = clusters(it)
    if V.on then made, left = V.names(list, cl); left = left + math.max(0, #list - #cl) end
    for i, a in ipairs(V.on and {} or list) do
      local n, w
      if cl[i] then n, w = name_sound(a, cl[i]) end
      if n then made[#made + 1] = n; why = w else left = left + 1 end
    end
  elseif g and #list == 1 then                 -- 있는 리전 안에 놓음
    if g.name == list[1].name then why = "이미 그 이름이에요." else
      made[1] = assign(g, list[1], g.a, g.b)
      why = (g.name ~= "" and g.name or "이름 없는 리전") .. "의 이름을 바꿈"
    end
  else                                         -- 빈 자리에 놓음: 순서대로 늘어놓기
    local p = t
    for i, a in ipairs(list) do
      local len = C.length(a)
      local own = reg[a.name] and not has_sound(reg[a.name]) and reg[a.name].id or nil
      local c = crosses(p, p + len, own)
      if i == 1 and c and c.a - p >= 0.2 then len = c.a - p; c = nil end
      while c do p = c.b + 1; c = crosses(p, p + len, own) end
      made[#made + 1], why = add_region(a, p, p + len)
      p = p + len + 1
    end
  end
  if V.on then save() end
  r.Undo_EndBlock("시트 이름으로 리전 만들기", -1)
  r.UpdateArrange()
  if #made == 0 then say(why or "다른 리전과 겹쳐서 만들지 않았어요.")
  elseif #made == 1 and left == 0 then say(made[1] .. (why and " (" .. why .. ")" or " 만듦"))
  else say("리전 " .. #made .. "개" .. (left > 0 and ". 소리가 모자라서 " .. left .. "개 남음" or " 만듦")) end
  change = -1
end

local function put_all(list, tracks)
  refresh()
  local todo = {}
  for _, a in ipairs(list) do if not reg[a.name] then todo[#todo + 1] = a end end
  if tracks then
    local R = C.build(list, {})
    say("트랙 " .. R.made .. "개, 리전 " .. R.new .. "개 만듦. 넣은 소리 " .. R.placed .. "개")
  elseif #todo == 0 then say("리전이 이미 다 있어요."); return
  else
    r.Undo_BeginBlock()
    local p = r.GetProjectLength(0)
    for _, g in pairs(reg) do p = math.max(p, g.b) end
    p = p > 0 and p + 2 or 1
    for _, a in ipairs(todo) do local len = C.length(a); add_region(a, p, p + len); p = p + len + 1 end
    r.Undo_EndBlock("시트 전체로 리전 만들기", -1)
    say("리전 " .. #todo .. "개를 순서대로 만듦")
  end
  r.Main_OnCommand(40295, 0)
  r.UpdateArrange(); change = -1
end

local function go(a)
  local g = reg[a.name] or a.id and a
  if not g then return false end
  r.SetEditCurPos(g.a, true, false)
  r.GetSet_LoopTimeRange(true, false, g.a, g.b, false)
  cursor = r.GetCursorPosition()
  return true
end
local function show_row(i)
  local top, bot = (i - 1) * px(26), i * px(26)
  if top < scroll then scroll = top elseif bot > scroll + (list_h or 0) then scroll = bot - (list_h or 0) end
end
local function next_empty()
  for _, want in ipairs { "empty", "none" } do
    for i, a in ipairs(view) do
      if a.st == want then
        sel = { [a.name] = true }; anchor = i; go(a); show_row(i)
        say(want == "empty" and (V.on and "녹음할 차례예요." or "소리를 만들 차례: " .. a.name) or "리전이 없어요. 타임라인에 끌어다 놓으세요.")
        return
      end
    end
  end
  say(V.on and "녹음할 대사가 없어요. 다 채웠어요." or "빈 소리가 없어요. 다 채웠어요.")
end
local function run(f)
  HJ_QUIET, HJ_NAMES = true, V.others()
  for _, a in ipairs(L) do HJ_NAMES[a.name] = true end
  local ok, e = pcall(dofile, DIR .. f)
  HJ_QUIET, HJ_NAMES = nil, nil
  if not ok then r.MB("실행하지 못했어요.\n" .. tostring(e), T, 0) end
  change = -1
end

-- 검사하고 문제가 없으면 바로 렌더 창으로
local function export()
  if not C.home() then r.MB("먼저 프로젝트를 저장해 주세요 (Ctrl+S).\n저장한 폴더 옆 Renders에 파일이 생겨요.", T, 0); return end
  refresh()
  local known = V.others()
  for _, a in ipairs(L) do known[a.name] = true end
  local bad, empty, n = M.check(known)
  if n == 0 then say("리전이 없어요. 이름을 타임라인에 끌어다 놓으세요."); return end
  if empty == n then say("소리가 든 리전이 없어요."); return end
  if #L > 0 then
    for _, g in ipairs(M.regions()) do
      if not known[g.name] and has_sound(g) then bad[#bad + 1] = { name = g.name, text = (g.name ~= "" and g.name or "(이름 없음)") .. ": 목록에 없는 이름" } end
    end
  end
  if #bad > 0 then
    local t = {}
    for i = 1, math.min(12, #bad) do t[i] = "- " .. bad[i].text end
    if #bad > 12 then t[#t + 1] = "… 그 밖에 " .. (#bad - 12) .. "개" end
    if r.MB("확인할 것 " .. #bad .. "개\n\n" .. table.concat(t, "\n") .. "\n\n그래도 내보낼까요?", T, 4) ~= 6 then
      local g = reg[bad[1].name]
      if g then go(g); if known[g.name] then sel = { [g.name] = true } end; say("첫 번째 문제로 이동했어요.") end
      return
    end
  end
  say("소리가 든 리전 " .. (n - empty) .. "개를 내보내요." .. (empty > 0 and " 빈 리전 " .. empty .. "개는 빠져요." or ""))
  run("HJ_3_RenderSetup.lua")
end

-- 타임라인의 리전과 소리를 목록 순서대로 다시 늘어놓기
local function arrange()
  refresh()
  local all, order, used = M.regions(), {}, {}
  for _, a in ipairs(L) do if reg[a.name] and not used[reg[a.name].id] then local g = reg[a.name]; g.owner = V.on and a.scene or a.owner; order[#order + 1] = g; used[g.id] = true end end
  if #order < 2 then say("목록에 있는 리전이 두 개 이상이어야 해요."); return end
  for _, g in ipairs(all) do if not used[g.id] then order[#order + 1] = g end end
  local first = math.huge
  for i, g in ipairs(all) do
    first = math.min(first, g.a)
    for j = i + 1, #all do
      if all[j].a < g.b - 0.0005 and all[j].b > g.a + 0.0005 then r.MB(g.name .. " 과(와) " .. all[j].name .. " 리전이 겹쳐 있어요.\n먼저 떼어 놓아 주세요.", T, 0); return end
    end
  end
  local loose, auto = 0, 0
  for _, g in ipairs(order) do g.items = {}; g.stop = g.b end
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    local p = r.GetMediaItemInfo_Value(it, "D_POSITION")
    local home = nil
    for _, g in ipairs(order) do if p >= g.a - 0.0005 and p < g.b then home = g; break end end
    if home then
      home.items[#home.items + 1] = { it = it, p = p }
      if M.is_audio(it) then home.stop = math.max(home.stop, p + r.GetMediaItemInfo_Value(it, "D_LENGTH")) end
    elseif M.is_audio(it) then loose = loose + 1 end
  end
  for i = 0, r.CountTracks(0) - 1 do
    local t = r.GetTrack(0, i)
    for e = 0, r.CountTrackEnvelopes(t) - 1 do if r.CountEnvelopePoints(r.GetTrackEnvelope(t, e)) > 1 then auto = auto + 1 end end
  end
  local q = "리전 " .. #order .. "개와 안에 든 소리를 목록 순서대로 옮길까요?\nCtrl+Z로 되돌릴 수 있어요."
  if loose > 0 then q = q .. "\n\n주의: 리전 밖 소리 " .. loose .. "개는 그 자리에 남아요." end
  if auto > 0 then q = q .. "\n\n주의: 트랙 오토메이션은 같이 옮겨지지 않아요." end
  if r.MB(q, T, 1) ~= 1 then return end
  r.Undo_BeginBlock(); r.PreventUIRefresh(1)
  local pos, owner, mark = first, nil, {}
  for _, m in ipairs(M.markers()) do mark[m.name] = mark[m.name] or m end
  for _, g in ipairs(order) do
    if owner and g.owner ~= owner then pos = pos + 3 end
    if g.owner and g.owner ~= owner and mark[g.owner] then
      r.SetProjectMarker3(0, mark[g.owner].id, false, pos, 0, g.owner, mark[g.owner].color); mark[g.owner] = nil
    end
    owner = g.owner
    for _, x in ipairs(g.items) do r.SetMediaItemInfo_Value(x.it, "D_POSITION", x.p + pos - g.a) end
    r.SetProjectMarker3(0, g.id, true, pos, pos + g.b - g.a, g.name, g.color)
    pos = pos + g.stop - g.a + 1
  end
  r.PreventUIRefresh(-1); r.Undo_EndBlock("타임라인을 목록 순서로 정리", -1)
  r.UpdateArrange(); change = -1
  say("리전 " .. #order .. "개를 목록 순서대로 늘어놓았어요.")
end

-- 진행 상황을 엑셀에서 열리는 CSV로
local function progress()
  local home = C.home()
  if not home then say("먼저 프로젝트를 저장해 주세요 (Ctrl+S)."); return end
  refresh()
  local t = { V.on and "번호,파일이름,캐릭터,대사,진행,길이(초)" or "No,이름,대상,설명,진행,길이(초)" }
  for _, a in ipairs(L) do
    if not a.hide then
      local g = reg[a.name]
      local v = { a.no or "", a.name, own(a), a.desc or "", lab(a.flag or a.st), g and g.has and string.format("%.2f", g.b - g.a) or "" }
      for i, x in ipairs(v) do if x:find('[,"\n]') then v[i] = '"' .. x:gsub('"', '""') .. '"' end end
      t[#t + 1] = table.concat(v, ",")
    end
  end
  local file = V.on and "Script_Progress.csv" or "SoundList_Progress.csv"
  if not C.X.write(home .. file, "\239\187\191" .. table.concat(t, "\r\n") .. "\r\n") then
    r.MB("파일을 쓰지 못했어요.\n" .. file .. "가 엑셀에서 열려 있으면 닫아 주세요.", T, 0); return
  end
  say("프로젝트 폴더에 " .. file .. "로 저장했어요.")
end

-- 내보낸 파일을 시트의 경로 칸대로 폴더에 나눠 복사
local function to_unreal()
  local home = C.home()
  if not home then say("먼저 프로젝트를 저장해 주세요 (Ctrl+S)."); return end
  refresh()
  local base, n, fail = {}, 0, 0
  local function stem(v) return (v:gsub("_%d+$", "")) end
  for _, a in ipairs(L) do if (a.path or "") ~= "" then base[stem(a.name)] = base[stem(a.name)] or a.path end end
  local plain = { SC_UI = "Content/Audio/UI", SC_BGM = "Content/Audio/BGM" }
  for _, a in ipairs(L) do
    if a.st == "done" then
      local d = (a.path or "") ~= "" and a.path or base[stem(a.name)] or a.who and "Content/Audio/VO/" .. a.code or plain[a.class] or "Content/Audio/SFX"
      d = d:gsub("\\", "/"):gsub("^/+", ""):gsub("/+$", "")
      if d:find("..", 1, true) or d:find('[:*?"<>|]') then d = "Content/Audio/SFX" end
      local dir = home .. "Unreal/" .. d .. "/"
      r.RecursiveCreateDirectory(dir, 0)
      local s = C.slurp(home .. "Renders/" .. a.name .. ".wav")
      local f = s and io.open(dir .. a.name .. ".wav", "wb")
      if f then f:write(s); f:close(); n = n + 1 else fail = fail + 1 end
    end
  end
  if n + fail == 0 then say("아직 내보낸 파일이 없어요.")
  else say("Unreal 폴더에 " .. n .. "개를 나눠 담았어요." .. (fail > 0 and " 실패 " .. fail .. "개" or "")) end
end

------------------------------------------------------------------ 목록 고치기
local function add_name()
  local ok, v = r.GetUserInputs("이름 추가", 2, "이름 (영문 숫자 _),설명,extrawidth=260", "SW_,")
  if not ok then return end
  local n, d = v:match("^(.-),(.*)$")
  n = C.trim(n):gsub("%s+", "_")
  if not n:match("^[%w_]+$") or n == "SW_" then r.MB("영문, 숫자, 밑줄(_)만 써 주세요.", T, 0); return end
  if not n:match("_%d%d$") then n = n:gsub("_+$", "") .. "_01" end
  for _, a in ipairs(L) do if a.name == n then a.hide = nil; say("이미 목록에 있어요."); save(); return end end
  local a = guess(n); a.desc, a.manual = C.trim(d), true
  local at = #L
  for i, b in ipairs(L) do if sel[b.name] then at = i end end
  table.insert(L, at + 1, a)
  sel = { [n] = true }; save(); change = -1
  say(n .. " 추가함")
end
local function rename_own(a)
  local ok, v = r.GetUserInputs("이름 바꾸기", 2, "이름,설명,extrawidth=260", a.name .. "," .. (a.desc or ""):gsub(",", " "))
  if not ok then return end
  local n, d = v:match("^(.-),(.*)$")
  n = C.trim(n)
  if not n:match("^[%w_]+$") then r.MB("영문, 숫자, 밑줄(_)만 써 주세요.", T, 0); return end
  for _, b in ipairs(L) do if b ~= a and b.name == n then r.MB("같은 이름이 있어요.", T, 0); return end end
  local g = reg[a.name]
  if g and n ~= a.name and g.id then
    r.Undo_BeginBlock()
    r.SetProjectMarker3(0, g.id, true, g.a, g.b, n, g.color)
    r.Undo_EndBlock("리전 이름 바꾸기", -1)
  end
  a.name, a.desc = n, C.trim(d); sel = { [n] = true }; save(); change = -1
end
-- 고른 줄들을 보이는 줄 to 앞으로 옮김
local function reorder(to)
  local mv, rest, before = {}, {}, view[to]
  while before and sel[before.name] do to = to + 1; before = view[to] end
  for _, a in ipairs(L) do if sel[a.name] and not a.hide then mv[#mv + 1] = a else rest[#rest + 1] = a end end
  local at = #rest
  if before then for i, a in ipairs(rest) do if a == before then at = i - 1 end end
  elseif #view > 0 then
    local last
    for i = #view, 1, -1 do if not sel[view[i].name] then last = view[i]; break end end
    for i, a in ipairs(rest) do if a == last then at = i end end
  end
  for i, a in ipairs(mv) do table.insert(rest, at + i, a) end
  L = rest; save(); change = -1
end

local function menu(t) gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y; return gfx.showmenu(table.concat(t, "|")) end
local function menu_do(list)                    -- "" 는 구분선, 하위 메뉴는 앞에 > 와 < 를 붙임
  local t, f = {}, {}
  for _, m in ipairs(list) do
    if m == "" then t[#t + 1] = ""
    else
      t[#t + 1] = (m.sub or "") .. (m.off and "#" or "") .. (m.on and "!" or "") .. m[1]
      if m.sub ~= ">" then f[#f + 1] = m[2] or function() end end
    end
  end
  local k = menu(t)
  if k > 0 and f[k] then f[k]() end
end
local function from_regions()
  refresh()
  local known, n, odd = {}, 0, 0
  for _, a in ipairs(L) do known[a.name] = a end
  local rg = M.regions()
  table.sort(rg, function(x, y) return x.a < y.a end)
  for _, g in ipairs(rg) do
    if known[g.name] then known[g.name].hide = nil
    elseif not g.name:match("^[%w_]+$") then odd = odd + 1
    else local a = guess(g.name); a.manual = true; L[#L + 1] = a; known[g.name] = a; n = n + 1 end
  end
  save(); change = -1
  say("리전 이름 " .. n .. "개를 목록에 넣음" .. (odd > 0 and ". 영문이 아닌 이름 " .. odd .. "개는 뺌" or ""))
end
local function pick_sheet()
  local ok, p = r.GetUserFileNameForRead((C.home() or "") .. "*.xlsx", "사운드 시트 고르기 (.xlsx, .csv)", "")
  if ok then open_sheet(p) end
end

------------------------------------------------------------------ 대사 대본: 불러와서 확인하기
function V.tab(on)                             -- 효과음 시트 / 대사 대본 바꾸기
  if V.on == on then return end
  r.SetProjExtState(0, SPACE.sfx, "mode", on and "vo" or "sfx")
  r.SetExtState(PREF, "mode", on and "vo" or "sfx", true)
  V.set(on); load_project(); scroll = 0; drag = nil
end
function V.rebuild()
  local R = V.review
  local old, taken = {}, {}
  for n in pairs(reg) do taken[n] = true end
  local has = {}
  for _, a in ipairs(L) do
    has[a.who] = true
    if R.add then taken[a.name] = true; V.codes[a.who] = a.code elseif not V.codes[a.who] then V.codes[a.who] = a.code end
  end
  R.fixed = R.add and has or {}                -- 이미 목록에 있는 캐릭터의 영문 이름은 여기서 못 바꿈
  for _, a in ipairs(R.add and {} or L) do old[#old + 1] = { name = a.name, who = a.who, code = a.code, text = a.text, redo = V.mark[a.name] == "redo" or nil, hide = a.hide } end
  for _, o in ipairs(R.rows) do if o.kind == "line" and V.alias[o.who] and V.alias[o.who] ~= "-" then o.who = V.alias[o.who] end end
  for _, o in ipairs(R.rows) do if o.kind == "line" and V.alias[o.who] == "-" then C.script.fix(o, "note") end end
  R.list, R.info = C.script.build(R.rows, V.codes, old, taken)
  R.who = {}
  local n, sc = {}, {}
  for _, o in ipairs(R.rows) do o.mark = nil end
  for _, a in ipairs(R.list) do
    a.row.mark = a.mark
    if not n[a.who] then n[a.who] = 0; R.who[#R.who + 1] = a.who end
    n[a.who] = n[a.who] + 1
    if a.sc ~= "" then sc[a.sc] = true end
  end
  R.count, R.scenes = n, 0
  for _ in pairs(sc) do R.scenes = R.scenes + 1 end
  R.again = #old > 0
end
function V.start(s, path, name)                -- 대본 내용을 읽어 확인 화면으로
  local ok, rows, err = pcall(C.script.read, s)
  if not ok then r.MB("대본을 읽지 못했어요.\n" .. tostring(rows), T, 0); return end
  if not rows then r.MB(err, T, 0); return end
  if not V.on then V.tab(true) end
  local add = false
  if #L > 0 and (path or "") ~= V.src or #L > 0 and not path then
    local k = r.MB("지금 목록에 대사 " .. #L .. "줄이 있어요.\n\n예: 같은 대본을 고친 것. 지금 목록과 맞춰서 바꾸기\n아니요: 다른 대본. 지금 목록 뒤에 더하기", T, 3)
    if k == 2 then return end
    add = k == 7
  end
  for _, o in ipairs(rows) do
    local x = V.fix[C.script.norm(o.raw)]
    if x then C.script.fix(o, x) end
  end
  V.review = { rows = rows, raw = s, path = path or "", name = name, scroll = 0, sel = {}, add = add }
  V.rebuild()
  if #V.review.list == 0 then say("대사를 못 찾았어요. 대사인 줄을 골라 오른쪽 클릭으로 알려 주세요.") end
end
function V.clip()                              -- 복사해 둔 글
  local s
  if r.APIExists("CF_GetClipboard") then s = r.CF_GetClipboard("")
  else
    local X = C.X
    local o = X.tmp("HJ_clip.tmp")
    os.remove(o)
    X.powershell("[IO.File]::WriteAllText(" .. X.quote(o) .. ",(Get-Clipboard -Raw))")
    s = X.slurp(o); os.remove(o)
  end
  if not s or s:gsub("%s", "") == "" then r.MB("복사한 글이 없어요.\n" .. (V.on and "대본을 전체 선택(Ctrl+A)하고" or "시트에서 넣을 줄이나 이름 칸을 고르고") .. " 복사(Ctrl+C)한 뒤 다시 눌러 주세요.", T, 0); return end
  return s
end
-- 엑셀이나 구글 시트에서 복사한 줄을 목록에 더함. 제목 줄이 없어도, 이름 칸만 복사해도 됨
function V.paste_sheet(s)
  local sh, err = C.parse("", s)
  if not sh or #sh.all == 0 then r.MB((err or "넣을 이름이 없어요.") .. "\n\n대사 대본이면 위의 '대사 대본'을 눌러 주세요.", T, 0); return end
  local by, at, new, same = {}, #L, 0, 0
  for i, b in ipairs(L) do by[b.name] = b; if sel[b.name] then at = i end end
  r.Undo_BeginBlock()
  for _, a in ipairs(sh.all) do
    local b = by[a.name]
    if b then
      same = same + 1; b.hide = nil
      if b.manual then for k, v in pairs(a) do if k ~= "no" and v ~= "" then b[k] = v end end; b.auto = nil end
    else
      a.no, a.manual = nil, true
      at = at + 1; table.insert(L, at, a); by[a.name] = a; new = new + 1
    end
  end
  save(); r.Undo_EndBlock("시트 붙여넣기", -1)
  sel, change = {}, -1
  say("붙여넣기: 새 이름 " .. new .. "개" .. (same > 0 and ", 이미 있던 이름 " .. same .. "개" or "") .. ". 타임라인으로 끌어다 쓰세요.")
  if #sh.skip > 0 then
    r.MB("이름에 문제가 있어서 빠진 줄 " .. #sh.skip .. "개:\n- " .. table.concat(sh.skip, "\n- ", 1, math.min(10, #sh.skip)), T, 0)
  end
end
function V.paste()
  local s = V.clip()
  if not s then return end
  if C.script.is_script(s) then return V.start(s, nil, "붙여넣은 대본") end
  if not V.on then return V.paste_sheet(s) end
  V.set(false)                                 -- 대사 쪽에 효과음 시트를 붙여넣었으면 효과음 쪽으로
  local sfx = C.parse("", s)
  V.set(true)
  if sfx and #sfx.all > 0 then V.tab(false); return V.paste_sheet(s) end
  V.start(s, nil, "붙여넣은 대본")
end
function V.pick()
  local ok, p = r.GetUserFileNameForRead(C.home() or "", "대본 고르기 (.docx .hwpx .txt .xlsx .csv)", "")
  if ok then V.file(p) end
end
-- 정리한 대본 파일 쓰기
function V.write()
  local out = {}
  for i, a in ipairs(L) do
    a.no = string.format("%03d", i)
    out[i] = { name = a.name, who = a.who, ctx = a.ctx, text = a.text, dir = a.dir, scene = a.scene, code = a.code, type = a.type, power = a.power, takes = a.takes, snd = a.snd }
  end
  local s = C.script.csv(out)
  if not C.X.write(sheet, s) then r.MB("script.csv를 쓰지 못했어요.\n엑셀에서 열려 있으면 닫고 다시 해 주세요.", T, 0); return false end
  raw = s; V.keep_no(); save(); change = -1
  return true
end
function V.accept()
  local R = V.review
  if #R.list == 0 then say("넣을 대사가 없어요."); return end
  if not C.home() then
    r.MB("정리한 대본과 녹음을 둘 폴더가 필요해요.\n이어서 뜨는 창에서 프로젝트를 저장해 주세요.", T, 0)
    r.Main_OnCommand(40026, 0)
    if not C.home() then return end
  end
  local home = C.home()
  local path = sheet
  if path == "" or not r.file_exists(path) then    -- 다른 도구의 script.csv는 덮어쓰지 않음
    path = home .. "script.csv"
    local n = 1
    while r.file_exists(path) do n = n + 1; path = home .. "script_" .. n .. ".csv" end
  end
  local keep = {}                              -- 엑셀에서 적어 둔 소리세기, 메모는 그대로
  for _, a in ipairs(L) do keep[a.name] = a end
  local back = {}
  for o, n in pairs(R.info.map) do back[n] = o end
  for _, a in ipairs(R.list) do
    local k = keep[back[a.name] or a.name]
    if k then a.type, a.power, a.takes, a.snd = k.type, k.power, k.takes, k.snd end
  end
  if R.add then                                -- 지금 목록 뒤에 더함
    local all = {}
    for i, a in ipairs(L) do all[i] = a end
    for _, a in ipairs(R.list) do all[#all + 1] = a end
    R.list = all
  end
  local s = C.script.csv(R.list)
  if not C.X.write(path, s) then r.MB("script.csv를 쓰지 못했어요.\n엑셀에서 열려 있으면 닫고 다시 눌러 주세요.", T, 0); return end
  r.Undo_BeginBlock()
  C.rename_map(R.info.map); V.remark(R.info.map)
  sheet, raw, news = path, s, nil
  local sh = C.parse(path, s)
  L = sh.all
  for i, a in ipairs(L) do
    a.hide = R.list[i] and R.list[i].name == a.name and R.list[i].hide or nil
    local g = reg[back[a.name] or a.name]
    if R.list[i] and R.list[i].mark == "changed" and g and g.has then V.mark[a.name] = "redo" end
  end
  V.keep_no()
  if R.add then R.path = "" end                -- 대본이 여럿이면 원본이 바뀌는지는 지켜보지 않음
  V.src, V.src_raw, V.srcnews = R.path, R.path ~= "" and R.raw or nil, nil
  V.sig = V.src_raw and V.sign(V.src_raw) or ""
  V.review = nil
  save()
  r.Undo_EndBlock("대본 반영", -1)
  V.p, V.path = nil, nil                       -- 처음 저장하면서 바뀐 경로는 다른 프로젝트로 보지 않음
  sel, scroll, change = {}, 0, -1
  if R.add then say("목록 뒤에 더했어요. 모두 " .. #L .. "줄이에요.")
  elseif R.again then say("대본 반영: 새 대사 " .. R.info.new .. "줄, 바뀐 대사 " .. R.info.changed .. "줄, 빠진 대사 " .. R.info.gone .. "줄")
  else say("대사 " .. #L .. "줄을 넣었어요. '모두 넣기'는 녹음 전 자리 만들기, '녹음 자르기'는 이미 녹음한 소리에 이름 붙이기예요.") end
end
function V.refix(f)                            -- 확인 화면에서 고른 줄들을 고침
  local R = V.review
  for i, o in ipairs(R.rows) do
    if R.sel[i] then C.script.fix(o, f); V.fix[C.script.norm(o.raw)] = f end
  end
  V.rebuild()
end
function V.new_who()
  local ok, v = r.GetUserInputs("새 캐릭터", 1, "캐릭터 이름,extrawidth=200", "")
  v = ok and C.trim(v):gsub("[|\t]", "") or ""
  if v ~= "" then V.alias[v] = nil; V.refix("line|" .. v) end
end
function V.line_menu()
  local R, t = V.review, {}
  local n = 0
  for _ in pairs(R.sel) do n = n + 1 end
  local many = n > 1 and n .. "줄 " or ""
  if #R.who > 0 then
    t[1] = { many .. "대사로", sub = ">" }
    for i = 1, math.min(#R.who, 40) do local w = R.who[i]; t[#t + 1] = { w, function() V.refix("line|" .. w) end } end
    t[#t + 1] = { "새 캐릭터…", V.new_who, sub = "<" }
  else t[1] = { many .. "대사로 (캐릭터 이름 쓰기)…", V.new_who } end
  t[#t + 1] = { many .. "앞 대사에 이어 붙이기", function() V.refix("join") end }
  t[#t + 1] = { many .. "지문으로 (녹음 안 함)", function() V.refix("note") end }
  t[#t + 1] = { many .. "장면 제목으로", function() V.refix("scene") end }
  menu_do(t)
end
function V.code_of(w) return V.codes[w] or C.script.code(w) end
function V.who_menu(w)
  local R, t = V.review, {}
  t[1] = { "영문 이름 바꾸기 (" .. V.code_of(w) .. ")", function()
    local ok, v = r.GetUserInputs("파일 이름에 쓸 영문", 1, clean(w):gsub(",", " ") .. ",extrawidth=160", V.code_of(w))
    if not ok then return end
    v = C.trim(v)
    if not v:match("^%w+$") then r.MB("영문과 숫자만, 띄어쓰기 없이 써 주세요.", T, 0); return end
    V.codes[w] = v; V.rebuild()
  end, off = R.fixed[w] }
  if #R.who > 1 then
    t[2] = { "다른 캐릭터와 같은 사람", sub = ">" }
    local list = {}
    for _, x in ipairs(R.who) do if x ~= w and #list < 40 then list[#list + 1] = x end end
    for i, x in ipairs(list) do t[#t + 1] = { x, function() V.alias[w] = x; if V.alias[x] == w then V.alias[x] = nil end; V.rebuild() end, sub = i == #list and "<" or nil } end
  end
  t[#t + 1] = { "캐릭터가 아니에요 (지문으로)", function() V.alias[w] = "-"; V.rebuild() end }
  menu_do(t)
end
-- 끌어다 놓거나 고른 파일. 대본이면 true
function V.file(p)
  local e = p:lower():match("%.(%w+)$") or ""
  local s = C.slurp(p, true)
  if not s then r.MB("파일을 열 수 없어요.\n워드나 엑셀에서 열려 있으면 닫고 다시 해 주세요.", T, 0); return true end
  if e == "csv" then                           -- 이미 정리된 script.csv
    local head = s:sub(1, 600)
    if head:find("파일이름", 1, true) and head:find("캐릭터", 1, true) and head:find("대사", 1, true) then
      if not V.on then V.tab(true) end
      V.review = nil
      if open_sheet(p) then V.keep_no() end
      return true
    end
  end
  if e == "xlsx" or e == "csv" then
    if not V.on and not C.script.is_script(s) then return false end
    if V.on and not C.script.is_script(s) then
      V.set(false)
      local sfx = C.parse(p, s)
      V.set(true)
      if sfx then V.tab(false); return false end
    end
  end
  V.start(s, p, p:match("([^/\\]+)$"))
  return true
end

------------------------------------------------------------------ 대사 대본: 녹음 자르기
V.gap = tonumber(r.GetExtState(PREF, "gap")) or 0.7   -- 이보다 오래 쉬면 다른 대사로 봄(초)
-- 10ms마다 소리 크기(dB)를 잼. 긴 녹음이라 조금씩 나눠서 함
function V.levels(it)
  local take = r.GetActiveTake(it)
  local len = r.GetMediaItemInfo_Value(it, "D_LENGTH")
  local acc = r.CreateTakeAudioAccessor(take)
  local t0, t1 = r.GetAudioAccessorStartTime(acc), r.GetAudioAccessorEndTime(acc)
  if t1 - t0 > len + 0.5 then t0 = t0 + r.GetMediaItemTakeInfo_Value(take, "D_STARTOFFS") end
  local nch = math.max(1, math.min(2, r.GetMediaSourceNumChannels(r.GetMediaItemTake_Source(take))))
  local SR, HOP = 16000, 160
  local buf, lev = r.new_array(SR * nch), {}
  local sec = 0
  while sec < len do
    local n = math.min(SR, math.floor((len - sec) * SR))
    if n < HOP then break end
    buf.clear()
    r.GetAudioAccessorSamples(acc, SR, nch, t0 + sec, n, buf)
    for f = 0, n // HOP - 1 do
      local e = 0
      for i = f * HOP * nch + 1, (f + 1) * HOP * nch, 4 * nch do
        local x = buf[i]; e = e + x * x
        if nch == 2 then x = buf[i + 1]; e = e + x * x end
      end
      lev[#lev + 1] = 10 * math.log(e / (HOP / 4) + 1e-10, 10)
    end
    sec = sec + 1
    coroutine.yield(math.min(1, sec / len))
  end
  r.DestroyAudioAccessor(acc)
  return lev
end
-- 소리 크기 목록에서 말한 구간들. cut(쉼) 를 돌려주고, 소음이 너무 크면 nil
function V.phrases(lev)
  local s = {}
  for i, v in ipairs(lev) do s[i] = v end
  table.sort(s)
  if #s < 10 then return nil end
  local noise, loud = s[math.max(1, #s * 5 // 100)], s[math.max(1, #s * 95 // 100)]
  if loud - noise < 10 or loud < -70 then return nil end
  local hi = math.max(noise + (loud - noise) * 0.4, loud - 38)
  local lo = math.max(noise + (loud - noise) * 0.2, loud - 50)
  local runs, from = {}, nil
  for i = 1, #lev + 1 do
    local on = lev[i] and lev[i] > hi
    if on and not from then from = i elseif not on and from then
      runs[#runs + 1] = { from, i - 1 }; from = nil
    end
  end
  return function(gap)
    local out = {}
    for _, x in ipairs(runs) do
      local p = out[#out]
      if p and (x[1] - p[2]) / 100 < gap then p[2] = x[2]; p[3] = p[3] + x[2] - x[1] + 1
      else out[#out + 1] = { x[1], x[2], x[2] - x[1] + 1 } end
    end
    for i = #out, 1, -1 do if out[i][3] < 10 then table.remove(out, i) end end   -- 딸깍 소리
    for i, p in ipairs(out) do                 -- 작은 첫소리와 말끝까지 넓힘
      local a, b = p[1], p[2]
      local amin, bmax = i > 1 and out[i - 1][5] or 1, out[i + 1] and out[i + 1][1] - 6 or #lev
      while a > math.max(amin, p[1] - 30) and lev[a - 1] and lev[a - 1] > lo do a = a - 1 end
      while b < math.min(bmax, p[2] + 40) and lev[b + 1] and lev[b + 1] > lo do b = b + 1 end
      p[4], p[5] = math.max(amin, a - 5), math.min(bmax, b + 10)
    end
    for i, p in ipairs(out) do out[i] = { a = (p[4] - 1) / 100, b = p[5] / 100 } end
    return out
  end
end
-- 줄 수와 딱 맞는 쉼 길이 찾기
function V.fit(cut, want)
  local best, run = nil, nil
  for k = 4, 60 do                             -- 0.2초부터 3초까지
    local g = k * 0.05
    if #cut(g) == want then
      if run then run.b = g else run = { a = g, b = g } end
      if not best or run.b - run.a > best.b - best.a then best = { a = run.a, b = run.b } end
    else run = nil end
  end
  return best and (best.a + best.b) / 2
end
function V.split(it, list)                     -- 말한 구간만 남기고 자름
  local p, out, cur = r.GetMediaItemInfo_Value(it, "D_POSITION"), {}, it
  local stop = p + r.GetMediaItemInfo_Value(it, "D_LENGTH")
  local tr = r.GetMediaItemTrack(it)
  for _, x in ipairs(list) do
    if not cur then break end
    if x.a > 0.005 then
      local right = r.SplitMediaItem(cur, p + x.a)
      if right then r.DeleteTrackMediaItem(tr, cur); cur = right end
    end
    local b = math.min(stop, p + x.b)
    local right = b < stop - 0.005 and r.SplitMediaItem(cur, b) or nil
    r.SetMediaItemInfo_Value(cur, "D_FADEINLEN", 0.005); r.SetMediaItemInfo_Value(cur, "D_FADEOUTLEN", 0.02)
    out[#out + 1] = { a = r.GetMediaItemInfo_Value(cur, "D_POSITION"), it = cur }
    out[#out].b = out[#out].a + r.GetMediaItemInfo_Value(cur, "D_LENGTH")
    cur = right
  end
  if cur and #out > 0 then r.DeleteTrackMediaItem(tr, cur) end
  return out
end
function V.waiting(items)                      -- 이름을 붙일 차례인 대사들
  local p = picked()
  if #p > 1 then return p end
  local t, now = {}, {}
  for _, it in ipairs(items) do now[it] = true end
  for _, a in ipairs(view) do
    local open = a.st == "none" or a.st == "empty" or a.flag == "redo"
    if not open and reg[a.name] then   -- 지금 자를 녹음이 걸쳐 있을 뿐인 빈 리전
      open = true
      for _, k in ipairs(M.items_in(reg[a.name].a, reg[a.name].b)) do if not now[k.it] then open = false end end
    end
    if open then t[#t + 1] = a end
  end
  return t
end
-- 조각과 대사의 수가 다르면 길이를 견줘 짝지음. 짝지은 { 대사들, 조각들 }, 건너뛴 조각들, 어긋난 정도
function V.pair(cl, lines, lock)
  local dur, est = {}, {}
  for i, c in ipairs(cl) do dur[i] = math.max(0.05, c.b - c.a) end
  for i, a in ipairs(lines) do est[i] = a.sec or 1 end
  if lock and #cl < #lines then est = {}; for i = 1, #cl do est[i] = lines[i].sec or 1 end end   -- 남은 대사는 나중에 녹음할 것
  local to = C.script.match(dur, est, lock)
  local A, B, skip = {}, {}, {}
  for i, c in ipairs(cl) do
    if to[i] then A[#A + 1] = lines[to[i]]; B[#B + 1] = c else skip[#skip + 1] = c end
  end
  return A, B, skip, C.script.gap_score(dur, est, to)
end
function V.report(made, left, skip)
  refresh()
  local n, first = 0, nil
  local now = {}
  for _, x in ipairs(made) do now[x] = true end
  filter()
  for i, a in ipairs(view) do if now[a.name] and a.flag == "odd" then n = n + 1; first = first or i end end
  local t = "대사 " .. #made .. "줄에 이름을 붙였어요."
  if left > 0 then t = t .. " 겹쳐서 못 붙인 소리 " .. left .. "개." end
  if skip and #skip > 0 then                   -- 다시 읽은 것 같은 자리의 바로 다음 대사를 보여 줌
    t = t .. " 이름 없이 남긴 소리 " .. #skip .. "개. 이 근처를 들어 보세요."
    first = nil
    for i, a in ipairs(view) do
      local g = reg[a.name]
      if g and g.a >= skip[1].b - 0.001 and (not first or g.a < reg[view[first].name].a) then first = i end
    end
  elseif first then t = t .. " 길이가 이상한 " .. n .. "줄부터 들어 보세요." end
  if first then sel = { [view[first].name] = true }; go(view[first]); show_row(first) end
  say(t)
end
function V.cut(items, lines)                   -- lines가 있으면 자른 뒤 차례로 이름을 붙임
  V.job = { text = "소리 살피는 중", co = coroutine.create(function()
    local found, total = {}, 0
    for i, it in ipairs(items) do
      V.job.text = "소리 살피는 중" .. (#items > 1 and " (" .. i .. "/" .. #items .. ")" or "")
      local f = V.phrases(V.levels(it))
      if f then found[#found + 1] = { it = it, cut = f } end
    end
    if #found == 0 then r.MB("말소리와 조용한 부분을 가르지 못했어요.\n배경 소음이 크거나 음악이 섞인 소리일 수 있어요.", T, 0); return end
    local gap, fit = V.gap, false
    if lines then
      local all = function(g) local t = {}; for _, x in ipairs(found) do for _, p in ipairs(x.cut(g)) do t[#t + 1] = p end end; return t end
      local g = V.fit(all, #lines)
      if g then                                -- 줄 수는 맞아도 길이가 엉뚱하면 믿지 않음
        local _, _, _, s1 = V.pair(all(g), lines)
        local _, _, _, s2 = V.pair(all(V.gap), lines)
        if s1 <= s2 + 0.1 then gap, fit = g, true end
      end
    end
    for _, x in ipairs(found) do x.list = x.cut(gap); total = total + #x.list end
    if lines and not fit then
      local q = r.MB("소리는 " .. total .. "조각, 대사는 " .. #lines .. "줄이에요.\n" .. (total > #lines and "다시 읽은 곳이 있는 것 같아요. 말 길이를 견줘서 붙이고 " .. (total - #lines) .. "조각은 이름 없이 둘게요." or "두 줄을 이어 읽었거나 빠뜨린 것 같아요. 말 길이를 견줘서 붙여 볼게요.") .. "\n틀릴 수 있으니 꼭 들어 보세요.\n\n이렇게 붙일까요? (아니요: 자르기만 함)", T, 3)
      if q == 2 then say("그만뒀어요."); return end
      if q ~= 6 then lines = nil end
    end
    r.Undo_BeginBlock(); r.PreventUIRefresh(1)
    local cl = {}
    for _, x in ipairs(found) do for _, c in ipairs(V.split(x.it, x.list)) do cl[#cl + 1] = c end end
    table.sort(cl, function(p, q) return p.a < q.a end)
    r.SelectAllMediaItems(0, false)
    for _, c in ipairs(cl) do r.SetMediaItemSelected(c.it, true) end
    local made, left = nil, 0
    local skip
    if lines then
      refresh()
      local A, B
      A, B, skip = V.pair(cl, lines)
      made, left = V.names(A, B); save()
    end
    r.PreventUIRefresh(-1); r.Undo_EndBlock("녹음 자르기", -1)
    r.UpdateArrange(); change = -1
    if made then V.report(made, left, skip)
    else say("소리를 " .. #cl .. "조각으로 잘랐어요. 이름을 끌어다 놓으세요.") end
  end) }
end
function V.cut_menu()
  local items = {}
  for i = 0, r.CountSelectedMediaItems(0) - 1 do
    local it = r.GetSelectedMediaItem(0, i)
    local tk = r.GetActiveTake(it)
    if tk and not r.TakeIsMIDI(tk) and M.is_audio(it) then items[#items + 1] = it end
  end
  if #items == 0 and r.CountSelectedMediaItems(0) > 0 then r.MB("고른 것이 영상이거나 소리가 아니에요.\n녹음한 소리 파일을 골라 주세요.", T, 0); return end
  if #items == 0 then r.MB("먼저 타임라인에서 녹음한 소리를 골라 주세요.\n여러 대사가 이어진 긴 녹음 하나여도 돼요.", T, 0); return end
  local lines = V.waiting(items)
  local who = owner_f ~= "" and owner_f .. " " or ""
  local function gap(v) return { string.format("%.1f초", v), function() V.gap = v; r.SetExtState(PREF, "gap", tostring(v), true) end, on = V.gap == v } end
  local last = gap(1.5); last.sub = "<"
  menu_do {
    { "쉬는 곳에서 자르고 " .. who .. "대사 " .. #lines .. "줄에 차례로 붙이기", function() V.cut(items, lines) end, off = #lines == 0 },
    { "이미 자른 소리 " .. #items .. "개를 대사에 차례로 붙이기", function()
      local A, B, skip = V.pair(clusters(items[1]), lines, #items < #lines)
      r.Undo_BeginBlock()
      local made, left = V.names(A, B)
      save(); r.Undo_EndBlock("대사 이름 붙이기", -1); r.UpdateArrange()
      V.report(made, left, skip)
    end, off = #lines == 0 }, "",
    { "쉬는 곳에서 자르기만", function() V.cut(items) end },
    { "자르기만 할 때 쉼 길이", sub = ">" }, gap(0.4), gap(0.7), gap(1.0), last,
  }
end
-- 커서가 있는 소리부터 끝까지, 이 대사부터 차례로 다시 붙임 (다시 읽은 곳에서 밀렸을 때)
function V.shift(a)
  refresh()
  local t, first = r.GetCursorPosition(), nil
  local list = {}
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    if M.is_audio(it) and r.GetMediaItemInfo_Value(it, "B_MUTE") == 0 then
      local p = r.GetMediaItemInfo_Value(it, "D_POSITION")
      local e = p + r.GetMediaItemInfo_Value(it, "D_LENGTH")
      local tr = r.GetMediaItemTrack(it)
      if e > t + 0.001 then
        list[#list + 1] = { a = p, b = e, tr = tr }
        if C.track_ok(tr) and (not first or p < first.a) then first = list[#list] end
      end
    end
  end
  if not first then say("커서 뒤에 소리가 없어요. 맞는 소리를 먼저 누르세요."); return end
  local cl = {}
  table.sort(list, function(p, q) return p.a < q.a end)
  for _, x in ipairs(list) do
    if x.tr == first.tr or C.is_voice(x.tr) or V.rec[r.GetTrackGUID(x.tr)] then
      local g = cl[#cl]
      if g and x.a < g.b - 0.0005 then g.b = math.max(g.b, x.b) else cl[#cl + 1] = { a = x.a, b = x.b } end
    end
  end
  local lines, on = {}, false
  for _, b in ipairs(view) do if b == a then on = true end; if on then lines[#lines + 1] = b end end
  local A, B, skip = V.pair(cl, lines, true)
  r.Undo_BeginBlock()
  local made, left = V.names(A, B)
  save(); r.Undo_EndBlock("대사 이름 다시 붙이기", -1); r.UpdateArrange()
  V.report(made, left, skip)
end

------------------------------------------------------------------ 대사 대본: 고치기와 저장
function V.edit(a)
  local ok, v = r.GetUserInputs("대사 고치기", 2, "대사,연기 메모,separator=|,extrawidth=420", clean(a.text) .. "|" .. clean(a.dir))
  if not ok then return end
  local t, d = v:match("^(.-)|(.*)$")
  if C.trim(t) == "" then return end
  local was = a.text
  a.desc, a.dir = C.trim(t), C.trim(d)
  C.voice(a)
  if a.text ~= was and reg[a.name] and reg[a.name].has then V.mark[a.name] = "redo" end
  if V.write() then say("고친 대사를 script.csv에도 적었어요.") end
end
function V.add()
  if sheet == "" then r.MB("대본을 먼저 넣어 주세요.\n파일을 끌어다 놓거나 '붙여넣기'를 누르면 돼요.", T, 0); return end
  local at, near = #L, L[#L]
  for i, b in ipairs(L) do if sel[b.name] then at = i; near = b end end
  local ok, v = r.GetUserInputs("대사 추가 (고른 줄 아래에)", 3, "캐릭터,대사,연기 메모,separator=|,extrawidth=420", (near and near.who or "") .. "||")
  if not ok then return end
  local p = split(v)
  local w, t = C.trim(p[1]), C.trim(p[2])
  if w == "" or t == "" then say("캐릭터와 대사를 모두 써 주세요."); return end
  local code = V.code_of(w)
  for _, b in ipairs(L) do if b.who == w then code = b.code end end
  local base = "VO_" .. code .. (near and near.name:match("_S%d+%u?_%d+$") and near.name:match("(_S%d+%u?)_%d+$") or "")
  local n, wide = 0, near and #(near.name:match("_(%d+)$") or "01") or 2
  local function count(x) local b, k = x:match("^(.-)_(%d+)$"); if b and b:lower() == base:lower() then n = math.max(n, tonumber(k)) end end
  for _, b in ipairs(L) do count(b.name) end
  for k in pairs(reg) do count(k) end
  local a = C.voice { name = string.format("%s_%0" .. wide .. "d", base, n + 1), who = w, code = code, desc = t, dir = C.trim(p[3]), ctx = "", scene = near and near.scene or "" }
  table.insert(L, at + 1, a)
  if V.write() then sel = { [a.name] = true }; say(a.name .. " 추가함") end
end
function V.print()
  local home = C.home()
  if not home then say("먼저 프로젝트를 저장해 주세요 (Ctrl+S)."); return end
  local t = {}
  for _, a in ipairs(L) do if not a.hide and (owner_f == "" or own(a) == owner_f) then t[#t + 1] = a end end
  if #t == 0 then say("대사가 없어요."); return end
  local name = V.src:match("([^/\\]+)%.%w+$") or "대본"
  if C.X.write(home .. "Script_Print.html", C.script.html(t, name)) then
    r.MB("프로젝트 폴더에 Script_Print.html로 저장했어요.\n두 번 눌러 열고 Ctrl+P를 누르면 인쇄하거나 PDF로 만들 수 있어요.", T, 0)
  else r.MB("파일을 쓰지 못했어요.", T, 0) end
end
function V.row_menu(a)
  local n, g = #picked(), reg[a.name]
  menu_do {
    { "이 대사로 가기", function() if not go(a) then say("아직 리전이 없어요.") end end },
    { "커서가 있는 소리에 이 대사부터 차례로 다시 붙이기", function() V.shift(a) end },
    { "리전과 소리를 커서로 옮기기 (영상은 그대로)", function() V.move_here(a) end, off = not g }, "",
    { "대사 고치기", function() V.edit(a) end, off = sheet == "" },
    { a.flag == "redo" and "'다시 녹음' 표시 지우기" or "'다시 녹음'으로 표시", function()
      V.mark[a.name] = a.flag ~= "redo" and "redo" or nil; save(); change = -1
    end, off = not (g and g.has) },
    { "길이는 괜찮음", function() V.mark[a.name] = "fine"; save(); change = -1 end, off = a.flag ~= "odd" }, "",
    { "파일 이름 복사 (열리는 창에서 Ctrl+C)", function() r.GetUserInputs("이름 복사", 1, "이름,extrawidth=300", a.name) end },
    { "목록에서 빼기" .. (n > 1 and " (" .. n .. "줄)" or ""), function()
      for _, b in ipairs(L) do if sel[b.name] then b.hide = true end end
      sel = {}; save(); change = -1; say("목록에서 뺌. 리전과 대본 파일은 그대로예요.")
    end },
  }
end

-- 리전과 그 안의 소리를 커서 자리로. 리퍼에서 리전을 끌 때와 달리 영상은 자르거나 옮기지 않음
local function move_here(a)
  refresh()
  local g, t = reg[a.name], r.GetCursorPosition()
  if not g then say("아직 리전이 없어요."); return end
  local list = M.items_in(g.a, g.b)
  local stop = g.b
  local c = crosses(t, t + stop - g.a, g.id)
  if c then r.MB("그 자리에 " .. (c.name ~= "" and c.name or "이름 없는") .. " 리전이 있어요.\n비어 있는 곳으로 커서를 옮겨 주세요.", T, 0); return end
  r.Undo_BeginBlock()
  for _, k in ipairs(list) do r.SetMediaItemInfo_Value(k.it, "D_POSITION", k.a + t - g.a) end
  r.SetProjectMarker3(0, g.id, true, t, t + stop - g.a, g.name, g.color or 0)
  C.move_note(g.a, t, stop - g.a)
  r.Undo_EndBlock("리전과 소리 옮기기", -1)
  r.UpdateArrange(); change = -1
  say(#list > 0 and "리전과 소리 " .. #list .. "개를 옮겼어요. 영상은 그대로예요." or "빈 리전을 옮겼어요.")
end
V.move_here = move_here

local function row_menu(a)
  if V.on then return V.row_menu(a) end
  local n = #picked()
  menu_do {
    { "이 리전으로 가기", function() if not go(a) then say("아직 리전이 없어요.") end end },
    { "리전과 소리를 커서로 옮기기 (영상은 그대로)", function() move_here(a) end, off = not reg[a.name] },
    { "이름과 설명 바꾸기" .. (a.manual and "" or " (시트에서 고치세요)"), function() rename_own(a) end, off = not a.manual },
    { "이름 복사 (열리는 창에서 Ctrl+C)", function() r.GetUserInputs("이름 복사", 1, "이름,extrawidth=300", a.name) end },
    { "맨 위로 옮기기", function() reorder(1) end },
    { "맨 아래로 옮기기", function() reorder(#view + 1) end },
    { "목록에서 빼기" .. (n > 1 and " (" .. n .. "개)" or ""), function()
      for i = #L, 1, -1 do
        if sel[L[i].name] then if L[i].manual then table.remove(L, i) else L[i].hide = true end end
      end
      sel = {}; save(); change = -1; say("목록에서 뺌. 리전은 그대로예요.")
    end },
  }
end
local function more_menu()
  local hid, d = 0, gfx.dock(-1)
  for _, a in ipairs(L) do if a.hide then hid = hid + 1 end end
  local function size(v) return function() S = v; r.SetExtState(PREF, "scale", tostring(S), true) end end
  local common = {
    { "리퍼 화면에 붙이기", function() gfx.dock(d % 2 == 1 and 0 or 1) end, on = d % 2 == 1 },
    { "글자 크기", sub = ">" },
    { "보통", size(1), on = S == 1 }, { "크게", size(1.25), on = S == 1.25 }, { "더 크게", size(1.5), on = S == 1.5, sub = "<" },
  }
  local function show(t) for _, m in ipairs(common) do t[#t + 1] = m end; menu_do(t) end
  if V.on then
    return show {
      { "원래 대본 다시 읽기", function() V.file(V.src) end, off = V.src == "" },
      { "정리한 대본(script.csv) 다시 읽기", function() open_sheet(sheet) end, off = sheet == "" },
      { "캐릭터 영문 이름 바꾸기", V.recode, off = #L == 0 or sheet == "" },
      { "뺀 대사 " .. hid .. "줄 다시 보이기", function() for _, a in ipairs(L) do a.hide = nil end; save(); change = -1 end, off = hid == 0 }, "",
      { "리전을 소리 길이에 맞추기", function() run("HJ_5_FitRegions.lua") end },
      { "타임라인을 대본 순서로 정리", arrange },
      { "검사만 하기", function() run("HJ_2_CheckRegions.lua") end }, "",
      { "성우용 대본 만들기 (인쇄용)", V.print, off = #L == 0 },
      { "진행 상황을 파일로 저장", progress, off = #L == 0 },
      { "내보낸 파일을 언리얼 폴더로 나누기", to_unreal }, "",
    }
  end
  show {
    { "시트 다시 읽기", function() open_sheet(sheet) end, off = sheet == "" },
    { "순서를 시트대로 되돌리기", function()
      local own, old = {}, L
      for _, a in ipairs(L) do if a.manual then own[#own + 1] = a end end
      local sh = C.parse(sheet)
      if sh then L = own; merge(sh, {}); save(); change = -1 else L = old; say("시트 파일을 못 찾았어요.") end
    end, off = sheet == "" },
    { "프로젝트의 리전을 목록에 넣기", from_regions },
    { "뺀 이름 " .. hid .. "개 다시 보이기", function() for _, a in ipairs(L) do a.hide = nil end; save(); change = -1 end, off = hid == 0 }, "",
    { "타임라인을 목록 순서로 정리", arrange },
    { "검사만 하기", function() run("HJ_2_CheckRegions.lua") end }, "",
    { "진행 상황을 파일로 저장", progress },
    { "내보낸 파일을 언리얼 폴더로 나누기", to_unreal }, "",
  }
end
-- 지금 목록으로 확인 화면을 열어 캐릭터 이름을 고침
function V.recode()
  local rows = {}
  local sc
  for _, a in ipairs(L) do
    if a.scene ~= sc and a.scene ~= "" then rows[#rows + 1] = { kind = "scene", raw = a.scene, text = a.scene, num = tonumber(a.name:match("_S(%d+)%u?_%d+$")) } end
    sc = a.scene
    rows[#rows + 1] = { kind = "line", who = a.who, raw = a.who .. ": " .. a.text, text = a.text, dir = a.dir, ctx = a.ctx }
  end
  V.review = { rows = rows, raw = V.src_raw, path = V.src, name = "캐릭터를 눌러 고치세요", scroll = 0, sel = {} }
  V.rebuild()
end

------------------------------------------------------------------ 그리기
local function set(c) gfx.set(c[1] / 255, c[2] / 255, c[3] / 255, 1) end
local function font(n, bold) gfx.setfont(n + (bold and 4 or 0), "Malgun Gothic", px(({ 15, 13, 19 })[n]), bold and 98 or 0) end
local function box(x, y, w, h, c) set(c); gfx.rect(x, y, w, h, 1) end
local function fit(t, w)
  if gfx.measurestr(t) <= w then return t end
  local n = utf8.len(t) or #t
  while n > 1 do
    n = n - 1
    local s = t:sub(1, (utf8.offset(t, n + 1) or #t + 1) - 1) .. "…"
    if gfx.measurestr(s) <= w then return s end
  end
  return ""
end
local function put(t, x, y, w, h, c, right)
  t = fit(t, w); set(c)
  local tw, th = gfx.measurestr(t)
  gfx.x = right and x + w - tw or x; gfx.y = y + math.floor((h - th) / 2)
  gfx.drawstr(t)
end
local function over(x, y, w, h) return gfx.mouse_x >= x and gfx.mouse_x < x + w and gfx.mouse_y >= y and gfx.mouse_y < y + h end
local click, rclick = false, false
local function button(t, x, y, w, h, c)
  local hot = over(x, y, w, h) and not drag
  box(x, y, w, h, hot and C_.btn_hot or c or C_.btn)
  font(1); local tw = math.min(w - px(8), (gfx.measurestr(t)))
  put(t, x + math.floor((w - tw) / 2), y, w - px(8), h, C_.text)
  return hot and click
end
local function flow(list, y)                   -- 버튼을 폭에 맞춰 줄바꿈
  local x, h, hit = px(8), px(28), nil
  font(1)
  for _, b in ipairs(list) do
    local w = gfx.measurestr(b[1]) + px(22)
    if x > px(8) and x + w > gfx.w - px(8) then x = px(8); y = y + h + px(5) end
    if button(b[1], x, y, w, h, b[3]) then hit = b[2] end
    x = x + w + px(5); font(1)
  end
  return y + h, hit
end
local function flow_h(list)
  local x, y = px(8), px(28)
  font(1)
  for _, b in ipairs(list) do
    local w = gfx.measurestr(b[1]) + px(22)
    if x > px(8) and x + w > gfx.w - px(8) then x = px(8); y = y + px(33) end
    x = x + w + px(5)
  end
  return y
end

local ROW = 26
local function row_at(my) return math.floor((my - list_y + scroll) / px(ROW)) + 1 end

local function wrap(t, w, max)                -- 폭에 맞춰 최대 max줄로 나눔
  local out, cur = {}, ""
  for word in t:gmatch("%S+%s*") do
    if cur ~= "" and gfx.measurestr(cur .. word) > w then out[#out + 1] = cur; cur = "" end
    while gfx.measurestr(word) > w do          -- 띄어쓰기 없이 긴 말
      local n = utf8.len(word) or #word
      repeat n = n - 1 until n <= 1 or gfx.measurestr(word:sub(1, (utf8.offset(word, n + 1) or #word + 1) - 1)) <= w
      local k = (utf8.offset(word, n + 1) or #word + 1) - 1
      out[#out + 1] = word:sub(1, k); word = word:sub(k + 1)
    end
    cur = cur .. word
  end
  if cur ~= "" then out[#out + 1] = cur end
  while #out > max do table.remove(out); out[max] = out[max]:gsub("%s+$", "") .. "…" end
  return out
end
function V.tabs()                              -- 맨 위 두 갈래
  local w, act = (gfx.w - px(16)) / 2, nil
  for i, t in ipairs { "효과음 시트", "대사 대본" } do
    local on = V.on == (i == 2)
    local x = px(8) + math.floor((i - 1) * w)
    local hot = over(x, 0, w, px(32)) and not drag
    font(1, on)
    local tw = gfx.measurestr(t)
    put(t, x + math.floor((w - tw) / 2), px(2), w, px(28), on and C_.text or hot and C_.text or C_.dim)
    box(x, px(30), math.floor(w), px(2), on and C_.key or C_.row)
    if hot and click and not on then act = function() V.tab(i == 2) end end
  end
  return act
end
-- 대본 확인 화면
function V.draw()
  local R, act = V.review, nil
  box(0, 0, gfx.w, gfx.h, C_.bg)
  local y = px(8)
  font(1, true); put("대본 확인  " .. R.name, px(10), y, gfx.w - px(20), px(24), C_.text); y = y + px(26)
  font(2)
  local n = "대사 " .. #R.list .. "줄, 캐릭터 " .. #R.who .. "명" .. (R.scenes > 0 and ", 장면 " .. R.scenes .. "개" or "")
  if R.again then n = n .. "  ·  새로 " .. R.info.new .. ", 바뀜 " .. R.info.changed .. ", 빠짐 " .. R.info.gone end
  put(n, px(10), y, gfx.w - px(20), px(18), C_.dim); y = y + px(24)
  local chips = {}
  for i, w in ipairs(R.who) do
    if i > 11 and #R.who > 12 then
      chips[#chips + 1] = { "그 밖에 " .. (#R.who - 11) .. "명", function()
        local t = {}
        for k = 12, math.min(#R.who, 60) do local x = R.who[k]; t[#t + 1] = { x .. " = " .. V.code_of(x) .. "  (" .. R.count[x] .. ")", function() V.who_menu(x) end } end
        menu_do(t)
      end }
      break
    end
    local c = V.code_of(w)
    chips[i] = { w .. (w ~= c and " = " .. c or "") .. "  " .. R.count[w] .. "줄", function() V.who_menu(w) end }
  end
  if #chips > 0 then y, act = flow(chips, y); y = y + px(6) end
  local foot = { { "목록에 넣기", V.accept, C_.key }, { "취소", function() V.review = nil; V.srcnews = nil end } }
  local fy = gfx.h - flow_h(foot) - px(8)
  local top, h, RH = y, math.max(px(26), fy - px(26) - y), px(24)
  R.top, R.h, R.rh = top, h, RH
  local max = math.max(0, #R.rows * RH - h)
  if gfx.mouse_wheel ~= 0 then R.scroll = R.scroll - gfx.mouse_wheel / 120 * RH * 3; gfx.mouse_wheel = 0 end
  R.scroll = math.max(0, math.min(max, R.scroll))
  local inside = over(0, top, gfx.w, h)
  local bar = max > 0 and px(8) or 0
  local TAG = { line = "대사", note = "지문", scene = "장면", cast = "소개", join = "이어짐" }
  for i = math.floor(R.scroll / RH) + 1, math.min(#R.rows, math.floor((R.scroll + h) / RH) + 1) do
    local o, ry = R.rows[i], top + (i - 1) * RH - R.scroll
    local hot = inside and gfx.mouse_y >= ry and gfx.mouse_y < ry + RH
    box(px(8), ry, gfx.w - px(16) - bar, RH - 1, R.sel[i] and C_.sel or hot and C_.hot or o.kind == "scene" and C_.scene or o.kind == "line" and C_.row or C_.bg)
    box(px(8), ry, px(4), RH - 1, o.mark == "new" and C_.done or o.mark == "changed" and C_.flag or o.kind == "line" and C_.sound or C_.line)
    font(2); put(TAG[o.kind] or "", px(18), ry, px(42), RH, C_.dim)
    local x, w = px(62), gfx.w - px(62) - px(16) - bar
    if o.mark then local t = o.mark == "new" and "새로" or "바뀜"; put(t, x + w - px(30), ry, px(30), RH, o.mark == "new" and C_.done or C_.flag, true); w = w - px(36) end
    if o.kind == "line" then
      font(2); put(o.who, x, ry, px(72), RH, C_.dim)
      if o.dir ~= "" then
        font(1); local tw = math.min(w - px(78), (gfx.measurestr(o.text)))
        put(o.text, x + px(78), ry, w - px(78), RH, C_.text)
        if w - px(78) - tw > px(50) then font(2); put("(" .. o.dir .. ")", x + px(86) + tw, ry, w - px(86) - tw, RH, C_.empty) end
      else font(1); put(o.text, x + px(78), ry, w - px(78), RH, C_.text) end
    else font(2, o.kind == "scene"); put(o.raw, x, ry, w, RH, o.kind == "scene" and C_.text or C_.dim) end
  end
  if max > 0 then
    local k = h * h / (#R.rows * RH)
    box(gfx.w - px(11), top + (h - k) * R.scroll / max, px(5), k, C_.line)
  end
  box(0, top + h, gfx.w, gfx.h - top - h, C_.bg)
  font(2)
  put(note ~= "" and r.time_precise() - note_t < 5 and note or "잘못 읽은 줄은 오른쪽 클릭, 영문 이름은 위의 캐릭터를 눌러 고치세요.", px(10), top + h + px(3), gfx.w - px(20), px(18), C_.dim)
  local _, act2 = flow(foot, fy)
  -- 고르기
  local i = inside and gfx.mouse_y < top + h and math.floor((gfx.mouse_y - top + R.scroll) / RH) + 1 or nil
  if i and R.rows[i] and (click or rclick) then
    local cap = gfx.mouse_cap
    if rclick then if not R.sel[i] then R.sel = { [i] = true }; R.anchor = i end; act2 = V.line_menu
    elseif cap & 4 == 4 then R.sel[i] = not R.sel[i] or nil; R.anchor = i
    elseif cap & 8 == 8 and R.anchor then R.sel = {}; for k = math.min(R.anchor, i), math.max(R.anchor, i) do R.sel[k] = true end
    else R.sel = { [i] = true }; R.anchor = i end
  end
  return act or act2
end

local function draw()
  box(0, 0, gfx.w, gfx.h, C_.bg)
  local y, act, a = px(8), nil, nil
  local tab = V.tabs()
  y = px(40)
  y, act = flow(V.on and { { "대본 열기", V.pick }, { "붙여넣기", V.paste }, { "+ 대사", V.add }, { owner_f == "" and "캐릭터" or owner_f, "owner" },
    { state_f == "" and "상태" or lab(state_f), "state" }, { "···", more_menu } } or { { "시트 열기", pick_sheet }, { "붙여넣기", V.paste }, { "+ 이름", add_name }, { owner_f == "" and "대상" or owner_f, "owner" },
    { state_f == "" and "상태" or LABEL[state_f], "state" }, { "···", more_menu } }, y)
  act = tab or act
  -- 찾기
  y = y + px(6)
  local fw = gfx.w - px(16)
  box(px(8), y, fw, px(26), typing and C_.hot or C_.row)
  font(1)
  put(find == "" and not typing and (V.on and "대사, 캐릭터 찾기" or "이름 찾기") or find .. (typing and "|" or ""), px(14), y, fw - px(40), px(26), find == "" and C_.dim or C_.text)
  if click then
    if find ~= "" and over(px(8) + fw - px(28), y, px(28), px(26)) then find = ""; typing = false
    else typing = over(px(8), y, fw, px(26)) end
  end
  if find ~= "" then put("×", px(8) + fw - px(20), y, px(16), px(26), C_.dim) end
  y = y + px(32)
  -- 진행 상황
  local n, tot = { none = 0, empty = 0, sound = 0, done = 0 }, 0
  local flags = 0
  for _, b in ipairs(view) do n[b.st] = n[b.st] + 1; tot = tot + 1; if b.flag then flags = flags + 1 end end
  font(2)
  put(tot == 0 and "" or tot .. (V.on and "줄 중 녹음 " or "개 중 소리 ") .. (n.sound + n.done) .. (V.on and "줄" or "개") .. ", 내보냄 " .. n.done .. (V.on and "줄" or "개") .. (flags > 0 and ", 확인할 것 " .. flags .. "줄" or "") .. (extra > 0 and "  ·  목록에 없는 리전 " .. extra .. "개" or ""), px(8), y, gfx.w - px(16), px(16), C_.dim)
  y = y + px(18)
  if tot > 0 then
    local x, w = px(8), gfx.w - px(16)
    for _, s in ipairs { "done", "sound", "empty", "none" } do
      local k = w * n[s] / tot
      box(x, y, k, px(4), C_[s]); x = x + k
    end
  end
  y = y + px(9)
  if news then
    if button(V.on and "script.csv가 바뀌었어요. 눌러서 반영하기" or "시트가 바뀌었어요. 눌러서 반영하기", px(8), y, gfx.w - px(16), px(28), C_.warn) then act = "news" end
    y = y + px(33)
  end
  if V.on and V.srcnews then
    if button("원래 대본이 바뀌었어요. 눌러서 확인하기", px(8), y, gfx.w - px(16), px(28), C_.warn) then act = function() V.file(V.src) end end
    y = y + px(33)
  end
  -- 아래쪽
  local foot = V.on and { { "모두 넣기", "all", C_.key }, { "다음 빈 대사", "next" }, { "녹음 자르기", V.cut_menu }, { "내보내기", export } } or { { "모두 넣기", "all", C_.key }, { "다음 빈 소리", "next" }, { "길이 맞추기", "HJ_5_FitRegions.lua" }, { "내보내기", export } }
  local fy = gfx.h - flow_h(foot) - px(8)
  local dh = px(V.on and #view > 0 and 126 or 62)
  list_y, list_h = y, math.max(px(ROW), fy - dh - y)
  -- 목록
  local max = math.max(0, #view * px(ROW) - list_h)
  if gfx.mouse_wheel ~= 0 then scroll = scroll - gfx.mouse_wheel / 120 * px(ROW) * 3; gfx.mouse_wheel = 0 end
  if drag and drag.on and over(0, list_y, gfx.w, list_h) then
    if gfx.mouse_y < list_y + px(18) then scroll = scroll - px(6) elseif gfx.mouse_y > list_y + list_h - px(18) then scroll = scroll + px(6) end
  end
  scroll = math.max(0, math.min(max, scroll))
  local inside = over(0, list_y, gfx.w, list_h)
  local bar = max > 0 and px(8) or 0
  for i = math.floor(scroll / px(ROW)) + 1, math.min(#view, math.floor((scroll + list_h) / px(ROW)) + 1) do
    local b, ry = view[i], list_y + (i - 1) * px(ROW) - scroll
    local hot = inside and not drag and row_at(gfx.mouse_y) == i
    box(px(8), ry, gfx.w - px(16) - bar, px(ROW) - 1, sel[b.name] and C_.sel or hot and C_.hot or C_.row)
    local tint = C_[b.flag and "flag" or b.st]
    box(px(8), ry, px(5), px(ROW) - 1, tint)
    font(2)
    put(tostring(i), px(16), ry, px(26), px(ROW), C_.dim, true)
    local lw = px(62)
    put(lab(b.flag or b.st), gfx.w - px(14) - bar - lw, ry, lw, px(ROW), b.st == "none" and C_.dim or tint, true)
    local x0, room = px(50), gfx.w - px(50) - px(20) - bar - lw
    if V.on then put(own(b), x0, ry, px(66), px(ROW), C_.dim); x0, room = x0 + px(72), room - px(72) end
    font(1)
    if V.on then put(b.text ~= "" and b.text or b.name, x0, ry, room, px(ROW), C_.text); room = 0 end
    local nw = math.min(room, (gfx.measurestr(b.name)))
    if room > 0 then put(b.name, x0, ry, room, px(ROW), C_.text) end
    if room - nw > px(60) then font(2); put(b.desc or "", x0 + nw + px(12), ry, room - nw - px(12), px(ROW), C_.dim) end
  end
  if #view == 0 then
    font(1)
    local t = #L == 0 and (V.on and { "대본 파일을 이 창에 끌어다 놓으세요.", "워드(.docx) · 한글(.hwpx) · 메모장 · 엑셀", "그 밖의 대본은 전체를 복사한 뒤 아래 버튼을 누르세요." }
      or { "엑셀 시트를 이 창에 끌어다 놓거나,", "엑셀이나 구글 시트에서 필요한 줄을 복사해 붙여넣으세요." }) or { "조건에 맞는 이름이 없어요." }
    for i, s in ipairs(t) do put(s, px(16), list_y + px(14) + (i - 1) * px(24), gfx.w - px(32), px(24), C_.dim) end
    if #L == 0 and V.on and button("복사한 대본 붙여넣기 (Ctrl+V)", px(16), list_y + px(98), gfx.w - px(32), px(30), C_.key) then act = V.paste end
    if #L == 0 and not V.on and button("복사한 시트 붙여넣기 (Ctrl+V)", px(16), list_y + px(74), gfx.w - px(32), px(30), C_.key) then act = V.paste end
    if #L == 0 and extra > 0 and not V.on and button("이 프로젝트의 리전 " .. extra .. "개로 목록 만들기", px(16), list_y + px(110), gfx.w - px(32), px(30)) then act = from_regions end
  end
  if max > 0 then
    local k = list_h * list_h / (#view * px(ROW))
    box(gfx.w - px(11), list_y + (list_h - k) * scroll / max, px(5), k, C_.line)
  end
  -- 순서 옮기는 자리
  if drag and drag.on and inside then
    local to = math.max(1, math.min(#view + 1, math.floor((gfx.mouse_y - list_y + scroll) / px(ROW) + 0.5) + 1))
    drag.to = to
    box(px(8), math.min(list_y + list_h - 2, list_y + (to - 1) * px(ROW) - scroll - 1), gfx.w - px(16), 2, C_.text)
  elseif drag then drag.to = nil end
  -- 설명 칸 (목록이 넘친 부분도 덮음)
  box(0, list_y + list_h, gfx.w, gfx.h - list_y - list_h, C_.bg)
  local one = picked()
  local dy = list_y + list_h + px(4)
  font(2)
  if V.on then
    local msg = V.job and V.job.text .. (V.job.pct and string.format(" %d%%", V.job.pct * 100) or "") or note ~= "" and r.time_precise() - note_t < 8 and note or nil
    if #one == 1 then                          -- 고른 대사를 크게: 녹음할 때 보고 읽기
      local b = one[1]
      if not msg then put(b.name .. (b.scene ~= "" and "  ·  " .. b.scene or ""), px(10), dy, gfx.w - px(20), px(18), C_.dim) end
      local yy = dy + px(20)
      local d = b.dir ~= "" and "(" .. b.dir .. ")" or b.ctx ~= "" and b.ctx or ""
      if d ~= "" then put(d, px(10), yy, gfx.w - px(20), px(18), C_.empty); yy = yy + px(20) end
      font(3)
      for _, l in ipairs(wrap(b.text, gfx.w - px(20), d ~= "" and 3 or 4)) do put(l, px(10), yy, gfx.w - px(10), px(25), C_.text); yy = yy + px(26) end
    elseif #view > 0 and not msg then
      put(#one > 1 and #one .. "줄 고름. 소리나 타임라인에 끌어다 놓으면 차례로 붙어요." or "대사를 소리 위로 끌면 이름이 붙어요. 긴 녹음은 '녹음 자르기'를 쓰세요.", px(10), dy, gfx.w - px(20), px(18), C_.dim)
    end
    if msg then font(2); local ls = wrap(msg, gfx.w - px(20), #one == 1 and 1 or 3); for i, l in ipairs(ls) do put(l, px(10), dy + (i - 1) * px(18), gfx.w - px(10), px(18), C_.text) end end
    local _, act2 = flow(foot, fy)
    return act or act2, inside and gfx.mouse_y < list_y + list_h
  end
  if note ~= "" and r.time_precise() - note_t < 5 then put(note, px(10), dy, gfx.w - px(20), px(18), C_.text); dy = dy + px(18)
  elseif #one > 1 then put(#one .. "개 고름. 타임라인에 끌어다 놓으면 순서대로 만들어요.", px(10), dy, gfx.w - px(20), px(18), C_.text); dy = dy + px(18) end
  if #one == 1 then
    a = one[1]
    local t = {}
    for _, v in ipairs { a.desc or "", a.prio or "", (a.loop or "") ~= "" and "Loop" or "" } do if v ~= "" then t[#t + 1] = v end end
    put(table.concat(t, " / "), px(10), dy, gfx.w - px(20), px(18), C_.text)
    put(a.memo and a.memo ~= "" and "메모: " .. a.memo or "", px(10), dy + px(18), gfx.w - px(20), px(18), C_.dim)
  elseif #one == 0 and #view > 0 and note_t + 5 < r.time_precise() then
    put("이름을 타임라인으로 끌면 리전이 생겨요. 목록 안에서 끌면 순서가 바뀌어요.", px(10), dy, gfx.w - px(20), px(18), C_.dim)
  end
  local _, act2 = flow(foot, fy)
  return act or act2, inside and gfx.mouse_y < list_y + list_h
end

------------------------------------------------------------------ 마우스
local function arrange_time(x, y)              -- 화면 좌표가 타임라인 위인지, 몇 초인지
  local hit = false
  local tr, info = nil, ""
  if r.GetThingFromPoint then
    tr, info = r.GetThingFromPoint(x, y)
    hit = info and (info:find("arrange", 1, true) or info:find("ruler", 1, true) or info:find("envelope", 1, true)) and true or false
  else
    local t, k = r.GetTrackFromPoint(x, y); hit = t ~= nil and k ~= 2
  end
  if not hit then return nil end
  local t = r.GetSet_ArrangeView2(0, false, x, x + 1, 0, 0)
  if r.GetToggleCommandState(1157) == 1 then t = r.SnapToGrid(0, t) end
  return math.max(0, t)
end
local function tip(t, x, y) r.TrackCtl_SetToolTip(t, x, y, true) end

local function handle(inside)
  local cap = gfx.mouse_cap
  local down = cap & 1 == 1
  if click and inside then
    local i = row_at(gfx.mouse_y)
    local a = view[i]
    if a then
      if cap & 4 == 4 then sel[a.name] = not sel[a.name] or nil; anchor = i
      elseif cap & 8 == 8 and anchor then
        sel = {}
        for k = math.min(anchor, i), math.max(anchor, i) do if view[k] then sel[view[k].name] = true end end
      else
        if not sel[a.name] then sel = { [a.name] = true } end
        anchor = i
        drag = { x = gfx.mouse_x, y = gfx.mouse_y, name = a.name, a = a }
      end
    else sel = {} end
  end
  if rclick and inside then
    local a = view[row_at(gfx.mouse_y)]
    if a then if not sel[a.name] then sel = { [a.name] = true } end; row_menu(a) end
  end
  if not drag then return end
  if down then
    if not drag.on and math.abs(gfx.mouse_x - drag.x) + math.abs(gfx.mouse_y - drag.y) > 6 then drag.on = true end
    if drag.on then
      local x, y = r.GetMousePosition()
      local list = picked()
      local n = #list
      local label = n > 1 and n .. "개" or drag.name
      if over(0, 0, gfx.w, gfx.h) then tip(label, x + 18, y + 14)
      else
        local t = arrange_time(x, y)
        local it = t and r.GetItemFromPoint(x, y, true)
        tip(label .. "\n" .. (t and preview(list, t, it) or "타임라인에 놓으세요"), x + 18, y + 14)
      end
    end
  else
    local d = drag
    drag = nil
    if d.on then
      tip("", 0, 0)
      if over(0, 0, gfx.w, gfx.h) then if d.to then reorder(d.to) end
      else
        local x, y = r.GetMousePosition()
        local t = arrange_time(x, y)
        if t then drop(picked(), t, (r.GetItemFromPoint(x, y, true))) else say("타임라인 위에 놓아야 리전이 생겨요.") end
      end
    else                                       -- 끌지 않고 그냥 누름
      sel = { [d.name] = true }
      local now = r.time_precise()
      if go(d.a) and last_name == d.name and now - last_t < 0.45 then  -- 두 번 누르면 재생
        r.Main_OnCommand(1016, 0); r.Main_OnCommand(1007, 0); last_name = ""
      else last_name, last_t = d.name, now end
    end
  end
end

local function do_action(act)
  if type(act) == "function" then act()
  elseif act == "news" then open_sheet(sheet)
  elseif act == "next" then next_empty()
  elseif act == "all" then
    if #view == 0 then say(V.on and "먼저 대본을 넣어 주세요." or "먼저 시트를 넣어 주세요."); return end
    local k = V.on and menu { "보이는 " .. #view .. "줄: 리전만", "보이는 " .. #view .. "줄: 리전 + 캐릭터별 트랙" }
      or menu { "보이는 " .. #view .. "개: 리전만", "보이는 " .. #view .. "개: 리전 + 트랙 + 라우팅" }
    if k == 1 then put_all(view, false) elseif k == 2 then put_all(view, true) end
  elseif act == "owner" then
    local names, seen = {}, {}
    for _, a in ipairs(L) do local o = own(a); if not a.hide then if not seen[o] then seen[o] = 0; names[#names + 1] = o end; seen[o] = seen[o] + 1 end end
    local t = { "전부" }
    for _, n in ipairs(names) do t[#t + 1] = n .. " (" .. seen[n] .. ")" end
    local k = menu(t)
    if k > 0 then owner_f = k == 1 and "" or names[k - 1]; sel = {}; scroll = 0 end
  elseif act == "state" then
    local t, st = { "전부" }, V.on and { "none", "empty", "sound", "done", "odd", "redo" } or STATES
    for _, s in ipairs(st) do t[#t + 1] = lab(s) end
    local k = menu(t)
    if k > 0 then state_f = k == 1 and "" or st[k - 1]; sel = {}; scroll = 0 end
  elseif act then run(act) end
end

local function step(d)                          -- 위아래 화살표
  local i = 0
  for k, a in ipairs(view) do if sel[a.name] then i = k; if d < 0 then break end end end
  i = math.max(1, math.min(#view, i + d))
  if view[i] then sel = { [view[i].name] = true }; anchor = i; show_row(i); go(view[i]) end
end
local function keys()
  local c, u = gfx.getchar()
  while c > 0 do
    local code = u and u > 0 and u or (c >> 24) == 117 and c & 0xFFFFFF or c      -- 한글 등
    if V.review and (c == 30064 or c == 1685026670) then V.review.scroll = V.review.scroll + (c == 30064 and -1 or 1) * px(24)
    elseif c == 30064 then step(-1) elseif c == 1685026670 then step(1)
    elseif typing then
      if c == 8 then find = find:sub(1, (utf8.offset(find, -1) or 1) - 1) elseif c == 13 or c == 27 then typing = false
      elseif code >= 32 and code ~= 127 and code < 0x110000 and (c < 256 or (c >> 24) == 117 or (u or 0) >= 128) then find = find .. utf8.char(code) end
      scroll = 0
    elseif c == 32 then r.Main_OnCommand(40044, 0)
    elseif c == 26 then r.Main_OnCommand(40029, 0)
    elseif c == 22 and not V.review then V.paste()
    elseif c == 27 and V.review then V.review = nil
    elseif V.review then                       -- 확인 화면에서는 나머지 키를 안 씀
    elseif c == 1 then for _, a in ipairs(view) do sel[a.name] = true end
    elseif c == 27 and drag then drag = nil; tip("", 0, 0) end
    c, u = gfx.getchar()
  end
  return c
end

local dropped, dropped_t = "", 0
local function files()
  local ok, p = gfx.getdropfile(0)
  if not ok or ok == 0 or not p or p == "" then return end
  gfx.getdropfile(-1)
  local now = r.time_precise()
  if p == dropped and now - dropped_t < 1 then return end
  dropped, dropped_t = p, now
  local e = p:lower():match("%.(%w+)$") or ""
  if ("xlsx csv docx hwpx txt md hwp doc pdf"):find("%f[%w]" .. e .. "%f[%W]") and e ~= "" then
    if not V.file(p) then open_sheet(p) end
  else say("엑셀 시트나 대본 파일(.docx .hwpx .txt .xlsx .csv)을 놓아 주세요.") end
end

local function close()
  local d, x, y, w, h = gfx.dock(-1, 0, 0, 0, 0)
  if r.set_action_options then r.set_action_options(8) end
  if (w or 0) > 50 then r.SetExtState(PREF, "win", table.concat({ d, x, y, w, h }, " "), true) end
end

local function loop()
  local now = r.time_precise()
  local p, path = r.EnumProjects(-1)
  p, path = tostring(p), path or ""
  local v, moved = C.get("ver"), p ~= V.p or path ~= V.path
  if v ~= ver or moved then                    -- 다른 프로젝트를 열었거나 되돌리기 함
    local same = V.p == nil and ver ~= nil or v == ver and (v ~= "" or p == V.p and V.path == "")
    if not same then load_project(moved); scroll = 0 end
    V.p, V.path = p, path
  end
  if V.job then                                -- 긴 일은 화면이 멈추지 않게 조금씩
    local till = r.time_precise() + 0.04
    repeat
      local ok, x = coroutine.resume(V.job.co)
      if not ok then V.job = nil; r.MB("하다가 멈췄어요. 바뀐 것이 있으면 Ctrl+Z로 되돌려 주세요.\n" .. tostring(x), T, 0)
      elseif coroutine.status(V.job.co) == "dead" then V.job = nil
      else V.job.pct = x end
    until not V.job or r.time_precise() > till
  end
  local c = r.GetProjectStateChangeCount(0)
  if c ~= change or now - slow > 5 then change = c; slow = now; refresh() end
  if now - tick > 2 and not drag then          -- 시트 파일이 바뀌었는지
    tick = now
    if sheet ~= "" and raw and not news then
      local s = C.slurp(sheet)
      if s and #s > 0 and s ~= raw then news = s end
    end
    if V.on and V.src ~= "" and V.src_raw and not V.review then
      local s = C.slurp(V.src)
      if s and #s > 0 and s ~= V.src_raw then V.src_raw = s; V.srcnews = true end
    end
  end
  filter()
  local cp = r.GetCursorPosition()             -- 타임라인에서 고른 자리를 목록에도 표시
  if cp ~= cursor and not drag then
    cursor = cp
    local g = #picked() <= 1 and at_time(cp)
    if g then for i, a in ipairs(view) do if a.name == g.name then sel = { [a.name] = true }; anchor = i; show_row(i); break end end end
  end
  local cap = gfx.mouse_cap
  click = cap & 1 == 1 and mouse.cap & 1 == 0
  rclick = cap & 2 == 2 and mouse.cap & 2 == 0
  mouse.cap = cap
  local act, inside
  if V.review then act = V.draw(); drag = nil
  else act, inside = draw(); if not V.job then handle(inside) else act = nil end end
  do_action(act)
  files()
  if keys() < 0 then return end
  gfx.update()
  r.defer(loop)
end

V.set(r.GetExtState(PREF, "mode") == "vo")
if r.set_action_options then r.set_action_options(1 | 4) end   -- 한 번 더 실행하면 창이 닫힘
local w = {}
for v in r.GetExtState(PREF, "win"):gmatch("%-?%d+") do w[#w + 1] = tonumber(v) end
gfx.init("사운드 시트", w[4] or 460, w[5] or 640, w[1] or 0, w[2] or 120, w[3] or 120)
r.atexit(close)
loop()
