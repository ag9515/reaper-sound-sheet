-- HJ_script.lua  |  Splits a script into characters, lines, directions and scenes. Do not run directly.
local S = {}
local X                                        -- HJ_xlsx (압축 풀기, 글자 변환)
function S.use(x) X = x end

------------------------------------------------------------------ 바꿔도 되는 값
-- 자주 나오는 이름의 영문. 여기 없으면 발음대로 적습니다.
local CODE = {
  ["나레이터"] = "NAR", ["나레이션"] = "NAR", ["내레이터"] = "NAR", ["내레이션"] = "NAR", ["해설"] = "NAR", ["해설자"] = "NAR",
  ["N"] = "NAR", ["NA"] = "NAR", ["NARRATOR"] = "NAR", ["NARRATION"] = "NAR",
  ["시스템"] = "SYS", ["안내"] = "SYS", ["안내음성"] = "SYS", ["SYSTEM"] = "SYS",
  ["플레이어"] = "Player", ["주인공"] = "Hero", ["보스"] = "Boss", ["몬스터"] = "Monster", ["상인"] = "Merchant",
  ["병사"] = "Soldier", ["기사"] = "Knight", ["왕"] = "King", ["여왕"] = "Queen", ["공주"] = "Princess", ["왕자"] = "Prince",
  ["마녀"] = "Witch", ["마법사"] = "Mage", ["촌장"] = "Chief", ["대장장이"] = "Smith", ["의사"] = "Doctor", ["경찰"] = "Police",
  ["남자"] = "Man", ["여자"] = "Woman", ["소년"] = "Boy", ["소녀"] = "Girl", ["아이"] = "Kid", ["노인"] = "Elder",
  ["할머니"] = "Grandma", ["할아버지"] = "Grandpa", ["엄마"] = "Mom", ["아빠"] = "Dad", ["선생님"] = "Teacher",
  ["기타"] = "ETC", ["모두"] = "All", ["다같이"] = "All", ["군중"] = "Crowd", ["사람들"] = "Crowd", ["마을사람"] = "Villager", ["주민"] = "Villager",
}
local MONSTER = { Monster = true, Boss = true }
-- 콜론 앞에 와도 캐릭터가 아닌 말
local NOT_NAME = {}
for w in ([[시간 장소 배경 날짜 제목 작가 작성자 작성일 등장인물 인물 캐릭터 배경음 배경음악 효과음 음악 사운드 소리 인서트 컷 자막 화면 카메라 연출 참고 주의 메모 비고
분량 버전 장르 로그라인 기획의도 의도 줄거리 시놉시스 주제 지문 상황 설명 때 곳 부제 원작 각본 감독 러닝타임 페이지 총 예 예시 목표 순서 링크 출처
BGM SFX SE FX INSERT CUT TITLE TIME DATE PLACE LOCATION NOTE SOUND MUSIC CAMERA FADEIN FADEOUT AUTHOR GENRE VERSION LOGLINE SYNOPSIS CAST CHARACTERS HTTP HTTPS]]):gmatch("%S+") do NOT_NAME[w] = true end
local HEAD = {                                 -- 표로 된 대본의 제목 칸
  text = { "대사", "대사내용", "대본", "내용", "원문", "한국어", "자막", "line", "lines", "dialogue", "dialog", "text", "script", "ko", "kr", "korean" },
  who = { "캐릭터", "캐릭터명", "화자", "인물", "인물명", "배역", "역할", "이름", "말하는사람", "character", "speaker", "name", "role", "who", "actor" },
  dir = { "연기메모", "연기지시", "지문", "감정", "톤", "말투", "디렉션", "연기", "direction", "directions", "emotion", "tone", "acting", "delivery" },
  ctx = { "상황", "상황설명", "context", "situation" },
  scene = { "장면", "씬", "씬번호", "챕터", "퀘스트", "스테이지", "컷", "scene", "chapter", "quest", "stage" },
  note = { "비고", "메모", "note", "notes", "comment" },
  file = { "파일이름", "파일명", "리소스명", "filename", "file" },
}
------------------------------------------------------------------

local WS = "　"                                -- 전각 공백
local function trim(v)
  v = tostring(v or ""):gsub("\194\160", " "):gsub("\226\128\139", ""):gsub("\239\187\191", "")
  v = v:gsub("^%s+", ""):gsub("%s+$", "")
  while v:sub(1, 3) == WS do v = v:sub(4):gsub("^%s+", "") end
  while v:sub(-3) == WS do v = v:sub(1, -4):gsub("%s+$", "") end
  return v
