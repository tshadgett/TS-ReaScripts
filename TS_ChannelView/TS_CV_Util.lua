-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_CV_Util.lua -- small helpers shared by the rest of ChannelView.
  No ImGui in here; this file is pure Lua plus a few reaper.* calls, so
  most of it can be reasoned about (and unit-tested) on its own.
--]]

local U = {}

-- ---------------------------------------------------------------------
-- strings
-- ---------------------------------------------------------------------

function U.trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Greedy word wrap, for the odd multi-line note in a menu. Menus have no
-- width to wrap against, so the column count is given rather than
-- measured -- these notes are fixed strings, not user text.
function U.wrap_note(text, cols)
  cols = cols or 52
  local out, line = {}, ""
  for word in tostring(text or ""):gmatch("%S+") do
    if line == "" then
      line = word
    elseif #line + 1 + #word <= cols then
      line = line .. " " .. word
    else
      out[#out + 1] = line
      line = word
    end
  end
  if line ~= "" then out[#out + 1] = line end
  return table.concat(out, "\n")
end

-- A list kept in persisted ExtState: its entries apart by tabs, since
-- REAPER's settings file keeps only a value's first line. An entry's own
-- tabs and line breaks become spaces.
function U.ext_join(list)
  local out = {}
  for _, e in ipairs(list) do
    e = tostring(e):gsub("[\t\r\n]", " ")
    if e ~= "" then out[#out + 1] = e end
  end
  return table.concat(out, "\t")
end
-- Its entries back, in order (apart by tabs or line breaks).
function U.ext_split(s)
  local out = {}
  for e in tostring(s or ""):gmatch("[^\t\r\n]+") do out[#out + 1] = e end
  return out
end

-- Shorten to `n` characters with a trailing ellipsis. Used for panel
-- headers and knob labels, where the cell width is fixed.
function U.truncate(s, n)
  s = tostring(s or "")
  local len = utf8.len(s)
  if not len then
    -- (not UTF-8: by bytes)
    if #s <= n then return s end
    if n <= 1 then return s:sub(1, n) end
    return s:sub(1, n - 1) .. "\u{2026}"
  end
  if len <= n then return s end
  if n <= 1 then return s:sub(1, (utf8.offset(s, n + 1) or #s + 1) - 1) end
  return s:sub(1, utf8.offset(s, n) - 1) .. "\u{2026}"
end

-- ---------------------------------------------------------------------
-- abbreviating a parameter name to fit
-- ---------------------------------------------------------------------
-- The same idea as a control surface's scribble strip: take away the
-- least informative characters first, and only as many as it takes.
-- Each stage runs only while the name still doesn't fit, and within a
-- stage one character goes at a time, so a name loses the least it can:
--
--   1. anything in brackets        "Threshold (dB)"    -> "Threshold"
--   2. the audio world's own short forms, which read better than anything
--      worked out letter by letter: Frequency -> Freq, Attack -> Atk,
--      Resonance -> Reso, High -> Hi
--   3. words that say nothing on a control: "Resonance Control" -> "Reso"
--   4. lowercase vowels, from the right, never a word's first letter:
--      "Drive" -> "Drv", "Decay" -> "Dcy"
--   5. doubled letters: "Fill" -> "Fil"
--   6. the spaces, capitalising what follows: "Lo Cut" -> "LoCut" (also
--      tried before step 4, and taken there if that alone is enough)
--   7. and only then cut, with a dot to show it was cut
--
-- `fits(s)` answers whether s fits -- a pixel measure in the panel, a
-- character count in the tests.

U.SHORT = {
  frequency = "Freq", threshold = "Thresh", attack = "Atk", release = "Rel",
  resonance = "Reso", bandwidth = "BW", output = "Out", input = "In",
  volume = "Vol", level = "Lvl", feedback = "Fdbk", delay = "Dly",
  predelay = "PreDly", ["pre-delay"] = "PreDly", saturation = "Sat",
  distortion = "Dist", compression = "Comp", compressor = "Comp",
  sidechain = "SC", ["side-chain"] = "SC", modulation = "Mod",
  envelope = "Env", oscillator = "Osc", high = "Hi", low = "Lo",
  middle = "Mid", medium = "Med", highpass = "HP", ["high-pass"] = "HP",
  lowpass = "LP", ["low-pass"] = "LP", deesser = "DeEss", ["de-esser"] = "DeEss",
  amount = "Amt", control = "Ctrl", transient = "Trans", sustain = "Sus",
  presence = "Pres", ambience = "Amb", reverb = "Verb", character = "Char",
  harmonics = "Harm", limiter = "Lim", range = "Rng", lookahead = "LkAhd",
  ["look-ahead"] = "LkAhd", bypass = "Byp", polarity = "Pol",
  channel = "Ch", parameter = "Par", damping = "Damp", diffusion = "Diff",
  density = "Dens", reflections = "Refl", speed = "Spd", emphasis = "Emph",
  ceiling = "Ceil", stereo = "St", frequencies = "Freqs",
}

-- Words that can go when there's something else left to say it.
U.FILLER = { control = true, amount = true, parameter = true, param = true,
             knob = true, value = true, adjust = true }

local function recase(orig, short)
  if #orig > 1 and orig == orig:upper() then return short:upper() end
  if orig == orig:lower() then return short:lower() end
  return short
end

function U.abbreviate(text, fits)
  local s = U.trim(text)
  if s == "" or fits(s) then return s end

  -- 1. brackets
  local t = U.trim((s:gsub("%b()", ""):gsub("%b[]", ""):gsub("%s+", " ")))
  if t ~= "" then s = t end
  s = s:gsub("_", " ")
  if fits(s) then return s end

  -- 2. short forms
  s = s:gsub("%a[%a%-]*%a", function(w)
    local short = U.SHORT[w:lower()]
    return short and recase(w, short) or w
  end)
  if fits(s) then return s end

  -- 3. filler words, keeping at least one word
  local words = {}
  for w in s:gmatch("%S+") do words[#words + 1] = w end
  if #words > 1 then
    local kept = {}
    for _, w in ipairs(words) do
      local base = w:lower()
      local long
      for k, v in pairs(U.SHORT) do
        if v:lower() == base then long = k break end
      end
      if not (U.FILLER[base] or (long and U.FILLER[long])) then kept[#kept + 1] = w end
    end
    if #kept > 0 then s = table.concat(kept, " ") end
    if fits(s) then return s end
  end

  -- Closing the spaces up is tried here too, but only kept if that alone
  -- makes it fit: "Output Gain" reads better as "OutGain" than "Out Gan".
  local function closed(x)
    return (x:gsub(" +(%S)", function(c) return c:upper() end))
  end
  if s:find(" ") and fits(closed(s)) then return closed(s) end

  -- 4. vowels, right to left, never a word's first letter
  local i = #s
  while i > 1 do
    local c, prev = s:sub(i, i), s:sub(i - 1, i - 1)
    if c:match("[aeiou]") and prev:match("%a") then
      s = s:sub(1, i - 1) .. s:sub(i + 1)
      if fits(s) then return s end
    end
    i = i - 1
  end

  -- 5. doubled letters
  i = #s
  while i > 1 do
    local c = s:sub(i, i)
    if c:match("%l") and c == s:sub(i - 1, i - 1) then
      s = s:sub(1, i - 1) .. s:sub(i + 1)
      if fits(s) then return s end
    end
    i = i - 1
  end

  -- 6. spaces, right to left
  while true do
    local a = s:find(" [^ ]*$")
    if not a then break end
    s = s:sub(1, a - 1) .. s:sub(a + 1, a + 1):upper() .. s:sub(a + 2)
    if fits(s) then return s end
  end

  -- 7. cut
  local n = #s
  while n > 1 do
    n = n - 1
    local c = s:sub(1, n) .. "."
    if fits(c) then return c end
  end
  return s:sub(1, 1)
end

-- "VST3: DF-SMACK (Dawesome)" -> "DF-SMACK"
-- "VST: ReaComp (Cockos)"     -> "ReaComp"
-- "JS: Volume/Pan Smoother"   -> "Volume/Pan Smoother"
-- The leading format tag and the trailing "(Vendor)" tag are both
-- conventions REAPER bakes onto every FX display name. Stripping them is
-- what lets one saved layout apply to the same plugin regardless of which
-- format wrapper happens to be loaded.
function U.clean_fx_name(raw)
  if not raw or raw == "" then return "" end
  local s = raw
  s = s:gsub("^%s*[%u%d]+i?:%s*", "")          -- VST:, VST3:, JS:, CLAP:, AU:, VSTi:
  -- Up to three trailing groups: a channel suffix, a vendor, and the
  -- occasional variant tag -- "BM-COZY (UJAM) (32 out)" is all three.
  for _ = 1, 3 do
    local stripped = s:gsub("%s*%([^()]+%)%s*$", "")
    if stripped == s then break end
    s = stripped
  end
  return U.trim(s)
end

-- What to call an FX instance on screen: its REAPER instance name if it
-- was renamed in the chain (TS_CV_FXTree's `alias`), else the plugin's.
function U.fx_label(fx)
  if fx and fx.alias and fx.alias ~= "" then return fx.alias end
  -- ChannelView's own TS_CV Trimmer is just "Trimmer" here
  if fx and fx.name and fx.name:find("TS_CV Trimmer", 1, true) then return "Trimmer" end
  return U.clean_fx_name(fx and fx.name)
end

-- "VST3: Saturn 2 (FabFilter)" -> "VST3". REAPER prefixes every FX name
-- with its format, and instruments carry an "i" (VSTi, VST3i, CLAPi),
-- which is worth keeping -- it's the difference between the effect and
-- the instrument build of the same plugin.
function U.fx_format(name)
  local f = (name or ""):match("^%s*(%a[%w]*)%s*:")
  return f
end

-- Whether plugin `fx` is an instrument (VSTi, VST3i, CLAPi, AUi...): by
-- its format, from its own name when it's been renamed. Kept per GUID.
local inst_cache = {}
function U.is_instrument(track, fx)
  local g = fx and fx.guid
  if g and inst_cache[g] ~= nil then return inst_cache[g] end
  local f = U.fx_format(fx and fx.name)
  if not f and track and fx and fx.addr and reaper.TrackFX_GetNamedConfigParm then
    local ok, orig = reaper.TrackFX_GetNamedConfigParm(track, fx.addr, "original_name")
    if ok then f = U.fx_format(orig) end
  end
  local yes = f ~= nil and #f > 1 and f:sub(-1) == "i" or false
  if g then inst_cache[g] = yes end
  return yes
end

-- "VST3: Saturn 2 (FabFilter)" -> "FabFilter".
--
-- REAPER bakes the vendor on as a trailing parenthetical, the same
-- convention its own Add-FX browser's DEVELOPER tab uses -- but for
-- multi-output instruments it appends a CHANNEL-CONFIG suffix AFTER that:
--
--     BM-COZY (UJAM) (32 out)
--     Komplete Kontrol (Native Instruments) (32 out)
--     Channel Mixer (4->8ch)
--
-- so "the last parenthetical" is wrong often enough to fill a developer
-- list with "32 out" and "4->8ch". Walk the trailing groups right to left
-- instead, skipping anything that reads as a channel or I/O descriptor,
-- and take the first real one. A name whose only trailing group is a
-- descriptor has no vendor at all, which is the honest answer.
local CHANNEL_DESC = {
  "^%d+%s*outs?$",          -- 32 out
  "^%d+%s*ins?$",           -- 4 in
  "^%d+%s*ch$",             -- 32ch
  "^%d+%s*ch%s*outs?$",
  "^%d+%s*%->%s*%d+%s*ch$", -- 4->8ch
  "^%d+%s*%->%s*%d+$",      -- 3->5
  "^%d+%.%d+$",             -- 5.1, 7.1
  "^%d+%s*x%s*%d+$",        -- 2x2
  "^mono$",
  "^stereo$",
  "^m/s$",
  "^mid/side$",
}

local function is_channel_desc(text)
  local t = text:lower():gsub("^%s+", ""):gsub("%s+$", "")
  for _, pat in ipairs(CHANNEL_DESC) do
    if t:match(pat) then return true end
  end
  return false
end

function U.fx_vendor(name)
  local s = name or ""
  for _ = 1, 4 do          -- no real name stacks more groups than this
    local head, group = s:match("^(.*)%(([^()]+)%)%s*$")
    if not group then return nil end
    if not is_channel_desc(group) then return U.trim(group) end
    s = head
  end
  return nil
end

-- The key a layout is filed under. Global per-plugin, so every instance
-- of the same plugin shares one layout by design.
function U.plugin_key(raw_name)
  local k = U.clean_fx_name(raw_name)
  if k == "" then k = U.trim(raw_name) end
  -- INI section names can't contain these.
  return (k:gsub("[%[%]\r\n]", ""))
end

-- ---------------------------------------------------------------------
-- INI (own parser: no SWS dependency, and the files stay hand-editable)
-- ---------------------------------------------------------------------

-- Returns { [section] = { [key] = value } }, plus an ordered list of
-- section names so a rewrite keeps the file's existing order.
-- Base64, for pictures carried in a text file.
do
  local A = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local D = {}
  for i = 1, 64 do D[A:byte(i)] = i - 1 end
  -- every pair of characters, by the 12 bits they stand for
  local P = {}
  for i = 0, 4095 do P[i] = A:sub((i >> 6) + 1, (i >> 6) + 1) .. A:sub((i & 63) + 1, (i & 63) + 1) end
  -- A picture can run to tens of megabytes: done a few kilobytes at a
  -- time, so nothing holds a string for every few bytes.
  local CH = 3 * 1024
  function U.b64e(s)
    local n = #s
    local full = n - n % 3
    local out = {}
    for i0 = 1, full, CH do
      local q = { s:byte(i0, math.min(full, i0 + CH - 1)) }
      local t, k = {}, 0
      for j = 1, #q, 3 do
        local v = (q[j] << 16) | (q[j + 1] << 8) | q[j + 2]
        t[k + 1], t[k + 2] = P[v >> 12], P[v & 4095]
        k = k + 2
      end
      out[#out + 1] = table.concat(t)
    end
    local r = n - full
    if r > 0 then
      local a, b = s:byte(full + 1, n)
      local v = (a << 16) | ((b or 0) << 8)
      out[#out + 1] = P[v >> 12] .. (b and A:sub(((v >> 6) & 63) + 1, ((v >> 6) & 63) + 1) or "=") .. "="
    end
    return table.concat(out)
  end
  function U.b64d(s)
    s = s:gsub("[^%w%+/]", "")
    local n = #s
    local out = {}
    for i0 = 1, n, 4096 do
      local q = { s:byte(i0, math.min(n, i0 + 4095)) }
      local o, k, m, j = {}, 0, #q, 1
      while j + 3 <= m do
        local v = (D[q[j]] << 18) | (D[q[j + 1]] << 12) | (D[q[j + 2]] << 6) | D[q[j + 3]]
        o[k + 1], o[k + 2], o[k + 3] = v >> 16, (v >> 8) & 255, v & 255
        k, j = k + 3, j + 4
      end
      -- the end: two characters are a byte, three are two
      if m - j + 1 >= 2 then
        local v = (D[q[j]] << 18) | (D[q[j + 1]] << 12) | ((q[j + 2] and D[q[j + 2]] or 0) << 6)
        o[k + 1] = v >> 16; k = k + 1
        if q[j + 2] then o[k + 1] = (v >> 8) & 255; k = k + 1 end
      end
      out[#out + 1] = string.char(table.unpack(o, 1, k))
    end
    return table.concat(out)
  end
end

function U.read_ini(path)
  local data, order = {}, {}
  local f = io.open(path, "r")
  if not f then return data, order end
  local cur = nil
  for line in f:lines() do
    line = line:gsub("\r$", "")
    local sect = line:match("^%s*%[(.-)%]%s*$")
    if sect then
      cur = sect
      if not data[cur] then data[cur] = {}; order[#order + 1] = cur end
    elseif cur then
      local k, v = line:match("^([^=;#][^=]-)%s*=%s*(.*)$")
      if k then data[cur][U.trim(k)] = v end
    end
  end
  f:close()
  return data, order
end

function U.write_ini(path, data, order, header)
  local f, err = io.open(path, "w")
  if not f then return false, err end
  if header then f:write(header, "\n") end

  local seen, names = {}, {}
  for _, s in ipairs(order or {}) do
    if data[s] and not seen[s] then seen[s] = true; names[#names + 1] = s end
  end
  local rest = {}
  for s in pairs(data) do if not seen[s] then rest[#rest + 1] = s end end
  table.sort(rest, function(a, b) return a:lower() < b:lower() end)
  for _, s in ipairs(rest) do names[#names + 1] = s end

  for _, s in ipairs(names) do
    f:write("[", s, "]\n")
    -- numeric-suffixed keys (Ctl0, Ctl1, ...) must come out in order
    local keys = {}
    for k in pairs(data[s]) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
      local pa, na = a:match("^(%a+)(%d+)$")
      local pb, nb = b:match("^(%a+)(%d+)$")
      if pa and pb and pa == pb then return tonumber(na) < tonumber(nb) end
      return a < b
    end)
    for _, k in ipairs(keys) do f:write(k, "=", tostring(data[s][k]), "\n") end
    f:write("\n")
  end
  f:close()
  return true
end

-- ---------------------------------------------------------------------
-- FX parameters
-- ---------------------------------------------------------------------

-- REAPER appends its own Wet / Bypass / Delta params to the end of every
-- FX's parameter list. They're real, addressable params (and worth
-- assigning deliberately), but they shouldn't crowd out the plugin's own
-- controls in an auto-generated default layout. Returns the count of the
-- plugin's OWN params, i.e. the index where REAPER's begin.
local BUILTIN_TAIL = { ["wet"] = true, ["bypass"] = true, ["delta"] = true }

function U.own_param_count(track, addr)
  local n = reaper.TrackFX_GetNumParams(track, addr)
  local cut = n
  for i = n - 1, math.max(0, n - 3), -1 do
    local _, nm = reaper.TrackFX_GetParamName(track, addr, i, "")
    if nm and BUILTIN_TAIL[nm:lower()] then cut = i else break end
  end
  return cut, n
end

-- {retval, step, smallstep, largestep, istoggle} -> a control type guess.
function U.guess_control_type(track, addr, param)
  local ok, _, _, _, istoggle = reaper.TrackFX_GetParameterStepSizes(track, addr, param)
  if ok and istoggle then return "toggle" end
  -- TrackFX_GetParamEx returns the VALUE first, then min/max/mid --
  -- there is no leading boolean, unlike most TrackFX_Get* calls.
  local _, minv, maxv = reaper.TrackFX_GetParamEx(track, addr, param)
  if minv and maxv and (maxv - minv) > 0 then
    local steps = select(2, reaper.TrackFX_GetParameterStepSizes(track, addr, param))
    if ok and steps and steps > 0 then
      local n = (maxv - minv) / steps
      if n >= 1 and n <= 24 then return "combo" end
    end
  end
  return "knob"
end

-- True when a param reads naturally as centred-at-zero, so the knob's
-- fill should grow out from 12 o'clock rather than from the minimum.
function U.guess_bipolar(name, track, addr, param)
  local n = (name or ""):lower()
  if n:find("pan") or n:find("balance") or n:find("trim") or n:find("tilt")
     or n:find("width") then
    return true
  end
  local _, minv, maxv = reaper.TrackFX_GetParamEx(track, addr, param)
  if minv and maxv and minv < 0 and maxv > 0 and math.abs(minv + maxv) < 1e-6 then
    return true
  end
  return false
end

-- ---------------------------------------------------------------------
-- your own range for a parameter (TS_CV_Mappings Range<p>): what it reads
-- as when the plugin won't say (Acustica's, which give the host only
-- their own internal numbers). { lo, hi, unit, curve }: curve "lin",
-- "log" (lo and hi the same sign, neither 0) or "sq" (squared: times).
-- ---------------------------------------------------------------------
U.RANGE_UNITS = { "", "Hz", "kHz", "ms", "s", "dB", "%", ":1", "dB/oct" }
U.RANGE_CURVES = { "lin", "log", "sq" }
-- The ranges in force while one plugin's panel (or values) is worked out:
-- param -> range. Set round each plugin by its drawer (U.with_ranges).
U.ranges_now = nil
function U.with_ranges(r)
  local was = U.ranges_now
  U.ranges_now = (r and next(r)) and r or nil
  return was
end
function U.range_of(p) return U.ranges_now and p and U.ranges_now[p] or nil end
local function range_log(r) return r.curve == "log" and r.lo and r.hi and r.lo * r.hi > 0 end
function U.range_value(r, n)
  n = math.max(0, math.min(1, n or 0))
  local lo, hi = r.lo or 0, r.hi or 1
  if range_log(r) then return lo * (hi / lo) ^ n end
  if r.curve == "sq" then return lo + (hi - lo) * n * n end
  return lo + (hi - lo) * n
end
function U.range_norm(r, v)
  local lo, hi = r.lo or 0, r.hi or 1
  if hi == lo then return 0 end
  local n
  if range_log(r) then
    if v * lo <= 0 then return 0 end
    n = math.log(v / lo) / math.log(hi / lo)
  elseif r.curve == "sq" then
    local f = (v - lo) / (hi - lo)
    n = (f > 0) and math.sqrt(f) or 0
  else
    n = (v - lo) / (hi - lo)
  end
  return math.max(0, math.min(1, n))
end
-- a number as the unit wants it shown
function U.range_say(r, v)
  local unit = r.unit or ""
  local function num(x)
    local a = math.abs(x)
    if a >= 100 then return ("%.0f"):format(x) elseif a >= 10 then return ("%.1f"):format(x) end
    return ("%.2f"):format(x)
  end
  if unit == "Hz" then
    if math.abs(v) >= 1000 then return num(v / 1000) .. " kHz" end
    return num(v) .. " Hz"
  end
  if unit == "ms" then
    if math.abs(v) >= 1000 then return num(v / 1000) .. " s" end
    return num(v) .. " ms"
  end
  if unit == "dB" then return ("%.1f dB"):format(v) end
  if unit == "%" then return ("%.0f %%"):format(v) end
  if unit == ":1" then return ("%.1f:1"):format(v) end
  if unit == "" then return num(v) end
  return num(v) .. " " .. unit
end
function U.range_text(r, n) return U.range_say(r, U.range_value(r, n)) end
-- What a unit is in its family's own (ms and s in ms, Hz and kHz in Hz)
local UNIT_SCALE = { ms = { "t", 1 }, s = { "t", 1000 }, Hz = { "f", 1 }, kHz = { "f", 1000 } }
-- A number and its unit at the start of a readout ("2000.0 ms"), or nil
local function num_unit(t)
  local n, u = U.trim(t or ""):match("^([%+%-]?%d*%.?%d+)%s*(%a*)$")
  return tonumber(n), u
end

-- A unit only (Range<p>=||Hz|): the plugin's own text, a bare number in it
-- read in that unit ("20000" as 20.0 kHz), and one with a unit of the
-- same kind put in it ("2000.0 ms" as 2.00 s); anything else as it is.
function U.unit_say(r, s)
  local v, u = num_unit(s)
  if not v then return s end
  if u ~= "" and u ~= (r.unit or "") then
    local from, to = UNIT_SCALE[u], UNIT_SCALE[r.unit or ""]
    if not (from and to and from[1] == to[1]) then return s end
    v = v * from[2] / to[2]
  end
  return U.range_say(r, v)
end

-- Adaptive units (Options ▸ Behaviour, U.ADAPTIVE): a readout of 1000 ms
-- or more in seconds, of 1000 Hz or more in kHz; anything else as it is.
U.ADAPTIVE = false
function U.adaptive(s)
  if not U.ADAPTIVE or type(s) ~= "string" then return s end
  local v, u = num_unit(s)
  if v and (u == "ms" or u == "Hz") and math.abs(v) >= 1000 then return U.range_say({ unit = u }, v) end
  return s
end

-- A gain knob measured at points { {position, dB}, ... } (TS_CV_Mappings
-- GainLaw<p>): its dB at position n, along them (beyond them, the end's).
function U.gainlaw_at(pts, n)
  if not pts or #pts < 2 then return nil end
  if n <= pts[1][1] then return pts[1][2] end
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    if n <= b[1] then
      local f = (b[1] > a[1]) and (n - a[1]) / (b[1] - a[1]) or 0
      return a[2] + (b[2] - a[2]) * f
    end
  end
  return pts[#pts][2]
end

-- A range whose ends are the plugin's own numbers (what it says at both
-- ends, a unit or not) only labels them: the plugin's number is the
-- value, however its scale runs between. Kept by plugin, parameter and ends.
local own_ends = {}
local function bare(s)
  s = U.trim(s or "")
  return s:match("^[%+%-]?%d*%.?%d+$") and tonumber(s) or nil
end
function U.range_is_own(track, addr, param, rg)
  if not (reaper.TrackFX_FormatParamValueNormalized and rg.lo and rg.hi) then return false end
  local k = tostring(reaper.TrackFX_GetFXGUID(track, addr)) .. ":" .. param .. ":" .. rg.lo .. ":" .. rg.hi
  local e = own_ends[k]
  if e == nil then
    local _, a = U.format_norm(track, addr, param, 0, "")
    local _, b = U.format_norm(track, addr, param, 1, "")
    local lead = function(t) return tonumber(U.trim(t or ""):match("^([%+%-]?%d*%.?%d+)")) end
    local va, vb = lead(a), lead(b)
    local tol = math.abs(rg.hi - rg.lo) * 0.005 + 1e-9
    e = (va and vb and math.abs(va - rg.lo) <= tol and math.abs(vb - rg.hi) <= tol) and true or false
    own_ends[k] = e
  end
  return e
end

-- A plugin's value text with a run of decimals it doesn't mean (C's %f:
-- "24.000000", "1.300000"): trailing zeros off, and no more decimals than
-- the number's size needs (three under 10, two under 100, one above). Text
-- with three decimals or fewer is the plugin's choice and stays.
function U.tidy_num(s)
  if type(s) ~= "string" then return s end
  local pre, num, post = s:match("^(%s*[%+%-]?)(%d+%.%d%d%d%d+)(.*)$")
  if not num then return s end
  local v = tonumber(num)
  local dec = (v >= 100) and 1 or (v >= 10) and 2 or 3
  local t = string.format("%." .. dec .. "f", v):gsub("0+$", ""):gsub("%.$", "")
  if t == "0" then pre = pre:gsub("[%+%-]", "") end
  return pre .. t .. post
end

function U.fmt_value(track, addr, param)
  local rg = U.range_of(param)
  if rg and rg.only then
    local ok, s = reaper.TrackFX_GetFormattedParamValue(track, addr, param, "")
    if ok and s and s ~= "" then return U.unit_say(rg, U.tidy_num(s)) end
    rg = nil
  end
  if rg then
    if U.range_is_own(track, addr, param, rg) then
      local _, s = reaper.TrackFX_GetFormattedParamValue(track, addr, param, "")
      local v = bare(s)
      if v then return U.range_say(rg, v) end
    end
    return U.range_text(rg, reaper.TrackFX_GetParamNormalized(track, addr, param) or 0)
  end
  local ok, s = reaper.TrackFX_GetFormattedParamValue(track, addr, param, "")
  if ok and s and s ~= "" then return U.adaptive(U.tidy_num(s)) end
  local v = reaper.TrackFX_GetParamNormalized(track, addr, param)
  return string.format("%.2f", v or 0)
end

-- What parameter p would read at n (TrackFX_FormatParamValueNormalized),
-- less its own name when the plugin adds it there and not to what it
-- shows ("1000.0 Freq" for Freq0, shown as "1000.0": ZL's).
function U.drop_own_name(s, name, shown)
  local base = ((name or ""):gsub("^%s+", ""):gsub("%s*%d+$", ""))
  if #base < 2 then return s end
  local tail = (" " .. base):lower()
  local function ends(x) return #x > #tail and x:sub(-#tail):lower() == tail end
  if ends(s) and not ends(shown or "") then return (s:sub(1, -#tail - 1):gsub("%s+$", "")) end
  return s
end
-- A bare number's unit by the parameter's name ("Freq0" in Hz, "Threshold
-- (dB)" or "Output Gain" in dB, "Attack" in ms), or nil. For plugins
-- that give no units at all (ZL's). `lo`, `hi`: what it reads at its ends
-- (a gain or threshold in dB goes below 0, a frequency or time doesn't).
function U.unit_by_name(name, lo, hi)
  local nm = " " .. (name or ""):lower():gsub("[_%-]", " ") .. " "
  local said = nm:match("[%(%[]%s*(%a+)%s*[%)%]]")
  if said == "db" then return "dB" elseif said == "hz" then return "Hz" elseif said == "ms" then return "ms" end
  lo, hi = math.min(lo or 0, hi or 0), math.max(lo or 0, hi or 0)
  if (nm:match("%f[%a]freq") or nm:match("%f[%a]cutoff%f[%A]")) and lo > 0 then return "Hz" end
  if (nm:match("%f[%a]gain%f[%A]") or nm:match("%f[%a]thresh") or nm:match("%f[%a]ceiling%f[%A]"))
     and not nm:match("scale") and not nm:match("%f[%a]auto%f[%A]") and lo < 0 then return "dB" end
  if (nm:match("%f[%a]attack%f[%A]") or nm:match("%f[%a]release%f[%A]") or nm:match("lookahead"))
     and lo >= 0 and hi > 0 then return "ms" end
  return nil
end

-- (per instance and parameter: its name's unit, or false)
local named_unit = {}
local function unit_of_param(track, addr, p, name)
  local g = reaper.TrackFX_GetFXGUID and reaper.TrackFX_GetFXGUID(track, addr)
  local k = tostring(g or addr) .. ":" .. p
  local u = named_unit[k]
  if u == nil then
    local function at(n)
      local _, t = reaper.TrackFX_FormatParamValueNormalized(track, addr, p, n, "")
      return tonumber((t or ""):match("^%s*([%-%+]?%d*%.?%d+)"))
    end
    local lo, hi = at(0), at(1)
    u = (lo and hi) and U.unit_by_name(name, lo, hi) or false
    named_unit[k] = u
  end
  return u or nil
end
function U.format_norm(track, addr, p, n, buf)
  local ok, s = reaper.TrackFX_FormatParamValueNormalized(track, addr, p, n, buf or "")
  if ok and s and s ~= "" and reaper.TrackFX_GetParamName and reaper.TrackFX_GetFormattedParamValue then
    local _, name = reaper.TrackFX_GetParamName(track, addr, p, "")
    local _, shown = reaper.TrackFX_GetFormattedParamValue(track, addr, p, "")
    s = U.drop_own_name(s, name, shown)
    -- a bare number, where what it shows is bare too: in its name's unit
    if s:match("^%s*[%-%+]?%d*%.?%d+%s*$") and (shown or ""):match("^%s*[%-%+]?%d*%.?%d+%s*$") then
      local u = unit_of_param(track, addr, p, name)
      if u then s = s:gsub("%s+$", "") .. " " .. u end
    end
  end
  return ok, s
end

-- REAPER's "default" for a param isn't exposed; GetParamEx's midval is the
-- closest thing the API offers and is the plugin's own centre/detent for
-- most plugins.
function U.param_mid_norm(track, addr, param)
  local _, minv, maxv, midv = reaper.TrackFX_GetParamEx(track, addr, param)
  if minv and maxv and midv and maxv > minv then
    return math.max(0, math.min(1, (midv - minv) / (maxv - minv)))
  end
  return 0.5
end

-- Where a double-click puts a parameter: where it reads 0 when its range
-- runs from below 0 to above it (a gain of -136..+30 dB to 0 dB), else
-- U.param_mid_norm. Read off the plugin's own text first -- the 0 that
-- matters is the plugin's -- and only for one that doesn't say, off your
-- range for it (Values ▸ Custom range). Kept for the session per instance,
-- parameter and range.
local zero_at = {}
-- (a plugin whose parameters have become other ones: Console 1's modules)
function U.forget_defaults() zero_at = {} end
local function zero_norm(track, addr, param)
  local UN = require("TS_CV_Units")
  local fmt = UN.formatter(track, addr, param)
  local v0, v1 = UN.at(fmt, 0), UN.at(fmt, 1)
  if not (v0 or v1) then return nil end     -- (can't be read just now)
  if v0 and v1 and math.min(v0, v1) < 0 and math.max(v0, v1) > 0 then
    local n, v = UN.find_norm(fmt, 0)
    -- (near enough 0 to read as it: a stepped range may have no 0)
    local function fin(x) return (x > -math.huge and x < math.huge) and x or 0 end
    local span = math.abs(fin(v1) - fin(v0))
    if n and v and math.abs(v) <= math.max(0.05, span * 0.002) then return n end
  end
  return false
end
function U.param_default(track, addr, param)
  -- (Console 1's modules know their own)
  local sl = package.loaded.TS_CV_Slots
  local d = sl and sl.default and sl.default(track, addr, param)
  if d then return d end
  local g = reaper.TrackFX_GetFXGUID and reaper.TrackFX_GetFXGUID(track, addr)
  local rg = U.range_of(param)
  local custom = rg and not rg.only
  local k = tostring(g or addr) .. ":" .. tostring(param)
    .. (custom and (":" .. tostring(rg.lo) .. "," .. tostring(rg.hi) .. "," .. tostring(rg.curve)) or "")
  local z = zero_at[k]
  if z == nil then
    -- the plugin's own
    local was = U.with_ranges(nil)
    local ok, own = pcall(zero_norm, track, addr, param)
    U.with_ranges(was)
    own = ok and own or nil
    z = own
    -- a plugin that doesn't say: your range
    if not z and custom then z = zero_norm(track, addr, param) end
    -- (a plugin that can't be read just now: asked again next time)
    if z ~= nil then zero_at[k] = z end
  end
  return z or U.param_mid_norm(track, addr, param)
end

-- ---------------------------------------------------------------------
-- gain, dB, and the fader taper
-- ---------------------------------------------------------------------
-- REAPER's Lua API does not expose VAL2DB / DB2VAL / DB2SLIDER /
-- SLIDER2DB -- they are not there to call, so every conversion here is
-- our own.

U.MIN_DB = -72        -- below this a fader reads as silence

function U.val2db(v)
  if not v or v <= 0 then return -math.huge end
  return 20 * math.log(v, 10)
end

-- Tracks a solo silences, as REAPER's own meters show them: while any
-- track is soloed, a track is heard if it's soloed (or solo-defeated),
-- inside a soloed folder, a folder holding a soloed track, or fed by a
-- send from a heard one; the rest are silent. Track_GetPeakInfo keeps
-- reading them. Worked out a few times a second, for every track at once.
local solo_cache = { at = -1 }
function U.solo_silenced(track)
  local now = reaper.time_precise()
  if now - solo_cache.at > 0.1 then
    solo_cache.at = now
    solo_cache.silent = nil
    if reaper.AnyTrackSolo(0) then
      local n = reaper.CountTracks(0)
      local heard, list = {}, {}
      for i = 0, n - 1 do
        local tr = reaper.GetTrack(0, i)
        list[#list + 1] = tr
        if (reaper.GetMediaTrackInfo_Value(tr, "I_SOLO") or 0) > 0
           or (reaper.GetMediaTrackInfo_Value(tr, "B_SOLO_DEFEAT") or 0) > 0 then
          heard[tr] = true
        end
      end
      -- a soloed folder's tracks, and the folders above a soloed track
      for _, tr in ipairs(list) do
        if heard[tr] then
          local p = reaper.GetParentTrack(tr)
          while p do heard[p] = true; p = reaper.GetParentTrack(p) end
        else
          local p = reaper.GetParentTrack(tr)
          while p do
            if (reaper.GetMediaTrackInfo_Value(p, "I_SOLO") or 0) > 0 then heard[tr] = true; break end
            p = reaper.GetParentTrack(p)
          end
        end
      end
      -- what a heard track sends to (and on, a few hops)
      for _ = 1, 4 do
        local more = false
        for _, tr in ipairs(list) do
          if heard[tr] then
            for k = 0, reaper.GetTrackNumSends(tr, 0) - 1 do
              local d = reaper.GetTrackSendInfo_Value(tr, 0, k, "P_DESTTRACK")
              if d and not heard[d] and (reaper.GetTrackSendInfo_Value(tr, 0, k, "B_MUTE") or 0) < 0.5 then
                heard[d] = true; more = true
                local p = reaper.GetParentTrack(d)
                while p do heard[p] = true; p = reaper.GetParentTrack(p) end
              end
            end
          end
        end
        if not more then break end
      end
      solo_cache.silent = {}
      for _, tr in ipairs(list) do if not heard[tr] then solo_cache.silent[tr] = true end end
    end
  end
  return solo_cache.silent ~= nil and solo_cache.silent[track] == true
end

-- A track's meter reading on one channel (0-based), linear: REAPER's
-- peak, or nothing on a track a solo silences. Read at frame rate, REAPER's
-- figure on a steady tone isn't steady (it drops 6 dB for a frame or
-- several, where REAPER's own meter doesn't), so it's held as a meter
-- holds: up at once, kept U.PEAK_HOLD seconds, then down U.PEAK_FALL dB a
-- second.
U.PEAK_HOLD, U.PEAK_FALL = 0.25, 20
local tpeak = {}
function U.track_peak(track, ch)
  local k = tostring(track) .. ":" .. tostring(ch)
  if U.solo_silenced(track) then tpeak[k] = nil; return 0 end
  local v = reaper.Track_GetPeakInfo(track, ch) or 0
  local now = reaper.time_precise()
  local h = tpeak[k]
  if not h or v >= h.v or now < h.t then tpeak[k] = { v = v, t = now }; return v end
  if now - h.t <= U.PEAK_HOLD then return h.v end
  local fallen = (h.v > 0) and h.v * 10 ^ (-U.PEAK_FALL * (now - h.t - U.PEAK_HOLD) / 20) or 0
  if v >= fallen then tpeak[k] = { v = v, t = now }; return v end
  h.v, h.t = fallen, now - U.PEAK_HOLD
  return fallen
end

function U.db2val(db)
  if not db or db <= U.MIN_DB then return 0 end
  return 10 ^ (db / 20)
end

-- A fader position of 0..1 to dB and back.
--
-- With no API taper available this is ours: unity at about 72% of travel
-- and a curve below it, so half travel lands near -14 dB rather than the
-- -36 a linear-in-dB fader would give. Linear-in-dB spends far too much of
-- its length on levels nobody mixes at.
--
-- This is a console-shaped curve, not a measurement of REAPER's own -- the
-- API doesn't expose that, so it can't be matched exactly. Adjust
-- U.UNITY_POS and U.CURVE if you want it to feel different.
-- Tunable: UNITY_POS is where 0 dB sits on the travel, CURVE shapes the
-- length below it. CURVE 1.38 puts half travel near -14 dB, which is
-- about where a console fader lands. Raising it pushes the quiet end
-- further down the throw, lowering it spreads the loud end out.
U.UNITY_POS = 0.72
U.MAX_DB    = 12
U.CURVE     = 1.38

function U.fader_to_db(p)
  p = math.max(0, math.min(1, p or 0))
  if p <= 0 then return -math.huge end
  if p >= U.UNITY_POS then
    return U.MAX_DB * (p - U.UNITY_POS) / (1 - U.UNITY_POS)
  end
  return U.MIN_DB * (1 - p / U.UNITY_POS) ^ U.CURVE
end

function U.db_to_fader(db)
  if not db or db == -math.huge or db <= U.MIN_DB then return 0 end
  if db >= 0 then
    return math.min(1, U.UNITY_POS + (1 - U.UNITY_POS) * (db / U.MAX_DB))
  end
  return U.UNITY_POS * (1 - (db / U.MIN_DB) ^ (1 / U.CURVE))
end

function U.vol_to_fader(v) return U.db_to_fader(U.val2db(v)) end
function U.fader_to_vol(p) return U.db2val(U.fader_to_db(p)) end

-- "+1.4", "-12.0", "-inf" -- the readout under a fader, send or meter.
--
-- db_str takes a figure that is ALREADY in dB (a meter reading, say), so
-- it doesn't have to be pushed back through db2val just to be printed;
-- db_text takes a VOLUME and converts.
function U.db_str(db)
  if not db or db <= U.MIN_DB then return "-inf" end
  return string.format("%+.1f", db)
end

function U.db_text(v)
  local db = U.val2db(v)
  if db <= U.MIN_DB then return "-inf" end
  return string.format("%+.1f", db)
end

-- ---------------------------------------------------------------------
-- colour
-- ---------------------------------------------------------------------

-- Black or white, whichever can actually be read on this background.
--
-- A mixer strip's header IS the track's colour, and the track's colour is
-- whatever the user picked -- pale yellow one row, near-black the next.
-- Rec. 709 luma rather than a plain average: the eye is far more
-- sensitive to green than to blue, so averaging calls a saturated blue
-- "light" and puts black text on it.
function U.contrast_text(col)
  if not col then return 0xffffffff end
  local r = ((col >> 24) & 0xff) / 255
  local g = ((col >> 16) & 0xff) / 255
  local b = ((col >> 8)  & 0xff) / 255
  local luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
  return (luma > 0.55) and 0x121418ff or 0xf2f4f8ff
end

-- REAPER native colour -> ImGui 0xRRGGBBAA, or nil when unset.
function U.native_to_imgui(native, alpha)
  if not native or native == 0 then return nil end
  local r, g, b = reaper.ColorFromNative(native)
  return (r << 24) | (g << 16) | (b << 8) | (alpha or 0xff)
end

-- A track's custom colour, or nil when it has none. I_CUSTOMCOLOR carries
-- a 0x1000000 flag meaning "a colour was actually set"; without it the
-- low bits are stale and must not be used.
function U.track_colour(track, alpha)
  local v = reaper.GetMediaTrackInfo_Value(track, "I_CUSTOMCOLOR")
  if not v or v == 0 then return nil end
  v = math.floor(v)
  if (v & 0x1000000) == 0 then return nil end
  return U.native_to_imgui(v & 0xffffff, alpha)
end

function U.with_alpha(col, a)
  return (col & 0xffffff00) | (a & 0xff)
end

-- Perceptual-ish luminance, for picking readable text over a track colour.
function U.is_light(col)
  local r = (col >> 24) & 0xff
  local g = (col >> 16) & 0xff
  local b = (col >> 8) & 0xff
  return (0.299 * r + 0.587 * g + 0.114 * b) > 140
end

-- `col` laid over `under` at strength `amt` (0..1): the tint a strip gets
-- from its track colour. Both 0xRRGGBBAA; the result keeps under's alpha.
function U.tint(under, col, amt)
  amt = math.max(0, math.min(1, amt or 0))
  if amt <= 0 or not col then return under end
  local function ch(sh)
    local u, c = (under >> sh) & 0xff, (col >> sh) & 0xff
    return math.floor(u + (c - u) * amt + 0.5)
  end
  return (ch(24) << 24) | (ch(16) << 16) | (ch(8) << 8) | (under & 0xff)
end

-- The same, kept readable for light ink: a pale track colour at a high
-- strength would wash the strip's readouts out, so the strength is held
-- back to where the result is still a dark surface (U.is_light's own
-- threshold). A dark colour tints at the full strength asked for.
local function lum(col)
  return 0.299 * ((col >> 24) & 0xff) + 0.587 * ((col >> 16) & 0xff) + 0.114 * ((col >> 8) & 0xff)
end
U.lum = lum
function U.tint_readable(under, col, amt)
  amt = math.max(0, math.min(1, amt or 0))
  if amt <= 0 or not col then return under end
  local lu, lc = lum(under), lum(col)
  if lc > 136 and lc > lu then
    amt = math.min(amt, (136 - lu) / (lc - lu))
  end
  return U.tint(under, col, amt)
end

-- Pull a colour towards white by `amt` (0..1). Alpha is left alone.
function U.lighten(col, amt)
  amt = math.max(0, math.min(1, amt or 0.5))
  local r = (col >> 24) & 0xff
  local g = (col >> 16) & 0xff
  local b = (col >>  8) & 0xff
  local a =  col        & 0xff
  r = math.floor(r + (255 - r) * amt + 0.5)
  g = math.floor(g + (255 - g) * amt + 0.5)
  b = math.floor(b + (255 - b) * amt + 0.5)
  return (r << 24) | (g << 16) | (b << 8) | a
end

-- Pull a colour towards black by `amt` (0..1). Alpha is left alone.
function U.darken(col, amt)
  amt = 1 - math.max(0, math.min(1, amt or 0.5))
  local r = math.floor(((col >> 24) & 0xff) * amt + 0.5)
  local g = math.floor(((col >> 16) & 0xff) * amt + 0.5)
  local b = math.floor(((col >>  8) & 0xff) * amt + 0.5)
  return (r << 24) | (g << 16) | (b << 8) | (col & 0xff)
end

-- What marks the selected strip. `mode` is C.SEL_OUTLINE.
--
-- In "track" mode the outline is a lightened version of the track's own
-- colour: the row then reads as a set of coloured channels with one of
-- them lit, rather than a set of coloured channels and a blue one. It
-- has to be lightened rather than used straight, or on the selected
-- strip -- where the fill is already that colour -- there would be
-- nothing to see.
--
-- The palette colours arrive as arguments because this file knows
-- nothing about the palette, and is the better for it.
function U.sel_colour(mode, track_col, accent)
  if mode == "track" and track_col then return U.lighten(track_col, 0.55) end
  return accent
end

-- ---------------------------------------------------------------------
-- numbered knob scales (Scale<n>)
-- ---------------------------------------------------------------------

-- Where a knob's scale is numbered, 0..1 along its sweep. A large knob
-- has room for seven of the plugin's values (eleven for 0-10, or every
-- step of a stepped control with up to eleven); a medium one, in its
-- narrow cell, for three -- the ends and the middle -- (six for 0-10, every
-- step up to five). Evenly spread, so a centred control gets its middle.
-- A probe's spectrum ({ n, lo, hi, db }) smoothed: across (`level` 1..3:
-- a twelfth, a sixth or a third of an octave, weighted to the middle, in
-- dB) and a little over time, eased from `key`'s last. Its own db when
-- `level` is 0 or nil. `floor`: the dB of a band with none.
local SMOOTH_OCT = { 1 / 12, 1 / 6, 1 / 3 }
local smoothed = {}
function U.smooth_spectrum(s, level, key, floor)
  local w = SMOOTH_OCT[level or 0]
  if not w or s.n < 3 then return s.db end
  floor = floor or -80
  local per = math.log(s.hi / s.lo, 2) / s.n          -- octaves a band
  local k = math.max(1, math.floor(w * 0.5 / per + 0.5))
  local out = {}
  for i = 1, s.n do
    local sum, tw = 0, 0
    for j = math.max(1, i - k), math.min(s.n, i + k) do
      local wt = 1 - math.abs(j - i) / (k + 1)
      sum, tw = sum + math.max(floor, s.db[j] or floor) * wt, tw + wt
    end
    out[i] = sum / tw
  end
  -- (most of the way to now each frame)
  local was = key and smoothed[key]
  if was and #was == s.n then
    for i = 1, s.n do out[i] = was[i] + (out[i] - was[i]) * 0.45 end
  end
  if key then smoothed[key] = out end
  return out
end

-- A min/max outline per pixel (lo[p], hi[p] for p = 0..n, nil where
-- nothing is) averaged over `r` pixels either side, in place.
function U.smooth_outline(lo, hi, n, r)
  if not r or r < 1 then return end
  local l2, h2 = {}, {}
  for p = 0, n do
    if lo[p] then
      local sl, sh, c = 0, 0, 0
      for q = math.max(0, p - r), math.min(n, p + r) do
        if lo[q] then sl, sh, c = sl + lo[q], sh + hi[q], c + 1 end
      end
      l2[p], h2[p] = sl / c, sh / c
    end
  end
  for p = 0, n do lo[p], hi[p] = l2[p], h2[p] end
end

function U.scale_marks(kind, size, n_steps)
  local large = size == "large" or size == "xl"
  local n
  if kind == "ten" then n = large and 11 or 6
  elseif n_steps and n_steps >= 2 and n_steps <= (large and 11 or 5) then n = n_steps
  else n = large and 7 or 3 end
  local out = {}
  for i = 0, n - 1 do out[#out + 1] = i / (n - 1) end
  return out
end

-- A plugin's value text cut down to fit round a knob: no unit, thousands
-- as k ("12000 Hz" -> 12k, "1.5 kHz" -> 1.5k), trailing zeros off
-- ("3.00" -> 3), infinity as inf.
function U.short_value(s)
  s = U.trim(tostring(s or ""))
  if s == "" then return "" end
  local low = s:lower()
  if low:find("inf") then return (low:find("^%-") and "-inf" or "inf") end
  local num, rest = s:match("^([%+%-]?%d*%.?%d+)%s*(.-)$")
  if not num then return (#s <= 5) and s or s:sub(1, 5) end
  local v = tonumber(num)
  local unit = rest:lower()
  if unit:match("^k") then v = v * 1000 end
  local function trim0(x)
    local t = string.format("%.2f", x):gsub("0+$", ""):gsub("%.$", "")
    if t == "-0" then t = "0" end
    return t
  end
  local out
  if math.abs(v) >= 1000 and (unit:find("hz") or unit:match("^k") or unit == "" or unit == "ms") then
    local kv = v / 1000
    out = (math.abs(kv) >= 10) and string.format("%d", math.floor(kv + 0.5)) or trim0(kv)
    out = out .. "k"
  else
    out = (math.abs(v) >= 100) and string.format("%d", math.floor(v + 0.5)) or trim0(v)
  end
  if num:sub(1, 1) == "+" and v > 0 then out = "+" .. out end
  return out
end

-- The numbers for a knob's scale at `marks`: 0-10, or what the plugin
-- calls each mark's value (without moving it -- REAPER formats a value
-- it isn't set to). When the plugin can't say, it falls back to 0-10.
function U.scale_labels(track, addr, param, kind, marks)
  local out = {}
  local rg = U.range_of(param)
  if kind == "values" and rg and not rg.only then
    for i, m in ipairs(marks) do out[i] = U.short_value(U.range_text(rg, m)) end
    return out
  end
  if kind == "values" and reaper.TrackFX_FormatParamValueNormalized then
    for i, m in ipairs(marks) do
      local ok, t = U.format_norm(track, addr, param, m, "")
      if not ok or not t or t == "" then out = nil break end
      out[i] = U.short_value(rg and U.unit_say(rg, t) or t)
    end
    if out then return out end
    out = {}
  end
  for i, m in ipairs(marks) do out[i] = tostring(math.floor(m * 10 + 0.5)) end
  return out
end

-- ---------------------------------------------------------------------
-- JSON, reading only: the web's action list (TS_CV_Drawers) and the
-- icon set (TS_CV_ActionIcons). nil for anything it can't read.
-- ---------------------------------------------------------------------

local function skip(s, i)
  local _, e = s:find("^[ \t\r\n]*", i)
  return e + 1
end

local decode_value
local function decode_string(s, i)
  local out, j = {}, i + 1
  while true do
    local c = s:sub(j, j)
    if c == "" then return nil, j end
    if c == '"' then return table.concat(out), j + 1 end
    if c == "\\" then
      local n = s:sub(j + 1, j + 1)
      local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
      if n == "u" then
        local cp = tonumber(s:sub(j + 2, j + 5), 16) or 63
        out[#out + 1] = utf8.char(cp)
        j = j + 6
      else
        out[#out + 1] = map[n] or n
        j = j + 2
      end
    else
      out[#out + 1] = c
      j = j + 1
    end
  end
end

decode_value = function(s, i)
  i = skip(s, i)
  local c = s:sub(i, i)
  if c == "{" then
    local obj = {}
    i = skip(s, i + 1)
    if s:sub(i, i) == "}" then return obj, i + 1 end
    while true do
      local k
      k, i = decode_string(s, skip(s, i))
      if k == nil then return nil, i end
      i = skip(s, i)
      if s:sub(i, i) ~= ":" then return nil, i end
      local v
      v, i = decode_value(s, i + 1)
      obj[k] = v
      i = skip(s, i)
      local d = s:sub(i, i)
      if d == "}" then return obj, i + 1 end
      if d ~= "," then return nil, i end
      i = i + 1
    end
  elseif c == "[" then
    local arr = {}
    i = skip(s, i + 1)
    if s:sub(i, i) == "]" then return arr, i + 1 end
    while true do
      local v
      v, i = decode_value(s, i)
      arr[#arr + 1] = v
      i = skip(s, i)
      local d = s:sub(i, i)
      if d == "]" then return arr, i + 1 end
      if d ~= "," then return nil, i end
      i = i + 1
    end
  elseif c == '"' then
    return decode_string(s, i)
  elseif s:sub(i, i + 3) == "true" then return true, i + 4
  elseif s:sub(i, i + 4) == "false" then return false, i + 5
  elseif s:sub(i, i + 3) == "null" then return nil, i + 4
  else
    local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
    if num and num ~= "" then return tonumber(num), i + #num end
  end
  return nil, i + 1
end

function U.json_decode(s)
  if type(s) ~= "string" or s == "" then return nil end
  local ok, v = pcall(decode_value, s, 1)
  if ok then return v end
  return nil
end

return U
