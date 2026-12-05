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
L.VOICINGS = { "pad", "comp", "fifths" }
L.BASSLINES = { "off", "roots", "root-fifth", "walking" }
L.KEYNAMES = { "C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B" }
L.DEFAULT  = "Bb | 96 | swing | pad | off | ii:Cm7:2, V:F7:2, I:Bbmaj7:4"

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
  if #parts < 5 then return nil, "Expected: key | bpm | style | voicing | bass | chords" end
  local bass, chordField = "off", parts[5]
  if #parts >= 6 then bass, chordField = parts[5]:lower(), parts[6] end

  local p = {
    key = parts[1], bpm = tonumber(parts[2]) or 100,
    style = parts[3]:lower(), voicing = parts[4]:lower(), bass = bass, chords = {},
  }
  local function inList(v, list) for _, x in ipairs(list) do if x == v then return true end end end
  if not inList(p.style, L.STYLES) then p.style = "rock" end
  if not inList(p.voicing, L.VOICINGS) then p.voicing = "pad" end
  if not inList(p.bass, L.BASSLINES) then p.bass = "off" end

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
  return ("%s | %d | %s | %s | %s | %s"):format(p.key, math.floor(p.bpm), p.style, p.voicing,
    p.bass or "off", table.concat(cs, ", "))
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
-- GM drum notes: 36 kick, 37 side stick, 38 snare, 42 closed hat, 44 pedal hat, 51 ride
-- Each entry: { note, {offsets in quarter notes within a 4/4 bar}, velocity }
L.PATTERNS = {
  rock = {
    { 36, {0, 2, 2.5}, 100 },
    { 38, {1, 3}, 105 },
    { 42, {0, .5, 1, 1.5, 2, 2.5, 3, 3.5}, 75 },
  },
  swing = {
    { 51, {0, 1, 1 + 2/3, 2, 3, 3 + 2/3}, 85 },
    { 44, {1, 3}, 70 },
    { 36, {0, 2}, 50 },
  },
  funk = {
    { 42, {0,.25,.5,.75,1,1.25,1.5,1.75,2,2.25,2.5,2.75,3,3.25,3.5,3.75}, 65 },
    { 36, {0, .75, 2.5}, 105 },
    { 38, {1, 3}, 110 },
    { 38, {1.75, 3.25}, 35 },
  },
  click = {
    { 37, {0}, 115 },
    { 37, {1, 2, 3}, 75 },
  },
}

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

local COMP = { {0, .45}, {1.5, .45}, {3, .45} }  -- comping hits per bar (qn, length)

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

-- Writes the bass part for one chord starting at qn, lasting len quarter notes.
local function bassChord(take, style, qn, len, pc, iv, nextPc)
  local root = bassNote(pc)
  local fifth = root + (iv[3] or 7)
  local beats = math.max(1, math.floor(len + 0.001))
  if style == "roots" or style == "root-fifth" then
    for b = 0, beats - 1, 2 do
      local pitch = (style == "root-fifth" and (b / 2) % 2 == 1) and fifth or root
      note(take, qn + b, math.min(1.9, len - b - 0.05), pitch, 95, 0)
    end
  elseif style == "walking" then
    local tones = { root, root + iv[2], fifth, root + iv[2] }
    for b = 0, beats - 1 do
      local pitch = tones[(b % 4) + 1]
      if b == beats - 1 and beats > 1 and nextPc then
        local target = bassNote(nextPc)
        pitch = (target > root) and (target - 1) or (target + 1)  -- chromatic approach
      end
      note(take, qn + b, 0.9, pitch, 92, 0)
    end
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

  reaper.SetCurrentBPM(0, p.bpm, true)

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
  for _, c in ipairs(p.chords) do total = total + c.bars * 4 end

  -- drums
  local dt = newMidiItem(drums, total, "TSL drums " .. p.style)
  local pat = L.PATTERNS[p.style] or L.PATTERNS.rock
  for bar = 0, math.ceil(total / 4) - 1 do
    for _, lane in ipairs(pat) do
      for _, off in ipairs(lane[2]) do
        local qn = bar * 4 + off
        if qn < total - 0.01 then
          local accent = (off % 1 == 0) and 10 or 0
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
    local len = c.bars * 4
    local pc, iv = L.parseChord(c.name)
    if bt then
      local nxt = p.chords[ci + 1] or p.chords[1]   -- the loop wraps to the first chord
      bassChord(bt, p.bass, qn, len, pc, iv, (L.parseChord(nxt.name)))
    end
    local pitches = voiceChord(pc, iv, p.voicing)
    if p.voicing == "comp" then
      for b = 0, math.ceil(c.bars) - 1 do
        for _, h in ipairs(COMP) do
          local at = qn + b * 4 + h[1]
          if at < qn + len - 0.01 then
            for _, pitch in ipairs(pitches) do note(kt, at, math.min(h[2], qn + len - at), pitch, 80, 0) end
          end
        end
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