end
S.trim = trim
local function squeeze(v) return trim((v:gsub(WS, " "):gsub("%s+", " "))) end
local function key(v) return (v:gsub(WS, ""):gsub("%s+", ""):lower()) end
local function len(v) return utf8.len(v) or #v end
-- 한글은 여러 바이트라서 [ ] 묶음으로 찾으면 글자가 깨짐. 앞뒤 글자는 이 함수로 봄
local function starts(v, list) for _, w in ipairs(list) do if v:sub(1, #w) == w then return w end end end
local function ends(v, list) for _, w in ipairs(list) do if #v >= #w and v:sub(-#w) == w then return w end end end
local function peel(v, a, b)                   -- 앞의 a들과 뒤의 b들을 벗김
  local w = starts(v, a)
  while w do v = trim(v:sub(#w + 1)); w = starts(v, a) end
  w = ends(v, b)
  while w do v = trim(v:sub(1, -#w - 1)); w = ends(v, b) end
  return v
end
local OPEN, SHUT = { "(", "（", "[", "［" }, { ")", "）", "]", "］" }
local function boxed(v) return starts(v, OPEN) ~= nil and ends(v, SHUT) ~= nil end

-- 비교할 때 쓰는 모양: 띄어쓰기와 문장 부호를 뺌
function S.norm(v)
  v = tostring(v or ""):lower():gsub("[%s%p]", "")
  for _, c in ipairs { WS, "…", "“", "”", "‘", "’", "「", "」", "『", "』", "·", "，", "．", "！", "？", "～", "—", "–", "―" } do v = v:gsub(c, "") end
  return v
end

------------------------------------------------------------------ 영문 이름
local CHO = { "g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h" }
local JUNG = { "a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i" }
local JONG = { "", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l", "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t" }
local function roman(v)
  local o = {}
  for _, c in utf8.codes(v) do
    if c >= 0xAC00 and c <= 0xD7A3 then
      local n = c - 0xAC00
      o[#o + 1] = CHO[n // 588 + 1] .. JUNG[n % 588 // 28 + 1] .. JONG[n % 28 + 1]
    elseif c < 128 then o[#o + 1] = string.char(c) else o[#o + 1] = " " end
  end
  return table.concat(o)
end
local function camel(v)
  local o = {}
  for w in v:gmatch("[%w]+") do o[#o + 1] = w:sub(1, 1):upper() .. w:sub(2) end
  return table.concat(o)
end
function S.code(who)
  who = squeeze(who)
  local base, num = who:match("^(.-)%s*(%d*)$")
  local hit = CODE[key(who)] or CODE[who:gsub(" ", ""):upper()] or CODE[base:gsub(" ", "")] and CODE[base:gsub(" ", "")] .. num
  if hit then return hit end
  if who:match("^[%u%s%d'%-]+$") then who = who:lower() end          -- JOHN SMITH -> JohnSmith
  local o = {}
  for w in who:gmatch("%S+") do
    local b, n = w:match("^(.-)(%d*)$")
    o[#o + 1] = CODE[b] and b ~= "N" and CODE[b] .. n or camel(roman(w))
  end
  local c = table.concat(o)
  if c == "" then c = "Char" end
  if c:match("^%d") then c = "C" .. c end
  return c
end

------------------------------------------------------------------ 말하는 데 걸리는 시간(초) 어림
function S.seconds(text)
  local syl, pause, word = 0, 0, 0
  if not utf8.len(text) then return 2 end
  local eng = false
  for _, c in utf8.codes(text) do
    local a = c < 128 and string.char(c) or ""
    if c >= 0xAC00 and c <= 0xD7A3 then syl = syl + 1
    elseif a:match("%d") then syl = syl + 1.5 end
    if a:match("%a") then if not eng then word = word + 1 end; eng = true elseif a ~= "'" then eng = false end
    if a:match("[%.,%?!]") or c == 0x2026 then pause = pause + 1 end
  end
  return math.max(0.8, syl / 5.2 + word / 2.8 + pause * 0.25 + 0.3)
end

-- 소리 조각과 대사의 개수가 다를 때 길이를 견줘 짝짓기. 비슷한 조각이 잇달아 있으면 다시 읽은 것으로 보고 뒤의 것을 씀
-- dur = 조각 길이들, est = 대사의 어림 길이들. to[조각] = 대사 번호 (없으면 건너뛴 조각)
function S.match(dur, est, lock)
  local n, m = #dur, #est
  local to = {}
  if n == m or n * m > 4e6 then for i = 1, math.min(n, m) do to[i] = i end; return to end
  local rate = 1
  for pass = 1, 2 do
    if pass == 1 then
      local a, b = {}, {}
      for i, v in ipairs(dur) do a[i] = v end
      for i, v in ipairs(est) do b[i] = v end
      table.sort(a); table.sort(b)
      rate = a[(n + 1) // 2] / b[(m + 1) // 2]
    else
      local t = {}
      for i, j in pairs(to) do t[#t + 1] = dur[i] / est[j] end
      table.sort(t); rate = t[(#t + 1) // 2] or rate
    end
    local function cost(i, j) return math.min(2.5, math.abs(math.log((dur[i] + 0.15) / (est[j] * rate + 0.15)))) end
    local function skip(i)                     -- 조각 i를 건너뛰는 값: 바로 뒤 조각과 길이가 비슷하면 쌈
      if n < m then return 9 end
      local q = dur[i + 1] and math.abs(math.log(dur[i] / dur[i + 1])) or 1
      return math.min(1, q * 1.6)
    end
    local D, B = { [0] = {} }, {}
    for j = 0, m do D[0][j] = n < m and j * 0.6 or j == 0 and 0 or 1e9 end
    for i = 1, n do
      D[i], B[i] = {}, {}
      for j = 0, m do
        local best, how = D[i - 1][j] + skip(i), 1
        if j > 0 then
          local c = D[i - 1][j - 1] + cost(i, j)
          if c <= best then best, how = c, 2 end
          if n < m and D[i][j - 1] + 0.6 < best then best, how = D[i][j - 1] + 0.6, 3 end
        end
        if lock and i == 1 and j > 0 then best, how = j == 1 and 0 or n < m and (j - 1) * 0.6 or 1e9, j == 1 and 2 or 3 end
        if lock and i == 1 and j == 0 then best = 1e9 end
        D[i][j], B[i][j] = best, how
      end
    end
    to = {}
    local i, j = n, m
    while i > 0 do
      local h = B[i][j]
      if h == 2 then to[i] = j; i, j = i - 1, j - 1 elseif h == 3 then j = j - 1 else i = i - 1 end
    end
  end
  return to
end

-- 짝지은 결과가 길이로 봐서 얼마나 어긋나는지 (0이면 딱 맞음)
function S.gap_score(dur, est, to)
  local t = {}
  for i, j in pairs(to) do t[#t + 1] = math.log((dur[i] + 0.15) / (est[j] + 0.15)) end
  if #t == 0 then return 9 end
  table.sort(t)
  local mid, sum = t[(#t + 1) // 2], 0
  for _, v in ipairs(t) do sum = sum + math.min(2, math.abs(v - mid)) end
  return sum / #t
end

------------------------------------------------------------------ 파일 열기
-- 문서(docx, hwpx) 안의 문단과 표를 줄로. 표의 한 줄은 { 칸, 칸, … }
local function walk(xml, pre)
  xml = xml:gsub("<mc:Fallback>.-</mc:Fallback>", "")
  local out, cells, cell, buf, depth, ind = {}, nil, nil, {}, 0, false
  local function flush()
    local t = table.concat(buf); buf = {}
    if cell then cell[#cell + 1] = t
    else for s in (t .. "\n"):gmatch("(.-)\n") do out[#out + 1] = (ind and "\t" or "") .. s end end
    ind = false
  end
  for tag, txt in xml:gmatch("<([^>]+)>([^<]*)") do
    local close, p, name = tag:match("^(/?)([%w]+):([%w]+)")
    if p == pre then
      local single = tag:sub(-1) == "/"
      if name == "t" then
        if close == "" and not single then buf[#buf + 1] = X.plain(txt)
        elseif close == "" then buf[#buf + 1] = "" end
      elseif name == "tab" and (single or pre == "hp") and close == "" then
        if tag:find("val=", 1, true) == nil then buf[#buf + 1] = "\t" .. X.plain(txt) end
      elseif (name == "br" or name == "cr" or name == "lineBreak") and close == "" then
        if not tag:find('type="page"', 1, true) then buf[#buf + 1] = "\n" .. X.plain(txt) end
      elseif name == "nbSpace" or name == "fwSpace" then buf[#buf + 1] = " " .. X.plain(txt)
      elseif name == "noBreakHyphen" then buf[#buf + 1] = "-"
      elseif name == "ind" and pre == "w" and not cell then
        local l = tonumber(tag:match('w:left="(%d+)"') or tag:match('w:start="(%d+)"')) or 0
        if l > 0 and not tag:find("hanging", 1, true) then ind = true end
      elseif name == "p" and pre == "w" and single then flush()
      elseif name == "p" and close == "/" then flush()
      elseif name == "tbl" then
        if close == "" and not single then
          if #buf > 0 and not cell then flush() end
          depth = depth + 1
        else depth = math.max(0, depth - 1) end
      elseif depth == 1 and name == "tr" then
        if close == "" then cells = {} elseif cells then out[#out + 1] = cells; cells = nil end
      elseif depth == 1 and name == "tc" then
        if close == "" then cell = {} elseif cell and cells then cells[#cells + 1] = trim(table.concat(cell, "\n")); cell = nil end
      end
    end
  end
  if #buf > 0 then flush() end
  return out
end

-- 파일 내용을 줄 목록으로. 엑셀이면 { sheets = … }
function S.open(raw)
  if raw:sub(1, 2) == "PK" then
    local ok, get = pcall(X.unzip, raw)
    if not ok then return nil, "Could not read the file." end
    if get("word/document.xml") then return { lines = walk(get("word/document.xml"), "w") } end
    if get("Contents/section0.xml") then
      local all, i = {}, 0
      while get("Contents/section" .. i .. ".xml") do
        for _, l in ipairs(walk(get("Contents/section" .. i .. ".xml"), "hp")) do all[#all + 1] = l end
        i = i + 1
      end
      return { lines = all }
    end
    if get("xl/workbook.xml") then
      local sh, e = X.read("", raw)
      if not sh then return nil, e end
      return { sheets = sh }
    end
    return nil, "This is not a script file."
  end
  if raw:sub(1, 4) == "\208\207\17\224" or raw:sub(1, 4) == "%PDF" then
    return nil, "This format cannot be read directly.\nOpen the file, copy everything (Ctrl+A, Ctrl+C),\nand click 'Paste' in this window."
  end
  local s, e = X.text(raw)
  if not s then return nil, e end
  s = s:gsub("\r\n", "\n"):gsub("\r", "\n"):gsub("\226\128\168", "\n")
  local lines = {}
  for l in (s .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
  return { lines = lines, text = s }
end

------------------------------------------------------------------ 표로 된 대본
local LOOK = {}
for k, list in pairs(HEAD) do for _, w in ipairs(list) do LOOK[w] = LOOK[w] or {}; LOOK[w][k] = true end end
local PRIOR = { "text", "who", "dir", "ctx", "scene", "note", "file" }
local function header(row)
  local c, n = {}, 0
  for j = 1, 60 do
    local v = row[j]
    if v and len(tostring(v)) < 24 then
      local h = LOOK[key(tostring(v)):gsub("[%(%[].*$", "")]
      if h then for _, k in ipairs(PRIOR) do if h[k] and not c[k] then c[k] = j; n = n + 1; break end end end
    end
  end
  if c.text and n >= 2 then return c end
end

------------------------------------------------------------------ 괄호 안의 연기 지시 떼기
local PAIRS = { { "(", ")" }, { "（", "）" }, { "[", "]" }, { "［", "］" } }
local function strip(text)
  local dirs, whole = {}, text
  for _, p in ipairs(PAIRS) do
    local from = 1
    while true do
      local a = text:find(p[1], from, true)
      local b, e = nil, nil
      if a then b, e = text:find(p[2], a + #p[1], true) end
      if not b then break end
      local before = text:sub(1, a - 1)
      local prev = before:match("([\0-\127\194-\244][\128-\191]*)$") or ""
      if trim(before) == "" or trim(text:sub(e + 1)) == "" or prev:match("^[%s%p]$") or prev == WS or prev == "…" or prev == "”" then
        local d = trim(text:sub(a + #p[1], b - 1))
        if d ~= "" then dirs[#dirs + 1] = d end
        text = before .. " " .. text:sub(e + 1); from = a
      else from = e + 1 end                    -- AI(에이아이)처럼 붙어 있으면 대사로 둠
    end
  end
  text = squeeze(text):gsub("%s+([%.,%?!])", "%1")
  for _, q in ipairs { { '"', '"' }, { "“", "”" }, { "「", "」" }, { "『", "』" } } do
    if #text > #q[1] + #q[2] and text:sub(1, #q[1]) == q[1] and text:sub(-#q[2]) == q[2] and not text:sub(#q[1] + 1, -#q[2] - 1):find(q[2], 1, true) then
      text = trim(text:sub(#q[1] + 1, -#q[2] - 1)); break
    end
  end
  if S.norm(text) == "" then return squeeze(whole), "" end             -- (한숨)처럼 지시만 있으면 그대로 녹음할 줄
  return text, table.concat(dirs, ", ")
end
S.strip = strip

------------------------------------------------------------------ 글로 된 대본
local function part(t)                          -- 제1장, 2막, 3화
  local n, rest = (t:sub(1, 3) == "제" and trim(t:sub(4)) or t):match("^(%d+)%s*(.*)$")
  local w = n and starts(rest, { "장면", "장", "막", "화", "부", "씬", "신" })
  if w and not rest:sub(#w + 1, #w + 1):match("[%w\128-\255]") then return n end
  n, rest = t:match("^(%d+)%s*%.%s*(.+)$")    -- 12. 마을 입구 - 밤
  if n and ends(peel(rest, {}, SHUT), { "낮", "밤", "새벽", "아침", "저녁", "오전", "오후", " D", " N", "DAY", "NIGHT" }) then return n end
end
local function scene_of(s)
  local t = peel(trim(s), { "#", "*", "=", "-", "<", "[", "【", "〈" }, { "*", "=", "-", ">", "]", "】", "〉", "#" })
  if len(t) > 60 then return nil end
  local u = t:upper():gsub(WS, " ")
  local n = u:match("^S%s*#%s*(%d+)") or u:match("^SCENE%s*#?%s*(%d+)") or u:match("^SC%s*[%.#]?%s*(%d+)")
    or t:match("^씬%s*#?%s*(%d+)") or t:match("^장면%s*#?%s*(%d+)") or t:match("^신%s*#?%s*(%d+)") or t:match("^#%s*(%d+)")
    or part(t) or t:match("^챕터%s*(%d+)") or t:match("^스테이지%s*(%d+)") or t:match("^에피소드%s*(%d+)")
    or u:match("^CHAPTER%s*(%d+)") or u:match("^STAGE%s*(%d+)") or u:match("^EPISODE%s*(%d+)") or u:match("^ACT%s*(%d+)")
  if not n and s:match("^%s*#%s*%d+") then n = s:match("^%s*#%s*(%d+)") end
  if n then return t, tonumber(n) end
  if u:match("^INT[%./ ]") or u:match("^EXT[%./ ]") or t:match("^프롤로그") or t:match("^에필로그") or u:match("^PROLOGUE") or u:match("^EPILOGUE") then return t end
  if s:match("^%s*##+%s") then return t end
end
local function split_name(n)                   -- 민수(놀라며), 민수 (V.O.)
  n = squeeze((peel(trim(n), { "-", "*", "•", "·", "▶", ">" }, {}):gsub("%*+", "")))
  local a, d = n:match("^(.-)%s*[%(%[](.-)[%)%]]$")
  if not a then a, d = n:match("^(.-)%s*（(.-)）$") end
  if a and trim(a) ~= "" then return trim(a), trim(d) end
  return n, ""
end
local BAD = { "%.", ",", "!", "%?", "…", "~", '"', "“", "”", ";", "/", "=", "%+", "<", ">", "|", "→" }
local function is_name(n)
  if n == "" or n:match("^[%d%s%p]+$") or NOT_NAME[n:gsub("%s", ""):upper()] then return false end
  for _, b in ipairs(BAD) do if n:find(b) then return false end end
  local kor = n:find("[\128-\255]") ~= nil
  local _, sp = n:gsub("%s+", "")
  if sp > 2 or len(n) > (kor and 12 or 24) then return false end
  if n:match("%d$") and starts(n, { "오전", "오후", "새벽", "저녁", "아침", "밤 " }) then return false end
  if kor and sp >= 1 and ends(n, { "다", "요", "죠", "까", "네" }) then return false end    -- 문장으로 끝나는 줄
  return true
end
local VO = { VO = true, OS = true, OC = true, NA = true, N = true, E = true, F = true, OFF = true, CONTD = true, ["계속"] = true, ["소리"] = true, ["목소리"] = true }
local function drop_vo(d)                      -- (V.O.) 같은 표시는 연기 지시가 아니라 그대로 적어 둠
  local u = d:upper():gsub("[%.%s']", "")
  return VO[u] and (u == "계속" or u == "CONTD") and "" or d
end

-- 한 줄이 '이름 + 대사' 모양인지
local function shape(raw)
  local s = trim(raw)
  local flat = s:gsub("：", ":")
  local n, t = flat:match("^([^:]+):%s*(.*)$")
  if n and not (n:match("%d$") and t:match("^%d%d")) and t:sub(1, 2) ~= "//" then
    local a, d = split_name(n)
    if is_name(a) then return "colon", a, d, trim(t) end
  end
  for _, p in ipairs { { "%[", "%]" }, { "【", "】" }, { "<", ">" }, { "〈", "〉" }, { "《", "》" } } do
    local b, u = s:match("^" .. p[1] .. "(.-)" .. p[2] .. "%s*(.*)$")
    if b then
      local a, d = split_name(b)
      if is_name(a) and not scene_of(b) then return "bracket", a, d, trim((u:gsub("^:%s*", ""))) end
    end
  end
  local g = s:gsub(WS, "  ")
  n, t = g:match("^(.-)%s*\t+%s*(.+)$")
  if not n then n, t = g:match("^(.-)%s%s+(.+)$") end
  if n then
    local a, d = split_name(n)
    if is_name(a) then return "gap", a, d, trim(t) end
  end
  local qa
  for _, q in ipairs { { '"', '"' }, { "“", "”" }, { "「", "」" }, { "『", "』" } } do
    local p = s:find(q[1], 2, true)
    if p and #s > p + #q[1] and s:sub(-#q[2]) == q[2] and (not qa or p < qa) then qa = p end
  end
  if qa then n, t = trim(s:sub(1, qa - 1)), s:sub(qa) else n = nil end
  if n then
    local a, d = split_name(n)
    if is_name(a) then return "quote", a, d, trim(t) end
  end
  local a, d = split_name(s)
  if is_name(a) and not starts(s, OPEN) then return "alone", a, d, "" end
end

local function cut(t)                           -- 등장인물 소개 줄에서 이름만
  local at
  for _, w in ipairs { "-", "–", "—", ",", "(", "（", ":", "/", "\t" } do local p = t:find(w, 1, true); if p and p > 1 and (not at or p < at) then at = p end end
  return trim(at and t:sub(1, at - 1) or t)
end

-- 줄 목록을 { kind, who, text, dir, raw } 목록으로. kind = line, note, scene, cast
function S.classify(lines)
  local rows = {}
  local full, gap = 0, 0
  for i, l in ipairs(lines) do
    if type(l) == "string" and trim(l) ~= "" then
      full = full + 1
      if i < #lines and type(lines[i + 1]) == "string" and trim(lines[i + 1]) == "" then gap = gap + 1 end
    end
  end
  local spaced = full > 5 and gap / full > 0.85                        -- 줄마다 빈 줄이 낀 글(웹, 노션에서 복사)
  local src = {}
  local tcol
  for i, l in ipairs(lines) do
    if type(l) == "table" then
      local h = header(l)
      if h then tcol = h
      elseif tcol and (l[tcol.text] or "") ~= "" then src[#src + 1] = { row = l, col = tcol, raw = table.concat(l, "\t") }
      elseif #l == 2 and is_name((split_name(l[1]))) and l[2] ~= "" then src[#src + 1] = { row = l, col = { who = 1, text = 2 }, raw = table.concat(l, "\t") }
      else
        local t = trim(table.concat(l, "\t"))
        if t ~= "" then src[#src + 1] = { raw = t } end
      end
    else
      if trim(l) ~= "" then
        if tcol and type(lines[i - 1]) == "string" then tcol = nil end
        src[#src + 1] = { raw = l, ind = l:match("^[ \t][ \t]") or l:sub(1, 1) == "\t" or l:sub(1, 3) == WS, gap = not spaced and i > 1 and type(lines[i - 1]) == "string" and trim(lines[i - 1]) == "" }
      end
    end
  end
  -- 1) 줄 모양과 이름 후보 세기
  local seen, known, cast = {}, {}, false
  for i, e in ipairs(src) do
    if e.col then known[trim(e.row[e.col.who or 0] or "")] = true
    else
      local t = trim(e.raw)
      local bare = key(peel(t, { "[", "【", "<", "〈", "#", "*", "■", "●", "◆" }, { "]", "】", ">", "〉", "*", ":", "#" }))
      e.scene, e.num = scene_of(e.raw)
      if e.scene then cast = false
      elseif bare == "등장인물" or bare == "인물" or bare == "등장인물소개" or bare == "인물소개" or bare == "캐릭터" or bare == "캐릭터소개" or bare == "배역" or bare == "characters" or bare == "cast" then
        cast = true; e.cast = true
      else
        e.form, e.who, e.dir, e.text = shape(e.raw)
        if cast then
          local n = e.form and e.form ~= "alone" and e.who or cut(peel(t, { "-", "*", "•", "·" }, {}))
          n = split_name(n)
          if e.gap and known[n] and e.form then cast = false                -- 소개가 끝나고 대사가 시작됨
          elseif is_name(n) and (e.form ~= "alone" or len(n) < 9) then known[n] = true; e.cast = true
          else cast = false end
        end
        e.tab = e.form == "gap" and t:find("\t", 1, true) ~= nil
        if not e.cast and e.form then
          local w = seen[e.who] or { colon = 0, bracket = 0, gap = 0, quote = 0, alone = 0 }
          if e.form ~= "alone" or (src[i + 1] and not src[i + 1].gap) then w[e.form] = w[e.form] + 1 end
          seen[e.who] = w
        end
      end
    end
  end
  local strong, quotes, alone = 0, 0, 0       -- 콜론과 대괄호로 확실히 나뉜 줄, 따옴표 줄, 이름만 있는 줄
  for _, w in pairs(seen) do
    strong = strong + w.colon + w.bracket; quotes = quotes + w.quote
    if w.alone > 1 then alone = alone + w.alone end
  end
  local function trust(w, who, tab)
    local c = seen[who]
    if known[who] then return true end
    if not c then return false end
    if w == "colon" or w == "bracket" then return true end
    if c.colon + c.bracket > 0 then return true end
    if w == "quote" then return c.gap + c.quote > 1 or quotes > 2 end
    if w == "gap" then return c.gap + c.quote > 1 or (strong == 0 or tab and len(who) < 7) and not who:find("%s") end
    return c.alone > 1 or alone > 1 and c.alone > 0 and not who:find("%s") and len(who) < 7 or who:match("^[%u][%u%s%d'%.%-]+$") ~= nil and c.alone > 0
  end
  -- 2) 차례로 읽기
  local last, open = nil, false                -- 바로 앞 대사, 이름만 있던 줄 다음인지
  for _, e in ipairs(src) do
    local o = { raw = trim(e.raw):gsub("%s*\n%s*", " ") }
    if e.col then
      local function v(k) return trim((tostring(e.row[e.col[k] or 0] or ""):gsub("%s*\n%s*", " "))) end
      local who, d = split_name(v("who"))
      if v("who") == "-" then who = "Other" end
      o.kind, o.who = "line", who ~= "" and who or last and last.who or "Narrator"
      o.text, o.dir = strip(v("text"))
      local all = {}
      for _, x in ipairs { v("dir"), drop_vo(d), o.dir, v("note") } do if x ~= "" then all[#all + 1] = x end end
      o.dir, o.ctx, o.sc = table.concat(all, ", "), v("ctx"), v("scene")
      if v("file"):match("^%u+_[%w_]+$") then o.name = v("file") end
      last, open = o, false
    elseif e.cast then o.kind = "cast"; last, open = nil, false
    elseif e.scene then o.kind, o.text, o.num = "scene", e.scene, e.num; last, open = nil, false
    elseif open and last and not e.gap and not (e.form and e.form ~= "alone" and trust(e.form, e.who, e.tab)) and not (e.form == "alone" and last.text ~= "" and trust("alone", e.who)) then
      -- 이름만 있는 줄 다음: 빈 줄이 나올 때까지 그 사람 대사
      local t, d = strip(e.raw)
      if d == "" and boxed(t) then d = peel(t, OPEN, SHUT); t = "" end
      if d ~= "" then last.dir = last.dir == "" and d or last.dir .. ", " .. d end
      last.text = squeeze(last.text .. " " .. t)
      last.raw = last.raw .. " " .. trim(e.raw)
      o = nil
    elseif e.form and trust(e.form, e.who, e.tab) and (e.form ~= "alone" or seen[e.who] and seen[e.who].alone > 0) then
      o.kind, o.who = "line", e.who
      if e.form == "alone" then o.text, o.dir, open = "", drop_vo(e.dir), true
      else
        local d
        o.text, d = strip(e.text)
        local n = drop_vo(e.dir)
        o.dir = n ~= "" and d ~= "" and n .. ", " .. d or n .. d
        open = o.text == ""
      end
      last = o
    elseif last and e.ind and not e.gap and last.text ~= "" and not starts(trim(e.raw), OPEN) then
      local t, d = strip(e.raw)                -- 들여쓴 줄은 앞 대사에 이어짐
      last.text = last.text .. " " .. t; last.raw = last.raw .. " " .. trim(e.raw)
      if d ~= "" then last.dir = last.dir == "" and d or last.dir .. ", " .. d end
      o = nil
    else o.kind, o.text = "note", trim(e.raw); last, open = nil, false end
    if o then rows[#rows + 1] = o end
  end
  -- 이름만 있고 대사가 없던 줄은 지문으로
  local n = 0
  for _, o in ipairs(rows) do
    if o.kind == "line" and S.norm(o.text) == "" and not boxed(o.text) then
      if (o.dir or "") ~= "" then o.text = "(" .. o.dir .. ")"; o.dir = "" else o.kind, o.text, o.who = "note", o.raw, nil end
    end
    if o.kind == "line" then n = n + 1 end
  end
  -- 캐릭터가 하나도 없으면 모두 나레이션으로
  if n == 0 then
    for i, o in ipairs(rows) do
      if o.kind == "note" and not boxed(o.text) and not (i == 1 and #rows > 2 and len(o.text) < 20 and not ends(o.text, { ".", "?", "!", "…" })) then
        o.kind, o.who = "line", "Narrator"
        o.text, o.dir = strip(o.text)
      end
    end
  end
  return rows
end

function S.from_sheets(sheets)
  for _, s in ipairs(sheets) do
    for i, row in ipairs(s.rows) do
      local c = header(row)
      if c then
        local lines, w = { }, 0
        for j in pairs(row) do w = math.max(w, j) end
        for k = i, #s.rows do
          local t = {}
          for j = 1, w do t[j] = tostring(s.rows[k][j] or "") end
          lines[#lines + 1] = t
        end
        return S.classify(lines)
      end
      if i > 20 then break end
    end
  end
  local best                                   -- 제목 줄이 없으면 이름, 대사 두 칸으로 봄
  for _, s in ipairs(sheets) do
    local lines = {}
    for _, row in ipairs(s.rows) do
      local t = {}
      for j = 1, 12 do if row[j] and trim(row[j]) ~= "" then t[#t + 1] = trim(row[j]) end end
      if #t > 0 then lines[#lines + 1] = #t == 1 and t[1] or t end
    end
    if #lines > 0 and not best then best = S.classify(lines) end
  end
  return best
end

-- 내용 전체를 읽어서 줄 목록으로
function S.read(raw)
  local d, e = S.open(raw)
  if not d then return nil, e end
  local rows
  if d.sheets then rows = S.from_sheets(d.sheets)
  else
    if d.text then                             -- 표를 복사한 글이나 CSV
      for _, sep in ipairs { "\t", "," } do
        local sheets = d.text:find(sep, 1, true) and X.table(d.text, sep) or { { rows = {} } }
        local all, found = sheets[1].rows, false
        for i = 1, math.min(20, #all) do       -- a title or empty rows may come before the column names
          if header(all[i]) then found = true; break end
        end
        if found then rows = S.from_sheets(sheets); break end
      end
    end
    rows = rows or S.classify(d.lines)
  end
  if not rows or #rows == 0 then return nil, "There is nothing to read." end
  return rows
end
-- 이 엑셀이 대본인지 (대사 칸이 있고 효과음 시트가 아님)
function S.is_script(raw)
  local d = S.open(raw)
  if not d then return false end
  local sh = d.sheets or X.table(d.text or "", X.sep(d.text or ""))
  for _, s in ipairs(sh) do
    for i = 1, math.min(20, #s.rows) do
      local c, sfx = header(s.rows[i]), false
      for _, v in pairs(s.rows[i]) do if trim(v) == "리소스명" then sfx = true end end
      if sfx then return false end
      if c and c.who then
        local n, id = 0, 0                     -- '이름' 칸에 SW_UI_Click 같은 값이 많으면 효과음 시트
        for k = i + 1, #s.rows do
          local v = trim(s.rows[k][c.who] or "")
          if v ~= "" then n = n + 1; if v:match("^%w+_[%w_%-%.]+$") then id = id + 1 end end
        end
        return id * 2 < n or n == 0
      end
    end
  end
  return false
end

-- 확인 화면에서 고친 것을 줄에 적용. f = "note", "scene", "join", "skip", "line|캐릭터"
function S.fix(o, f)
  local k, who = f:match("^(%a+)|?(.*)$")
  if k == "line" then
    if o.kind ~= "line" then
      local t = o.raw
      if t:sub(1, #who) == who then            -- '민수 뭐라고?'에서 앞의 이름은 뺌
        local rest = trim(t:sub(#who + 1)):gsub("^:%s*", ""):gsub("^：%s*", "")
        if rest ~= "" then t = rest end
      end
      o.text, o.dir = strip(t)
    end
    o.kind, o.who = "line", who
  else o.kind, o.text, o.num = k, o.raw, k == "scene" and tonumber(o.raw:match("(%d+)")) or nil end
end

------------------------------------------------------------------ 이름 붙이기
-- rows에서 { 파일 이름, 캐릭터, 대사 … } 목록을 만듦. old는 지난번 목록이라 같은 대사는 이름을 그대로 둠
-- codes[캐릭터] = 영문 이름, taken = 이미 리전이 쓰고 있는 이름들
function S.build(rows, codes, old, taken)
  local L, scene, ctx, count, used, by_num = {}, nil, {}, 0, {}, {}
  local function code_scene(num, text)
    count = count + 1
    local n = num or count
    local c = string.format("S%02d", n)
    local k = c
    for i = 1, 25 do if not by_num[k] then break end; k = c .. string.char(65 + i) end
    by_num[k] = true
    return { code = k, text = text }
  end
  local tab_sc = {}
  for _, o in ipairs(rows) do
    if o.kind == "scene" then scene = code_scene(o.num, o.text); ctx = {}
    elseif o.kind == "join" then               -- 앞 대사에 이어 붙인 줄
      local a = L[#L]
      if a then
        local t, d = strip(o.raw)
        a.text = a.text .. " " .. t
        if d ~= "" then a.dir = a.dir == "" and d or a.dir .. ", " .. d end
      end
    elseif o.kind == "note" then ctx[#ctx + 1] = boxed(o.text) and peel(o.text, OPEN, SHUT) or o.text
    elseif o.kind == "line" then
      local sc = scene
      if (o.sc or "") ~= "" then
        if not tab_sc[o.sc] then tab_sc[o.sc] = code_scene(tonumber(o.sc:match("(%d+)")), o.sc) end
        sc = tab_sc[o.sc]
      end
      local c = codes[o.who] or S.code(o.who)
      local x = table.concat(ctx, " ")
      if (o.ctx or "") ~= "" then x = x ~= "" and x .. " " .. o.ctx or o.ctx end
      if len(x) > 90 then x = "…" .. x:sub(utf8.offset(x, -88)) end
      L[#L + 1] = { who = o.who, code = c, text = o.text, dir = o.dir or "", ctx = x, scene = sc and sc.text or "", sc = sc and sc.code or "", want = o.name, row = o }
      ctx = {}
    end
  end
  for n in pairs(taken or {}) do used[n:lower()] = true end
  for _, b in ipairs(old or {}) do used[b.name:lower()] = nil end
  -- 지난번 목록과 맞춰 보기
  local info = { same = 0, changed = 0, new = 0, gone = 0, map = {} }
  if old and #old > 0 then
    local function link(a, b, kind)
      a.old, b.hit = b, a; a.mark = kind
    end
    local ka, kb = {}, {}
    for i, a in ipairs(L) do ka[i] = S.norm(a.text) end
    for i, b in ipairs(old) do kb[i] = S.norm(b.text); b.hit = nil end
    local p, ea, eb = 1, #L, #old
    while p <= ea and p <= eb and ka[p] == kb[p] do link(L[p], old[p]); p = p + 1 end
    while ea >= p and eb >= p and ka[ea] == kb[eb] do link(L[ea], old[eb]); ea = ea - 1; eb = eb - 1 end
    local n, m = ea - p + 1, eb - p + 1
    if n > 0 and m > 0 and n * m < 9e6 then    -- 같은 대사가 가장 많이 남도록 짝짓기
      local T = {}
      for i = n, 0, -1 do
        T[i] = {}
        for j = m, 0, -1 do
          if i == n or j == m then T[i][j] = 0
          elseif ka[p + i] == kb[p + j] then T[i][j] = T[i + 1][j + 1] + 1
          else T[i][j] = math.max(T[i + 1][j], T[i][j + 1]) end
        end
      end
      local i, j = 0, 0
      while i < n and j < m do
        if ka[p + i] == kb[p + j] then link(L[p + i], old[p + j]); i = i + 1; j = j + 1
        elseif T[i + 1][j] >= T[i][j + 1] then i = i + 1 else j = j + 1 end
      end
    end
    local where = {}                           -- 자리만 옮긴 대사
    for i, b in ipairs(old) do if not b.hit then where[kb[i]] = where[kb[i]] == nil and b or false end end
    for i, a in ipairs(L) do if not a.old and where[ka[i]] and not where[ka[i]].hit then link(a, where[ka[i]]) end end
    -- 고친 대사: 같은 틈에 있고 같은 사람이며 비슷한 줄
    local function grams(t)
      local g, prev, c = {}, "", 0
      for _, u in utf8.codes(t) do local ch = utf8.char(u); g[prev .. ch] = (g[prev .. ch] or 0) + 1; prev = ch; c = c + 1 end
      return g, c
    end
    local function near(x, y)
      if x == "" or y == "" or not utf8.len(x) or not utf8.len(y) then return 0 end
      local a, na = grams(x); local b, nb = grams(y); local c = 0
      for k, v in pairs(a) do c = c + math.min(v, b[k] or 0) end
      return 2 * c / (na + nb)
    end
    local at = {}
    for i, b in ipairs(old) do at[b] = i end
    local lo = 0
    for i, a in ipairs(L) do
      if a.old then lo = at[a.old] else
        local hi = #old + 1
        for k = i + 1, #L do if L[k].old then hi = at[L[k].old]; break end end
        local best, bs = nil, 0.34
        for j = math.max(1, lo + 1), math.min(#old, math.max(hi - 1, lo)) do
          local b = old[j]
          if not b.hit then
            local s = near(ka[i], kb[j]) + (b.who == a.who and 0.15 or -0.2)
            if s > bs then best, bs = b, s end
          end
        end
        if best then link(a, best, "changed"); lo = at[best] end
      end
    end
    for _, a in ipairs(L) do
      if a.old then
        if a.mark == "changed" then info.changed = info.changed + 1 else info.same = info.same + 1 end
        a.redo = a.old.redo or a.mark == "changed" or nil
        if a.old.code == a.code then a.want = a.old.name else a.from = a.old.name end
        a.hide = a.old.hide
      else a.mark = "new"; info.new = info.new + 1 end
    end
    for _, b in ipairs(old) do if not b.hit then info.gone = info.gone + 1; used[b.name:lower()] = true end; b.hit = nil end
  end
  -- 이름: VO_캐릭터_장면_번호. 이미 쓴 번호는 다시 쓰지 않음
  local size, next_n = {}, {}
  for _, a in ipairs(L) do
    a.base = "VO_" .. a.code .. (a.sc ~= "" and "_" .. a.sc or "")
    size[a.base] = (size[a.base] or 0) + 1
    if a.want and not used[a.want:lower()] then
      a.name = a.want; used[a.want:lower()] = true
      local b, n = a.want:match("^(.-)_(%d+)$")
      if b then next_n[b] = math.max(next_n[b] or 0, tonumber(n)) end
    end
  end
  for k in pairs(used) do
    for b in pairs(size) do
      local n = k:match("^(.-)_%d+$") == b:lower() and k:match("_(%d+)$")
      if n then next_n[b] = math.max(next_n[b] or 0, tonumber(n)) end
    end
  end
  local wide = 2
  for _, n in pairs(size) do if n > 90 then wide = 3 end end
  for _, a in ipairs(L) do
    if not a.name then
      repeat next_n[a.base] = (next_n[a.base] or 0) + 1; a.name = string.format("%s_%0" .. wide .. "d", a.base, next_n[a.base]) until not used[a.name:lower()]
      used[a.name:lower()] = true
    end
    if a.from and a.from ~= a.name then info.map[a.from] = a.name end
    a.old, a.want, a.from, a.base = nil, nil, nil, nil
  end
  return L, info
end

------------------------------------------------------------------ 정리한 대본 파일 (script.csv)
local COLS = { "No", "Type", "File Name", "Character", "Context", "Line", "Direction", "Level", "Target Takes", "Sound Notes", "Scene", "Code" }
S.COLS = COLS
local function cell(v)
  v = tostring(v or "")
  if v:find('[",\r\n]') then v = '"' .. v:gsub('"', '""') .. '"' end
  return v
end
function S.csv(list)
  local t = { table.concat(COLS, ",") }
  for i, a in ipairs(list) do
    local kind = a.code == "NAR" and "Narration" or a.code == "SYS" and "System" or MONSTER[(a.code:gsub("%d+$", ""))] and "Monster" or "Dialogue"
    local v = { string.format("%03d", i), a.type or kind, a.name, a.who, a.ctx, a.text, a.dir, a.power or "", a.takes or "3", a.snd or "", a.scene, a.code }
    for k = 1, #COLS do v[k] = cell(v[k]) end
    t[#t + 1] = table.concat(v, ",")
  end
  return "\239\187\191" .. table.concat(t, "\r\n") .. "\r\n"
end

------------------------------------------------------------------ 성우용 대본 (인쇄용 HTML)
local function esc(v) return (tostring(v or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
function S.html(list, title)
  local who, seen = {}, {}
  for _, a in ipairs(list) do if not seen[a.who] then seen[a.who] = {}; who[#who + 1] = a.who end; table.insert(seen[a.who], a) end
  local t = { '<!DOCTYPE html><html><meta charset="utf-8"><title>' .. esc(title) .. '</title><style>',
    'body{font-family:"Malgun Gothic",sans-serif;margin:32px;color:#111}h1{font-size:20px;margin:0 0 4px}h2{font-size:24px;margin:0 0 4px}',
    'section{page-break-before:always}section:first-of-type{page-break-before:auto}p.m{margin:0 0 14px;color:#555;font-size:13px}',
    'table{width:100%;border-collapse:collapse}td{border-top:1px solid #bbb;padding:10px 8px;vertical-align:top}tr{page-break-inside:avoid}',
    'td.n{width:170px;font-size:12px;color:#555;overflow-wrap:anywhere}td.t{width:92px;font-size:13px;color:#555;white-space:nowrap}',
    '.l{font-size:19px;line-height:1.6}.d{font-size:14px;color:#a04000}.c{font-size:13px;color:#666}.s td{background:#eee;font-size:14px;font-weight:bold;padding:6px 8px}</style>' }
  for _, w in ipairs(who) do
    local sec = 0
    for _, a in ipairs(seen[w]) do sec = sec + S.seconds(a.text) end
    t[#t + 1] = "<section><h2>" .. esc(w) .. '</h2><p class="m">' .. esc(title) .. " · " .. #seen[w] .. " lines · about " .. (sec < 90 and math.ceil(sec) .. " seconds" or math.ceil(sec / 60) .. " minutes") .. " of speech" .. "</p><table>"
    local sc
    for _, a in ipairs(seen[w]) do
      if a.scene ~= sc and a.scene ~= "" then t[#t + 1] = '<tr class="s"><td colspan="3">' .. esc(a.scene) .. "</td></tr>" end
      sc = a.scene
      t[#t + 1] = '<tr><td class="n">' .. esc(a.name) .. "</td><td>" .. (a.ctx ~= "" and '<div class="c">' .. esc(a.ctx) .. "</div>" or "")
        .. (a.dir ~= "" and '<div class="d">(' .. esc(a.dir) .. ")</div>" or "") .. '<div class="l">' .. esc(a.text) .. '</div></td><td class="t">1 □ 2 □ 3 □</td></tr>'
    end
    t[#t + 1] = "</table></section>"
  end
  return table.concat(t, "\n") .. "</html>\n"
end
return S
