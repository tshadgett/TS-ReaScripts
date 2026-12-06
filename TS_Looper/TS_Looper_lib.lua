-- @noindex
-- TS_Looper_lib.lua
-- Shared library for the TS Looper practice scripts. Not an action itself.
-- Preset format (one line, pipe-separated):
--   key | bpm | style | voicing | bass | chords
--   e.g.  Bb | 96 | swing | pad | walking | ii:Cm7:2, V:F7:2, I:Bbmaj7:4
-- The bass field is optional (5 fields = bass off).
-- Chords are  [roman:]name:bars   (bars may be fractional: 0.5 = 2 beats in 4/4)

local L = {}

L.SECTION  = "TS_Looper"
L.DRUMS    = "TSL Drums"
L.KEYS     = "TSL Keys"
L.BASS     = "TSL Bass"
L.LAYER    = "TSL Layer"
L.STYLES   = { "rock", "swing", "funk", "click" }
L.METERS   = { "4/4", "3/4", "6/8", "12/8", "5/4", "7/8" }
L.GROUPINGS = { ["5/4"] = { "3+2", "2+3" }, ["7/8"] = { "2+2+3", "3+2+2", "2+3+2" } }
L.VOICINGS = { "pad", "comp", "fifths" }
L.BASSLINES = { "off", "roots", "root-fifth", "walking" }
L.KEYNAMES = { "C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B" }
L.DEFAULT  = "Bb | 96 | 4/4 | swing | pad | off | ii:Cm7:2, V:F7:2, I:Bbmaj7:4"

-- Instrument plugins for newly created tracks: your pick in Setup
-- (ExtState drums_fx / keys_fx / bass_fx), else the first of these found.
L.FX = {
  drums = { "EZdrummer 3", "ReaSynDr" },
  keys  = { "EZkeys 2", "ReaSynth" },
  bass  = { "EZbass", "ReaSynth" },
}
L.ROLES = { { "drums", "Drums" }, { "keys", "Keys" }, { "bass", "Bass" } }

---------------------------------------------------------------- settings
function L.get(key, default)
  local v = reaper.GetExtState(L.SECTION, key)
  if v == "" then return default end
  return v
end

function L.set(key, value)
  reaper.SetExtState(L.SECTION, key, tostring(value), true)
end

---------------------------------------------------------------- chords
local PC = { C = 0, D = 2, E = 4, F = 5, G = 7, A = 9, B = 11 }

local QUAL = {
  [""] = {0,4,7},       maj = {0,4,7},        M = {0,4,7},
  m = {0,3,7},          min = {0,3,7},        ["-"] = {0,3,7},
  ["7"] = {0,4,7,10},   maj7 = {0,4,7,11},    M7 = {0,4,7,11},
  m7 = {0,3,7,10},      min7 = {0,3,7,10},    ["-7"] = {0,3,7,10},
  m7b5 = {0,3,6,10},    ["ø"] = {0,3,6,10},
  dim = {0,3,6},        dim7 = {0,3,6,9},     ["°"] = {0,3,6},
  aug = {0,4,8},        ["+"] = {0,4,8},
  sus = {0,5,7},        sus4 = {0,5,7},       sus2 = {0,2,7},
  ["7sus4"] = {0,5,7,10},
  ["6"] = {0,4,7,9},    m6 = {0,3,7,9},
  ["9"] = {0,4,7,10,14}, maj9 = {0,4,7,11,14}, m9 = {0,3,7,10,14},
  add9 = {0,4,7,14},    mmaj7 = {0,3,7,11},
}

-- Returns pitch class (0-11) and interval list, or nil if unreadable.
-- Slash bass (e.g. C/G) is accepted but ignored: you're playing the bass.
function L.parseChord(name)
  if not name then return nil end
  local root, rest = name:match("^%s*([A-G][#b]?)(.-)%s*$")
  if not root then return nil end
  rest = rest:match("^(.-)/[A-G][#b]?$") or rest
  local pc = PC[root:sub(1, 1)]
  if root:find("#", 2, true) then pc = pc + 1 end
  if root:find("b", 2, true) then pc = pc - 1 end
  local iv = QUAL[rest]
  if not iv then
    if rest:match("^m") and not rest:match("^maj") then iv = QUAL.m else iv = QUAL[""] end
  end
  return pc % 12, iv
end

---------------------------------------------------------------- presets
local function trim(s) return (s or ""):match("^%s*(.-)%s*$") end

