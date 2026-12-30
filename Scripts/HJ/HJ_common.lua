-- HJ_common.lua  |  Functions shared by the HJ scripts. Do not run directly.
local r = reaper
local M = {}

-- 파일 이름 규칙: 종류_주인_동작..._번호   예) SFX_Keeper_Attack_Sword_01, SW_UI_Button_Click_01
M.TYPES = { SW = true, SFX = true, UI = true, AMB = true, VO = true, MUS = true }
M.PATTERN = "^(%u+)_[%w_]+_(%d%d%d?)$"             -- 대사는 세 자리 번호도 씀

function M.track_name(t) local _, n = r.GetSetMediaTrackInfo_String(t, "P_NAME", "", false); return n end

function M.regions()
  local out, i = {}, 0
  while true do
    local ok, isrgn, a, b, name, id, color = r.EnumProjectMarkers3(0, i)
    if ok == 0 then break end
    if isrgn then out[#out + 1] = { a = a, b = b, name = name, id = id, color = color } end
    i = i + 1
  end
  return out
end

-- 참고 영상인지. 영상 클립의 소리는 내가 만든 소리로 세지 않습니다.
local VIDEO = { mp4 = true, mov = true, mkv = true, avi = true, webm = true, wmv = true, m4v = true, mpg = true, mpeg = true, flv = true, ts = true }
function M.is_video(it)
  local take = r.GetActiveTake(it)
  if not take or r.TakeIsMIDI(take) then return false end
  local src = r.GetMediaItemTake_Source(take)
  while src do
    if r.GetMediaSourceType(src) == "VIDEO" then return true end
    local up = r.GetMediaSourceParent(src)
    if not up then
      local f = r.GetMediaSourceFileName(src) or ""
      return VIDEO[(f:match("%.(%w+)$") or ""):lower()] == true
    end
    src = up
  end
  return false
end
function M.is_audio(it) return r.GetActiveTake(it) ~= nil and not M.is_video(it) end

-- 구간 안에서 시작하는 소리들
function M.items_in(a, b)
  local out = {}
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    if M.is_audio(it) and r.GetMediaItemInfo_Value(it, "B_MUTE") == 0 then
      local p = r.GetMediaItemInfo_Value(it, "D_POSITION")
      local e = p + r.GetMediaItemInfo_Value(it, "D_LENGTH")
      if p >= a - 0.0005 and p < b then out[#out + 1] = { it = it, a = p, b = e, track = r.GetMediaItemTrack(it) } end
    end
  end
  return out
end

-- 소리들의 레이어 트랙을 모두 품은 가장 안쪽 폴더. 이 트랙을 렌더합니다.
function M.asset_track(items)
  if #items == 0 then return nil end
  local function parents(t)
    local list = {}
    local p = r.GetParentTrack(t)
    while p do list[#list + 1] = p; p = r.GetParentTrack(p) end
    return list
  end
  local cand = parents(items[1].track)
  if #cand == 0 then cand = { items[1].track } end
  for _, c in ipairs(cand) do
    local all = true
    for _, x in ipairs(items) do
      local hit = x.track == c
      for _, p in ipairs(parents(x.track)) do if p == c then hit = true end end
      if not hit then all = false; break end
    end
    if all then return c end
  end
end

-- 폴더 이름의 [M]은 모노, 그 밖에는 스테레오
function M.is_mono(t) return M.track_name(t):find("[M]", 1, true) ~= nil end

-- 리전마다 렌더할 트랙 정하기. 레이어를 모두 품은 폴더가 없으면 마스터로 내보냄
function M.route(rg)
  local items, master = M.items_in(rg.a, rg.b), r.GetMasterTrack(0)
  for i = 0, r.CountTracks(0) - 1 do r.SetRegionRenderMatrix(0, rg.id, r.GetTrack(0, i), -1) end
  r.SetRegionRenderMatrix(0, rg.id, master, -1)
  if #items == 0 then return nil end
  local t = M.asset_track(items)
  -- 대사(VO)는 [ST]라고 적힌 폴더가 아니면 모노
  local mono = t and (M.is_mono(t) or rg.name:sub(1, 3) == "VO_" and not M.track_name(t):find("[ST]", 1, true))
  r.SetRegionRenderMatrix(0, rg.id, t or master, mono and 2 or 4)
  return t or master
end

-- 이 구간에서 들리는 영상 클립이 있는지
function M.video_on(a, b)
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    local p = r.GetMediaItemInfo_Value(it, "D_POSITION")
    if p < b and p + r.GetMediaItemInfo_Value(it, "D_LENGTH") > a and r.GetMediaItemInfo_Value(it, "B_MUTE") == 0
      and r.GetMediaTrackInfo_Value(r.GetMediaItemTrack(it), "B_MUTE") == 0 and M.is_video(it) then return true end
  end
  return false
end

function M.markers()
  local out, i = {}, 0
  while true do
    local ok, isrgn, a, _, name, id, color = r.EnumProjectMarkers3(0, i)
    if ok == 0 then break end
    if not isrgn then out[#out + 1] = { a = a, name = name, id = id, color = color } end
    i = i + 1
  end
  return out
end

-- 내보내기 전 검사. 문제 목록 { name, text }, 빈 리전 수, 리전 수를 돌려줍니다. 프로젝트는 바꾸지 않습니다.
-- listed에 있는 이름은 시트에서 정한 것이라 이름 규칙은 보지 않습니다.
function M.check(listed)
  local rg, bad, seen, count, empty = M.regions(), {}, {}, {}, 0
  local function add(name, t) bad[#bad + 1] = { name = name, text = (name ~= "" and name or "(unnamed)") .. ": " .. t } end
  for i, g in ipairs(rg) do
    local kind, num = g.name:match(M.PATTERN)
    if listed and listed[g.name] and not (kind and M.TYPES[kind]) then     -- 시트의 이름 규칙을 따름
    elseif not kind then add(g.name, "does not follow the naming rule, e.g. SFX_Keeper_Attack_Sword_01")
    elseif not M.TYPES[kind] then add(g.name, "must start with SW, SFX, UI, AMB, VO or MUS")
    elseif kind ~= "VO" then                    -- 대사는 대본에서 빠진 줄 때문에 번호가 건너뛰어도 됨
      local base = g.name:gsub("_%d+$", "")
      count[base] = count[base] or { n = 0, max = 0 }
      count[base].n = count[base].n + 1
      count[base].max = math.max(count[base].max, tonumber(num))
    end
    local key = g.name:lower()
    if seen[key] then add(g.name, "duplicate name, one file would overwrite the other") end
    seen[key] = true
    local items = M.items_in(g.a, g.b)
    if #items == 0 then empty = empty + 1
    else
      local a, b = math.huge, 0
      for _, x in ipairs(items) do a = math.min(a, x.a); b = math.max(b, x.b) end
      if a - g.a > 0.01 then add(g.name, string.format("%.0f ms of silence at the start, it will sound late in game", (a - g.a) * 1000)) end
      if b > g.b + 0.001 then add(g.name, string.format("the end of the sound is cut by %.0f ms", (b - g.b) * 1000)) end
      if not M.asset_track(items) and M.video_on(g.a, g.b) then
        add(g.name, "the reference video's audio would be exported too. Mute the video track or put the layers in one folder")
      end
      if g.b - b > 0.5 and not g.name:find("Loop", 1, true) then add(g.name, string.format("%.1f s of silence at the end", g.b - b)) end
    end
    for j = i + 1, #rg do
      if rg[j].a < g.b - 0.0005 and rg[j].b > g.a + 0.0005 then add(g.name, "overlaps " .. rg[j].name) end
    end
  end
  for base, c in pairs(count) do if c.max ~= c.n then add(base, "numbers are not continuous") end end
  local loose = 0
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    if M.is_audio(it) and r.GetMediaItemInfo_Value(it, "B_MUTE") == 0 then
      local p, inside = r.GetMediaItemInfo_Value(it, "D_POSITION"), false
      for _, g in ipairs(rg) do if p >= g.a - 0.0005 and p < g.b then inside = true end end
      if not inside then loose = loose + 1 end
    end
  end
  if loose > 0 then add("Outside regions", loose .. " sounds will not be exported") end
  return bad, empty, #rg
end
return M
