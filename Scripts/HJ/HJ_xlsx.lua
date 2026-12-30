-- HJ_xlsx.lua  |  Reads Excel (.xlsx) and CSV files. Do not run directly.
local X = {}

-- 압축 풀기 (DEFLATE)
local LB = { 3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258 }
local LE = { 0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0 }
local DB = { 1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577 }
local DE = { 0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13 }
local ORDER = { 16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15 }

local function huff(lens, n)
  local count, offs, sym = {}, {}, {}
  for i = 0, 15 do count[i] = 0 end
  for i = 0, n - 1 do count[lens[i] or 0] = count[lens[i] or 0] + 1 end
  count[0] = 0
  offs[1] = 0
  for i = 1, 14 do offs[i + 1] = offs[i] + count[i] end
  for i = 0, n - 1 do
    local l = lens[i] or 0
    if l > 0 then sym[offs[l]] = i; offs[l] = offs[l] + 1 end
  end
  return { count = count, sym = sym }
end

local function inflate(s)
  local pos, buf, cnt = 1, 0, 0
  local out, n = {}, 0
  local function bits(k)
    while cnt < k do
      buf = buf | ((s:byte(pos) or 0) << cnt); pos = pos + 1; cnt = cnt + 8
    end
    local v = buf & ((1 << k) - 1)
    buf = buf >> k; cnt = cnt - k
    return v
  end
  local function decode(h)
    local code, first, index = 0, 0, 0
    for len = 1, 15 do
      code = code | bits(1)
      local c = h.count[len]
      if code - c < first then return h.sym[index + (code - first)] end
      index = index + c; first = (first + c) << 1; code = code << 1
    end
    error("cannot decompress")
  end
  repeat
    local last, kind = bits(1), bits(2)
    if kind == 0 then
      buf, cnt = 0, 0
      local len = s:byte(pos) | (s:byte(pos + 1) << 8); pos = pos + 4
      for i = 0, len - 1 do n = n + 1; out[n] = s:byte(pos + i) end
      pos = pos + len
    elseif kind == 3 then error("cannot decompress")
    else
      local lit, dist
      if kind == 1 then
        local l, d = {}, {}
        for i = 0, 287 do l[i] = i < 144 and 8 or i < 256 and 9 or i < 280 and 7 or 8 end
        for i = 0, 29 do d[i] = 5 end
        lit, dist = huff(l, 288), huff(d, 30)
      else
        local nl, nd, nc = bits(5) + 257, bits(5) + 1, bits(4) + 4
        local cl = {}
        for i = 1, nc do cl[ORDER[i]] = bits(3) end
        local ch, l, i = huff(cl, 19), {}, 0
        while i < nl + nd do
          local v = decode(ch)
          if v < 16 then l[i] = v; i = i + 1
          else
            local prev, rep = 0, 0
            if v == 16 then prev = l[i - 1]; rep = 3 + bits(2)
            elseif v == 17 then rep = 3 + bits(3) else rep = 11 + bits(7) end
            for _ = 1, rep do l[i] = prev; i = i + 1 end
          end
        end
        local d = {}
        for j = 0, nd - 1 do d[j] = l[nl + j] end
        lit, dist = huff(l, nl), huff(d, nd)
      end
      while true do
        local v = decode(lit)
        if v < 256 then n = n + 1; out[n] = v
        elseif v == 256 then break
        else
          local len = LB[v - 256] + bits(LE[v - 256])
          local d = decode(dist) + 1
          local back = DB[d] + bits(DE[d])
          for _ = 1, len do n = n + 1; out[n] = out[n - back] end
        end
      end
    end
  until last == 1
  local t = {}
  for i = 1, n, 4096 do t[#t + 1] = string.char(table.unpack(out, i, math.min(i + 4095, n))) end
  return table.concat(t)
end

local function unzip(s)
  local e = nil
  for i = #s - 21, math.max(1, #s - 66000), -1 do
    if s:sub(i, i + 3) == "PK\5\6" then e = i; break end
  end
  if not e then error("not an Excel file") end
  local num, _, p = string.unpack("<I2I4I4", s, e + 10)
  p = p + 1
  local files = {}
  for _ = 1, num do
    local method, _, _, csize, _, nl, xl, cl = string.unpack("<I2I4I4I4I4I2I2I2", s, p + 10)
    local off = string.unpack("<I4", s, p + 42)
    files[s:sub(p + 46, p + 45 + nl)] = { m = method, size = csize, off = off + 1 }
    p = p + 46 + nl + xl + cl
  end
  return function(name)
    local f = files[name]
    if not f then return nil end
    local nl, xl = string.unpack("<I2I2", s, f.off + 26)
    local a = f.off + 30 + nl + xl
    local d = s:sub(a, a + f.size - 1)
    return f.m == 0 and d or inflate(d)
  end
end

local ENT = { lt = "<", gt = ">", quot = '"', apos = "'", amp = "&" }
local function plain(v)
  return (v:gsub("&(#?%w+);", function(k)
    if k:sub(1, 2) == "#x" then return utf8.char(tonumber(k:sub(3), 16)) end
    if k:sub(1, 1) == "#" then return utf8.char(tonumber(k:sub(2))) end
    return ENT[k]
  end))
end
local function text(xml)
  xml = xml:gsub("<rPh.->.-</rPh>", "")
  local t = {}
  for v in xml:gmatch("<t[^>/]*>(.-)</t>") do t[#t + 1] = plain(v) end
  return table.concat(t)
end

-- 모든 시트를 { 이름, 줄 목록 }으로 돌려줍니다.
local function xlsx(s)
  local get = unzip(s)
  local shared = {}
  for si in (get("xl/sharedStrings.xml") or ""):gsub("<si/>", "<si></si>"):gmatch("<si>(.-)</si>") do shared[#shared + 1] = text(si) end
  local rel = {}
  for r in (get("xl/_rels/workbook.xml.rels") or ""):gmatch("<Relationship [^>]*>") do
    local t = r:match('Target="(.-)"'):gsub("^/", "")
    rel[r:match('Id="(.-)"')] = t:find("^xl/") and t or "xl/" .. t
  end
  local out = {}
  for tag in get("xl/workbook.xml"):gmatch("<sheet [^>]*>") do
    local xml = get(rel[tag:match('r:id="(.-)"')] or "") or ""
    local rows = {}
    for body in xml:gmatch("<row[^>]*[^/]>(.-)</row>") do
      local row = {}
      for attr, rest in body:gsub("<c ([^>]*)/>", ""):gmatch("<c ([^>]*)>(.-)</c>") do
        local col, ref = 0, attr:match('r="(%u+)')
        for i = 1, #ref do col = col * 26 + ref:byte(i) - 64 end
        local kind, v = attr:match('t="(.-)"'), rest:match("<v[^>]*>(.-)</v>")
        if kind == "s" and v then row[col] = shared[tonumber(v) + 1]
        elseif kind == "inlineStr" then row[col] = text(rest)
        elseif v then row[col] = plain(v) end
      end
      rows[#rows + 1] = row
    end
    out[#out + 1] = { name = plain(tag:match('name="(.-)"')), rows = rows }
  end
  return out
end

local function csv(s, sep)
  sep = sep or ","
  s = s:gsub("^\239\187\191", ""):gsub("\r\n", "\n")
  local rows, row, i, cell = {}, {}, 1, ""
  local col = 1
  while i <= #s do
    local c = s:sub(i, i)
    if c == '"' and cell == "" then
      local j = i + 1
      while true do
        local q = s:find('"', j, true)
        if not q then cell = cell .. s:sub(j); i = #s; break end
        cell = cell .. s:sub(j, q - 1)
        if s:sub(q + 1, q + 1) == '"' then cell = cell .. '"'; j = q + 2 else i = q; break end
      end
    elseif c == sep or c == "\n" then
      row[col] = cell; cell = ""; col = col + 1
      if c == "\n" then rows[#rows + 1] = row; row = {}; col = 1 end
    else cell = cell .. c end
    i = i + 1
  end
  if cell ~= "" or col > 1 then row[col] = cell; rows[#rows + 1] = row end
  return { { name = "CSV", rows = rows } }
end

X.unzip, X.plain, X.table = unzip, plain, csv

-- 파일 쓰기. 한글 경로라 바로 못 쓰면 영어 이름으로 쓴 뒤 복사
function X.write(path, s)
  local f = io.open(path, "wb")
  if f then f:write(s); f:close(); return true end
  if not (reaper and reaper.GetOS():find("Win")) then return false end
  local tmp = X.tmp("HJ_write.tmp")
  f = io.open(tmp, "wb")
  if not f then return false end
  f:write(s); f:close()
  local out = reaper.ExecProcess('cmd.exe /C copy /Y "' .. tmp .. '" "' .. path:gsub("/", "\\") .. '"', 5000)
  os.remove(tmp)
  return out ~= nil and out:match("^0") ~= nil
end

-- 글자 방식 맞추기. 메모장과 엑셀이 쓰는 UTF-16, 한글 윈도우 방식(CP949)도 UTF-8로 바꿈
function X.powershell(cmd, wait)
  return reaper.ExecProcess('powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "' .. cmd .. '"', wait or 15000)
end
function X.tmp(name) return (reaper.GetResourcePath() .. "\\" .. name) end
function X.quote(p) return "'" .. p:gsub("'", "''") .. "'" end
function X.text(raw)
  if raw:sub(1, 3) == "\239\187\191" then raw = raw:sub(4) end
  local b = raw:sub(1, 2)
  if b == "\255\254" or b == "\254\255" then
    local f, t, i = b == "\255\254" and "<I2" or ">I2", {}, 3
    while i < #raw do
      local c = string.unpack(f, raw, i); i = i + 2
      if c >= 0xD800 and c < 0xDC00 and i < #raw then c = 0x10000 + ((c - 0xD800) << 10) + (string.unpack(f, raw, i) - 0xDC00); i = i + 2 end
      t[#t + 1] = utf8.char(c)
    end
    return table.concat(t)
  end
  if utf8.len(raw) then return raw end
  if reaper and reaper.GetOS():find("Win") then
    local a, o = X.tmp("HJ_ansi.tmp"), X.tmp("HJ_utf8.tmp")
    os.remove(o)
    local f = io.open(a, "wb")
    if f then
      f:write(raw); f:close()
      X.powershell("[IO.File]::WriteAllText(" .. X.quote(o) .. ",[IO.File]::ReadAllText(" .. X.quote(a) .. ",[Text.Encoding]::GetEncoding(949)))")
      local g = io.open(o, "rb")
      if g then local s = g:read("a"); g:close(); os.remove(a); os.remove(o); s = s:gsub("^\239\187\191", ""); if utf8.len(s) then return s end end
    end
  end
  return nil, "The text encoding could not be read.\nIn Notepad, use Save As with UTF-8 encoding.\nIn Excel, save as 'CSV UTF-8 (Comma delimited)'."
end

-- 칸을 나누는 글자: 엑셀이나 구글 시트에서 복사한 글은 탭, CSV는 쉼표
function X.sep(s)
  local n, tab, comma = 0, 0, 0
  for l in s:gmatch("[^\r\n]+") do
    n = n + 1
    if l:find("\t", 1, true) then tab = tab + 1 end
    if l:find(",", 1, true) then comma = comma + 1 end
    if n >= 50 then break end
  end
  return tab > 0 and tab >= comma and "\t" or ","
end

-- 파일 내용 읽기. 한글 이름이라 바로 못 열면 영어 이름으로 복사해서 읽음 (copy가 참일 때만)
function X.slurp(path, copy)
  local f = io.open(path, "rb")
  if not f and copy and reaper and reaper.file_exists(path) and reaper.GetOS():find("Win") then
    local tmp = reaper.GetResourcePath() .. "\\HJ_sheet.tmp"
    os.remove(tmp)
    reaper.ExecProcess('cmd.exe /C copy /Y "' .. path:gsub("/", "\\") .. '" "' .. tmp .. '"', 5000)
    f = io.open(tmp, "rb")
  end
  if not f then return nil end
  local s = f:read("a"); f:close()
  return s
end

function X.read(path, s)
  s = s or X.slurp(path, true)
  if not s then return nil, "Could not open the file.\nIf it is open in Excel, close it. If that does not help, rename the file in English." end
  if s:sub(1, 2) ~= "PK" then
    local t, e = X.text(s)
    if not t then return nil, e end
    s = t
  end
  local ok, res = pcall(s:sub(1, 2) == "PK" and xlsx or csv, s, X.sep(s))
  if not ok then return nil, "Could not read the sheet.\n" .. tostring(res) end
  return res
end
return X