function L.parsePreset(s)
  local parts = {}
  for f in ((s or "") .. "|"):gmatch("([^|]*)|") do parts[#parts + 1] = trim(f) end
  -- the meter field is optional (a line without one is 4/4)
  local meter, group = "4/4", ""
  if parts[3] and parts[3]:match("^%d+/%d+") then
    meter, group = parts[3]:match("^(%d+/%d+)%s*(.*)$")
    table.remove(parts, 3)
  end
  if #parts < 5 then return nil, "Expected: key | bpm | meter | style | voicing | bass | chords" end
  local bass, chordField = "off", parts[5]
  if #parts >= 6 then bass, chordField = parts[5]:lower(), parts[6] end

  local p = {
    key = parts[1], bpm = tonumber(parts[2]) or 100, meter = meter, group = group,
    style = parts[3]:lower(), voicing = parts[4]:lower(), bass = bass, chords = {},
  }
  local function inList(v, list) for _, x in ipairs(list) do if x == v then return true end end end
  if not inList(p.style, L.STYLES) then p.style = "rock" end
  if not inList(p.voicing, L.VOICINGS) then p.voicing = "pad" end
  if not inList(p.bass, L.BASSLINES) then p.bass = "off" end
  if not inList(p.meter, L.METERS) then p.meter = "4/4" end
  local gs = L.GROUPINGS[p.meter]
  if gs and not inList(p.group, gs) then p.group = gs[1] end
  if not gs then p.group = "" end

  for raw in chordField:gmatch("[^,]+") do
    local tok = trim(raw)
    local r, n, b = tok:match("^([^:]+):([^:]+):([%d%.]+)$")
    if not r then
      n, b = tok:match("^([^:]+):([%d%.]+)$")
      r = ""
    end
    if not n or not L.parseChord(n) or not tonumber(b) then
      return nil, "Can't read chord: " .. tok
    end
    p.chords[#p.chords + 1] = { roman = trim(r), name = trim(n), bars = tonumber(b) }
  end
  if #p.chords == 0 then return nil, "No chords" end
  return p
end

function L.serialize(p)
  local cs = {}
  for _, c in ipairs(p.chords) do
    local bars = ("%g"):format(c.bars)
    cs[#cs + 1] = (c.roman ~= "" and (c.roman .. ":") or "") .. c.name .. ":" .. bars
  end
  local meter = (p.meter or "4/4") .. ((p.group or "") ~= "" and (" " .. p.group) or "")
  return ("%s | %d | %s | %s | %s | %s | %s"):format(p.key, math.floor(p.bpm), meter, p.style,
    p.voicing, p.bass or "off", table.concat(cs, ", "))
end

-- Saved presets: global ExtState, one "name<TAB>preset" per line
function L.loadPresets()
  local list = {}
  for line in (L.get("presets", "") .. "\n"):gmatch("([^\n]*)\n") do
    local n, s = line:match("^(.-)\t(.*)$")
    if n then list[#list + 1] = { name = n, str = s } end
  end
  return list
end

function L.savePresets(list)
  local lines = {}
  for _, e in ipairs(list) do lines[#lines + 1] = e.name:gsub("\t", " ") .. "\t" .. e.str end
  L.set("presets", table.concat(lines, "\n"))
end

function L.savePreset(name, str)
  local list = L.loadPresets()
  for _, e in ipairs(list) do
    if e.name == name then e.str = str; L.savePresets(list); return end
  end
  list[#list + 1] = { name = name, str = str }
  L.savePresets(list)
end

function L.currentPreset()
  local _, s = reaper.GetProjExtState(0, L.SECTION, "current")
  if s == "" then s = L.get("last", L.DEFAULT) end
  return L.parsePreset(s) or L.parsePreset(L.DEFAULT)
end

---------------------------------------------------------------- tracks
function L.findTrack(name)
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    local _, n = reaper.GetTrackName(t)
    if n == name then return t, i end
  end
end

---------------------------------------------------------------- instruments
-- Installed instruments, as { label = "VST3i: EZdrummer 3 (Toontrack)",
-- add = "VST3:EZdrummer 3 (Toontrack)" } (the form TrackFX_AddByName takes).
local TYPE_PREFIX = { VSTi = "VST2", VST3i = "VST3", CLAPi = "CLAP", AUi = "AU", DXi = "DX", LV2i = "LV2" }
-- Scanned a slice at a time (L.scanStep) so a window can show progress.
local instruments = {}
L.scan = nil   -- { i = next index, found = {}, total = estimate } while scanning

function L.startScan()
  L.scan = { i = 0, found = {}, total = tonumber(L.get("fx_total", "0")) or 0 }
end

-- Reads up to n more plugins. Returns true when the scan has finished.
function L.scanStep(n)
  local s = L.scan
  if not s then return true end
  if not reaper.EnumInstalledFX then L.scan = nil return true end
  for _ = 1, n do
    local ok, name = reaper.EnumInstalledFX(s.i)
    if not ok then
      table.sort(s.found, function(a, b) return a.label:lower() < b.label:lower() end)
      instruments = s.found
      L.set("fx_total", s.i)
      L.scan = nil
      return true
    end
    local kind, rest = name:match("^(%w+):%s*(.+)$")
    if kind and TYPE_PREFIX[kind] then
      s.found[#s.found + 1] = { label = name, add = TYPE_PREFIX[kind] .. ":" .. rest }
    end
    s.i = s.i + 1
  end
  return false
end

function L.instruments() return instruments end

-- What a role will load: your pick, or "" for automatic.
function L.instrumentFor(role) return L.get(role .. "_fx", "") end
function L.setInstrumentFor(role, add) L.set(role .. "_fx", add or "") end

local function addInstrument(t, role, pos)
  local list = {}
  local pick = L.instrumentFor(role)
  if pick ~= "" then list[1] = pick end
  for _, f in ipairs(L.FX[role]) do list[#list + 1] = f end
  for _, f in ipairs(list) do
    if reaper.TrackFX_AddByName(t, f, false, pos or -1) >= 0 then return f end
  end
end

-- Swaps the instrument on an existing TSL track for the role's pick.
-- Returns what it loaded, or nil and why.
function L.replaceInstrument(role)
  local name = role == "drums" and L.DRUMS or role == "keys" and L.KEYS or L.BASS
  local t = L.findTrack(name)
  if not t then return nil, name .. " isn't in this project yet" end
  reaper.Undo_BeginBlock()
  local old = reaper.TrackFX_GetInstrument(t)
  if old >= 0 then reaper.TrackFX_Delete(t, old) end
  local got = addInstrument(t, role, -1000 - math.max(old, 0))   -- back in the same slot
  reaper.Undo_EndBlock("TS Looper: change " .. role .. " instrument", -1)
  if not got then return nil, "Couldn't load it" end
  return got
end

-- Creates the track if missing and loads the first available instrument.
-- Existing tracks are left alone, so your own plugin/preset choices stick.
local function ensureTrack(name, idx, role)
  local t, i = L.findTrack(name)
  if t then return t, i end
  reaper.InsertTrackAtIndex(idx, true)
  t = reaper.GetTrack(0, idx)
  reaper.GetSetMediaTrackInfo_String(t, "P_NAME", name, true)
  addInstrument(t, role)
  return t, idx
end

local function clearItems(t)
  for i = reaper.CountTrackMediaItems(t) - 1, 0, -1 do
    reaper.DeleteTrackMediaItem(t, reaper.GetTrackMediaItem(t, i))
  end
end

function L.layers()
  local out = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    local _, n = reaper.GetTrackName(t)
    local num = n:match("^" .. L.LAYER .. " (%d+)$")
    if num then out[#out + 1] = { track = t, n = tonumber(num) } end
  end
  table.sort(out, function(a, b) return a.n < b.n end)
  return out
end

---------------------------------------------------------------- layer template
-- A track of yours (e.g. the guitar track: input, colour, FX) that each new
-- layer is copied from. Found by GUID in this project, else by name.
function L.templateTrack()
  local _, guid = reaper.GetProjExtState(0, L.SECTION, "layer_template")
  if guid ~= "" then
    for i = 0, reaper.CountTracks(0) - 1 do
      local t = reaper.GetTrack(0, i)
      if reaper.GetTrackGUID(t) == guid then return t end
    end
  end
  local name = L.get("layer_template_name", "")
  if name ~= "" then return (L.findTrack(name)) end
end

function L.setTemplate(t)
  if t then
    local _, name = reaper.GetTrackName(t)
    reaper.SetProjExtState(0, L.SECTION, "layer_template", reaper.GetTrackGUID(t))
    L.set("layer_template_name", name)
  else
    reaper.SetProjExtState(0, L.SECTION, "layer_template", "")
    L.set("layer_template_name", "")
  end
end

-- The template's state without its items, with fresh GUIDs.
local function templateChunk(t)
  local ok, chunk = reaper.GetTrackStateChunk(t, "", false)
  if not ok then return nil end
  local out, skip = {}, nil
  for line in chunk:gmatch("[^\r\n]+") do
    local s = line:match("^%s*(.-)%s*$")
    if skip then
      if s:sub(1, 1) == "<" then skip = skip + 1
      elseif s == ">" then skip = skip - 1; if skip == 0 then skip = nil end end
    elseif s:match("^<ITEM") then
      skip = 1
    else
      out[#out + 1] = line
    end
  end
  chunk = table.concat(out, "\n")
  chunk = chunk:gsub("^<TRACK {[%x%-]+}", "<TRACK")
  chunk = chunk:gsub("TRACKID {[%x%-]+}", function() return "TRACKID " .. reaper.genGuid("") end)
  chunk = chunk:gsub("FXID {[%x%-]+}", function() return "FXID " .. reaper.genGuid("") end)
  return chunk
end

local function armOnly(t)
  for i = 0, reaper.CountTracks(0) - 1 do
    reaper.SetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_RECARM", 0)
  end
  reaper.SetMediaTrackInfo_Value(t, "I_RECARM", 1)
end

function L.newLayer()
  local ls = L.layers()
  local n = (#ls > 0 and ls[#ls].n or 0) + 1
  local idx = reaper.CountTracks(0)
  reaper.InsertTrackAtIndex(idx, true)
  local t = reaper.GetTrack(0, idx)

  local tmpl = L.templateTrack()
  local chunk = tmpl and templateChunk(tmpl)
  if chunk then
    reaper.SetTrackStateChunk(t, chunk, false)     -- input, colour, FX, sends...
  else
    local input = math.max(0, (tonumber(L.get("rec_input", "1")) or 1) - 1)
    if L.get("rec_stereo", "0") == "1" then input = input + 1024 end
    reaper.SetMediaTrackInfo_Value(t, "I_RECINPUT", input)
    reaper.SetMediaTrackInfo_Value(t, "I_RECMODE", 0)  -- record input (audio)
  end
  reaper.GetSetMediaTrackInfo_String(t, "P_NAME", L.LAYER .. " " .. n, true)
  reaper.SetMediaTrackInfo_Value(t, "I_RECMON", 1)   -- monitor on, so you hear yourself
  armOnly(t)
  return t
end

-- The empty, armed layer at the end that you play into (made if asked).
function L.liveLayer(create)
  local ls = L.layers()
  local last = ls[#ls]
  if last and reaper.CountTrackMediaItems(last.track) == 0 then
    armOnly(last.track)
    reaper.SetMediaTrackInfo_Value(last.track, "I_RECMON", 1)
    return last.track
  end
  if create then return L.newLayer() end
end

function L.keepLive() return L.get("auto_next", "1") == "1" end

function L.getLoop()
  return reaper.GetSet_LoopTimeRange(false, true, 0, 0, false)
end

---------------------------------------------------------------- MIDI
-- A meter, in quarter notes (QN):
--   bar      length of a bar
--   beats    the felt beats (quarters; dotted quarters in 6/8 and 12/8;
--            the group starts in 7/8)
--   strong   where roots go for the "roots" and "root-fifth" bass lines
--   comp     comping hits for the keys
--   qnBpm    factor from the BPM you type to REAPER's quarter-note BPM
--   groups   group starts, for 5/4 and 7/8
local function starts(sizes, unit)
  local out, at = {}, 0
  for _, n in ipairs(sizes) do out[#out + 1] = at; at = at + n * unit end
  return out
end

function L.meterInfo(meter, group)
  local num, den = (meter or "4/4"):match("^(%d+)/(%d+)$")
  num, den = tonumber(num) or 4, tonumber(den) or 4
  local m = { num = num, den = den, bar = num * 4 / den, qnBpm = 1 }
  if meter == "3/4" then
    m.beats, m.strong, m.comp = { 0, 1, 2 }, { 0, 2 }, { 0, 1.5 }
  elseif meter == "6/8" then
    m.beats, m.strong, m.comp, m.qnBpm = { 0, 1.5 }, { 0, 1.5 }, { 0, 1.5 }, 1.5
  elseif meter == "12/8" then
    m.beats, m.strong, m.comp, m.qnBpm = { 0, 1.5, 3, 4.5 }, { 0, 3 }, { 0, 1.5, 3, 4.5 }, 1.5
  elseif meter == "5/4" or meter == "7/8" then
    local sizes = {}
    for n in (group or ""):gmatch("%d+") do sizes[#sizes + 1] = tonumber(n) end
    if #sizes == 0 then sizes = (meter == "5/4") and { 3, 2 } or { 2, 2, 3 } end
    m.groups = starts(sizes, meter == "5/4" and 1 or 0.5)
    m.strong, m.comp = m.groups, m.groups
    if meter == "5/4" then m.beats = { 0, 1, 2, 3, 4 } else m.beats = m.groups end
  else
    m.beats, m.strong, m.comp = { 0, 1, 2, 3 }, { 0, 2 }, { 0, 1.5, 3 }
  end
  return m
end

-- GM drum notes: 36 kick, 37 side stick, 38 snare, 42 closed hat, 44 pedal hat, 51 ride
-- A pattern is a list of { note, {offsets in QN within a bar}, velocity }.
local K, SS, S, H, PH, R = 36, 37, 38, 42, 44, 51

local function grid(len, step, from)
  local out = {}
  local t = from or 0
  while t < len - 1e-6 do out[#out + 1] = t; t = t + step end
  return out
end

local FIXED = {
  ["4/4"] = {
    rock  = { { K, {0, 2, 2.5}, 100 }, { S, {1, 3}, 105 }, { H, grid(4, .5), 75 } },
    swing = { { R, {0, 1, 1 + 2/3, 2, 3, 3 + 2/3}, 85 }, { PH, {1, 3}, 70 }, { K, {0, 2}, 50 } },
    funk  = { { H, grid(4, .25), 65 }, { K, {0, .75, 2.5}, 105 }, { S, {1, 3}, 110 }, { S, {1.75, 3.25}, 35 } },
    click = { { SS, {0}, 115 }, { SS, {1, 2, 3}, 75 } },
  },
  ["3/4"] = {
    rock  = { { K, {0}, 100 }, { S, {1, 2}, 100 }, { H, grid(3, .5), 75 } },
    swing = { { R, {0, 1, 1 + 2/3, 2}, 85 }, { PH, {1}, 70 }, { K, {0}, 50 } },
    funk  = { { H, grid(3, .25), 65 }, { K, {0, .75, 2.5}, 105 }, { S, {1}, 110 }, { S, {1.75, 2.25}, 35 } },
    click = { { SS, {0}, 115 }, { SS, {1, 2}, 75 } },
  },
  ["6/8"] = {
    rock  = { { K, {0}, 100 }, { S, {1.5}, 105 }, { H, grid(3, .5), 75 } },
    swing = { { R, grid(3, .5), 80 }, { K, {0}, 70 }, { PH, {1.5}, 70 } },
    funk  = { { H, grid(3, .25), 65 }, { K, {0, 1, 2.25}, 105 }, { S, {1.5}, 110 }, { S, {2.5}, 35 } },
    click = { { SS, {0}, 115 }, { SS, {1.5}, 85 }, { SS, {.5, 1, 2, 2.5}, 45 } },
  },
  ["12/8"] = {
    rock  = { { K, {0, 3}, 100 }, { S, {1.5, 4.5}, 105 }, { H, grid(6, .5), 75 } },
    swing = { { R, grid(6, .5), 80 }, { K, {0, 3}, 70 }, { PH, {1.5, 4.5}, 70 } },
    funk  = { { H, grid(6, .25), 65 }, { K, {0, 1, 3, 4}, 105 }, { S, {1.5, 4.5}, 110 }, { S, {2.5, 5.5}, 35 } },
    click = { { SS, {0}, 115 }, { SS, {1.5, 3, 4.5}, 80 }, { SS, {.5, 1, 2, 2.5, 3.5, 4, 5, 5.5}, 45 } },
  },
}

-- 5/4 and 7/8: built from the grouping. Kick and snare alternate on the
-- group starts (kick first), hats on every eighth.
local function grouped(style, m)
  local g, bar = m.groups, m.bar
  local kicks, snares = {}, {}
  for i, t in ipairs(g) do
    if i % 2 == 1 then kicks[#kicks + 1] = t else snares[#snares + 1] = t end
  end
  local others = {}
  for _, t in ipairs(grid(bar, m.den == 8 and .5 or 1)) do
    local start = false
    for _, x in ipairs(g) do if math.abs(x - t) < 1e-6 then start = true end end
    if not start then others[#others + 1] = t end
  end
  if style == "swing" then
    return { { R, grid(bar, .5), 80 }, { K, { 0 }, 60 }, { PH, { table.unpack(g, 2) }, 70 } }
  elseif style == "funk" then
    local ghosts = {}
    for _, t in ipairs(snares) do if t + .75 < bar then ghosts[#ghosts + 1] = t + .75 end end
    return { { H, grid(bar, .25), 65 }, { K, kicks, 105 }, { K, { .75 }, 95 }, { S, snares, 110 }, { S, ghosts, 35 } }
  elseif style == "click" then
    return { { SS, { 0 }, 115 }, { SS, { table.unpack(g, 2) }, 85 }, { SS, others, 45 } }
  end
  return { { K, kicks, 100 }, { S, snares, 105 }, { H, grid(bar, .5), 75 } }
end

function L.drumPattern(style, meter, m)
  local f = FIXED[meter]
  if f then return f[style] or f.rock end
  return grouped(style, m)
end

local function note(take, qn, len, pitch, vel, chan)
  local s = reaper.MIDI_GetPPQPosFromProjQN(take, qn)
  local e = reaper.MIDI_GetPPQPosFromProjQN(take, qn + len)
  vel = math.max(1, math.min(127, math.floor(vel + math.random(-5, 5))))
  reaper.MIDI_InsertNote(take, false, false, s, e, chan, pitch, vel, true)
end

local function voiceChord(pc, iv, voicing)
  local base = 48 + pc
  if base < 52 then base = base + 12 end   -- keep the voicing around E3..D#4
  local set = (voicing == "fifths") and {0, 7, 12} or iv
  local out = {}
  for _, i in ipairs(set) do out[#out + 1] = base + i end
  return out
end

-- Bass register: one octave up from the "bass_low" setting (default C2 = 36,
-- comfortably inside EZbass's range on every instrument).
local function bassNote(pc)
  local low = tonumber(L.get("bass_low", "36")) or 36
  return low + ((pc - low) % 12)
end

local NOTE_NAMES = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
function L.noteName(n)
  return NOTE_NAMES[(n % 12) + 1] .. tostring(math.floor(n / 12) - 1)
end

-- The in-bar positions in `set` that fall inside a chord starting at
-- `start` and lasting `len` QN, on the project's bar grid, as offsets from
-- the chord's start. A chord starting off the grid also gets one at 0.
local function positions(start, len, m, set)
  local out = {}
  local first = math.floor(start / m.bar + 1e-6)
  local last = math.ceil((start + len) / m.bar - 1e-6)
  for b = first, last do
    for _, off in ipairs(set) do
      local t = b * m.bar + off - start
      if t > -1e-6 and t < len - 1e-6 then out[#out + 1] = math.max(0, t) end
    end
  end
  table.sort(out)
  if not out[1] or out[1] > 1e-6 then table.insert(out, 1, 0) end
  return out
end

-- Writes the bass part for one chord starting at qn, lasting len QN.
local function bassChord(take, style, qn, len, pc, iv, nextPc, m)
  local root = bassNote(pc)
  local fifth = root + (iv[3] or 7)
  local pos
  if style == "walking" then pos = positions(qn, len, m, m.beats) else pos = positions(qn, len, m, m.strong) end
  local tones = { root, root + iv[2], fifth, root + iv[2] }
  for i, t in ipairs(pos) do
    local nextT = pos[i + 1] or len
    local pitch = root
    if style == "root-fifth" then
      pitch = (i % 2 == 0) and fifth or root
    elseif style == "walking" then
      pitch = tones[((i - 1) % 4) + 1]
      if i == #pos and #pos > 1 and nextPc then
        local target = bassNote(nextPc)
        pitch = (target > root) and (target - 1) or (target + 1)  -- chromatic approach
      end
    end
    local dur = math.max(0.1, (nextT - t) - (style == "walking" and 0.1 or 0.05))
    note(take, qn + t, dur, pitch, style == "walking" and 92 or 95, 0)
  end
end

local function newMidiItem(track, lenQN, name)
  local item = reaper.CreateNewMIDIItemInProj(track, 0, lenQN, true)
  local take = reaper.GetActiveTake(item)
  reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", name, true)
  return take
end

---------------------------------------------------------------- build
function L.build(p)
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)

  local m = L.meterInfo(p.meter, p.group)
  local qnBpm = p.bpm * m.qnBpm
  if reaper.CountTempoTimeSigMarkers(0) > 0 then
    reaper.SetTempoTimeSigMarker(0, 0, 0, -1, -1, qnBpm, m.num, m.den, false)
  else
    reaper.SetTempoTimeSigMarker(0, -1, 0, -1, -1, qnBpm, m.num, m.den, false)
  end
  reaper.UpdateTimeline()

  local drums, di = ensureTrack(L.DRUMS, 0, "drums")
  local keys, ki = ensureTrack(L.KEYS, di + 1, "keys")
  clearItems(drums)
  clearItems(keys)
  local bass = L.findTrack(L.BASS)
  if p.bass ~= "off" and not bass then bass = ensureTrack(L.BASS, ki + 1, "bass") end
  if bass then clearItems(bass) end

  -- remove regions from the previous build
  local _, old = reaper.GetProjExtState(0, L.SECTION, "regions")
  for id in old:gmatch("%d+") do reaper.DeleteProjectMarker(0, tonumber(id), true) end

  local total = 0
  for _, c in ipairs(p.chords) do total = total + c.bars * m.bar end

  -- drums
  local dt = newMidiItem(drums, total, "TSL drums " .. p.style)
  local pat = L.drumPattern(p.style, p.meter, m)
  local beatSet = {}
  for _, b in ipairs(m.beats) do beatSet[b] = true end
  for bar = 0, math.ceil(total / m.bar - 1e-6) - 1 do
    for _, lane in ipairs(pat) do
      for _, off in ipairs(lane[2]) do
        local qn = bar * m.bar + off
        if qn < total - 0.01 then
          local accent = beatSet[off] and 10 or 0
          note(dt, qn, 0.1, lane[1], lane[3] + accent, 9)
        end
      end
    end
  end
  reaper.MIDI_Sort(dt)

  -- keys + regions
  local kt = newMidiItem(keys, total, "TSL keys " .. p.voicing)
  local bt = (p.bass ~= "off") and newMidiItem(bass, total, "TSL bass " .. p.bass) or nil
  local ids, qn = {}, 0
  local color = reaper.ColorToNative(90, 140, 200) | 0x1000000
  for ci, c in ipairs(p.chords) do
    local len = c.bars * m.bar
    local pc, iv = L.parseChord(c.name)
    if bt then
      local nxt = p.chords[ci + 1] or p.chords[1]   -- the loop wraps to the first chord
      bassChord(bt, p.bass, qn, len, pc, iv, (L.parseChord(nxt.name)), m)
    end
    local pitches = voiceChord(pc, iv, p.voicing)
    if p.voicing == "comp" then
      for _, t in ipairs(positions(qn, len, m, m.comp)) do
        local at = qn + t
        for _, pitch in ipairs(pitches) do note(kt, at, math.min(.45, qn + len - at), pitch, 80, 0) end
      end
    else
      for _, pitch in ipairs(pitches) do note(kt, qn, len - 0.02, pitch, 72, 0) end
    end

    local rs = reaper.TimeMap2_QNToTime(0, qn)
    local re = reaper.TimeMap2_QNToTime(0, qn + len)
    local label = (c.roman ~= "" and (c.roman .. "  ") or "") .. c.name
    ids[#ids + 1] = reaper.AddProjectMarker2(0, true, rs, re, label, -1, color)
    qn = qn + len
  end
  reaper.MIDI_Sort(kt)
  if bt then reaper.MIDI_Sort(bt) end

  -- loop + time selection over the whole progression, repeat on
  local s, e = reaper.TimeMap2_QNToTime(0, 0), reaper.TimeMap2_QNToTime(0, total)
  reaper.GetSet_LoopTimeRange(true, true, s, e, false)
  reaper.GetSet_LoopTimeRange(true, false, s, e, false)
  reaper.GetSetRepeat(1)

  local str = L.serialize(p)
  reaper.SetProjExtState(0, L.SECTION, "regions", table.concat(ids, ","))
  reaper.SetProjExtState(0, L.SECTION, "current", str)
  L.set("last", str)

  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock("TS Looper: build backing", -1)
end

return L
