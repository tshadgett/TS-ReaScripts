-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_CV_Presets.lua -- REAPER's own plugin presets: list, load, save,
  save as default, rename, delete. Nothing in here draws; the panel's preset
  bar (TS_CV_PresetUI) and the web bridge both use it.

  REAPER's API loads presets (TrackFX_SetPreset, _NavigatePresets,
  _SetPresetByIndex) but has no call to save, rename or delete one. So this
  edits the same files REAPER does, in the same format -- checked byte for
  byte against REAPER's own saves (dev/TS_CV_PresetProbe.lua) for VST2,
  VST3 and JS, and REAPER picks the change up straight away:

    presets/<plugin>.ini        a plugin's user presets, the file REAPER
                                names (TrackFX_GetUserPresetFilename):
                                  [General]  NbPresets=N
                                  [PresetN]  Data=, Data_1= ... Len= Name=
                                Data is the plugin's saved state -- what the
                                project keeps in its <VST>/<JS>/<CLAP>
                                block (see PR.state) -- in pieces of 16384 bytes, each in
                                hex with a check byte after it (the piece's
                                bytes summed, mod 256). Len is the state's
                                length without the check bytes.
    presets/<plugin>-builtin.ini  REAPER's list of the plugin's own
                                (factory) preset names.
    reaper-defpresets.ini       which user preset is each plugin's default:
                                  vst-reacomp=Name, vst-x.vst3=Name,
                                  js-guitar/flanger=Name, clap-<id>=Name

  Saving is offered for VST2/VST3, JS and CLAP, the formats that were checked;
  other formats list and load presets but don't save. Rename and delete only
  touch names and sections, so they work for any plugin with a preset file.
--]]

local PR = {}
local U = require("TS_CV_Util")

local NL = (package.config:sub(1, 1) == "\\") and "\r\n" or "\n"

-- ---------------------------------------------------------------------
-- files
-- ---------------------------------------------------------------------
local function read(p)
  local f = p and io.open(p, "rb")
  if not f then return nil end
  local s = f:read("a"); f:close()
  return s
end

local function write(p, s)
  local f = io.open(p, "wb")
  if not f then return false end
  f:write(s); f:close()
  return true
end

local function hex(s)
  return (s:gsub(".", function(c) return string.format("%02X", c:byte()) end))
end

-- base64, one chunk line at a time (REAPER encodes each line separately)
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local DEC = {}
for i = 1, 64 do DEC[B64:byte(i)] = i - 1 end
local function b64dec(s)
  local out, bits, nb = {}, 0, 0
  for i = 1, #s do
    local v = DEC[s:byte(i)]
    if v then
      bits = ((bits << 6) | v) & 0xffffff
      nb = nb + 6
      if nb >= 8 then
        nb = nb - 8
        out[#out + 1] = string.char((bits >> nb) & 0xff)
      end
    end
  end
  return table.concat(out)
end

-- A preset's Data lines: 16384-byte pieces, each in hex plus its check byte.
function PR.data_lines(blob)
  local out, n = {}, 0
  for i = 1, math.max(1, #blob), 16384 do
    local part = blob:sub(i, i + 16383)
    local sum = 0
    for k = 1, #part do sum = sum + part:byte(k) end
    out[#out + 1] = ((n == 0) and "Data=" or ("Data_" .. n .. "="))
      .. hex(part) .. string.format("%02X", sum % 256)
    n = n + 1
  end
  return out
end

-- A preset file, parsed: { general = { lines }, presets = { {name, len,
-- data = { lines }} } }, in file order.
function PR.parse(text)
  local doc = { general = {}, presets = {} }
  local cur = nil
  for line in ((text or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    local sect = line:match("^%[(.-)%]$")
    if sect then
      if sect:match("^Preset%d+$") then
        cur = { data = {}, n = tonumber(sect:match("%d+")) }
        doc.presets[#doc.presets + 1] = cur
      else
        cur = "general"
      end
    elseif line ~= "" then
      if cur == "general" then
        if not line:match("^NbPresets=") then doc.general[#doc.general + 1] = line end
      elseif cur then
        if line:match("^Data[_%d]*=") then cur.data[#cur.data + 1] = line
        elseif line:match("^Len=") then cur.len = tonumber(line:match("=(%d+)"))
        elseif line:match("^Name=") then cur.name = line:sub(6)
        else cur.extra = cur.extra or {}; cur.extra[#cur.extra + 1] = line end
      end
    end
  end
  -- REAPER writes the sections in text order (Preset0, Preset1, Preset10 ...);
  -- keep them in number order, which is what the numbers mean
  table.sort(doc.presets, function(a, b) return (a.n or 0) < (b.n or 0) end)
  return doc
end

function PR.serialise(doc)
  local o = { "[General]" }
  for _, l in ipairs(doc.general) do o[#o + 1] = l end
  o[#o + 1] = "NbPresets=" .. #doc.presets
  o[#o + 1] = ""
  for i, p in ipairs(doc.presets) do
    o[#o + 1] = ("[Preset%d]"):format(i - 1)
    for _, l in ipairs(p.data) do o[#o + 1] = l end
    o[#o + 1] = "Len=" .. tostring(p.len or 0)
    o[#o + 1] = "Name=" .. (p.name or "")
    for _, l in ipairs(p.extra or {}) do o[#o + 1] = l end
    o[#o + 1] = ""
  end
  return table.concat(o, NL) .. NL
end

-- ---------------------------------------------------------------------
-- a plugin's identity
-- ---------------------------------------------------------------------
local function preset_file(track, fx)
  local a, b = reaper.TrackFX_GetUserPresetFilename(track, fx, "")
  local p = (type(a) == "string") and a or b
  if type(p) ~= "string" or p == "" then return nil end
  return p
end
PR.file = preset_file

local function ident(track, fx)
  local ok, id = reaper.TrackFX_GetNamedConfigParm(track, fx, "fx_ident")
  return ok and id or ""
end

-- "vst", "js", or nil for the formats saving isn't offered for. REAPER
-- names the type itself (fx_type); the identifier is the fallback.
local TYPES = { VST = "vst", VST3 = "vst", VSTi = "vst", VST3i = "vst", JS = "js",
                CLAP = "clap", CLAPi = "clap" }
function PR.kind(track, fx)
  local okt, ty = reaper.TrackFX_GetNamedConfigParm(track, fx, "fx_type")
  if okt and ty and ty ~= "" then return TYPES[ty] end
  local id = ident(track, fx)
  if id == "" then return nil end
  local file = id:match("^(.-)<") or id
  local low = file:lower()
  if low:match("%.clap$") then return nil end
  if low:match("%.dll$") or low:match("%.vst3$") or low:match("%.vst$")
     or low:match("%.so$") or low:match("%.dylib$") then return "vst" end
  if not id:find("<", 1, true) and not file:match("^%a:[\\/]") and not file:match("^/") then
    return "js"
  end
  return nil
end

-- The plugin's key in reaper-defpresets.ini: vst-reacomp,
-- vst-uaudio_api_2500.vst3, js-guitar/flanger,
-- clap-com.FabFilter.preset-discovery.Pro-DS.1.
function PR.default_key(track, fx)
  local id = ident(track, fx)
  local kind = PR.kind(track, fx)
  if kind == "js" then return "js-" .. id end
  if kind == "clap" and id ~= "" then return "clap-" .. id end
  if kind == "vst" then
    local file = (id:match("^(.-)<") or id):match("([^\\/]+)$") or ""
    if file:lower():match("%.vst3$") then return "vst-" .. file end
    return "vst-" .. file:gsub("%.[^.]+$", "")
  end
  return nil
end

local function defaults_path() return reaper.GetResourcePath() .. "/reaper-defpresets.ini" end

local function default_of(key)
  if not key then return nil end
  for line in (read(defaults_path()) or ""):gmatch("[^\r\n]+") do
    local k, v = line:match("^(.-)=(.*)$")
    if k == key then return v end
  end
  return nil
end

-- Point the default at `name`, or clear it (nil).
local function set_default_entry(key, name)
  local text = read(defaults_path()) or "[defaultpresets]" .. NL
  local out, done, saw_sect = {}, false, false
  for line in text:gmatch("[^\r\n]+") do
    local k = line:match("^(.-)=")
    if line == "[defaultpresets]" then saw_sect = true end
    if k == key then
      if name and not done then out[#out + 1] = key .. "=" .. name end
      done = true
    else
      out[#out + 1] = line
    end
  end
  if not saw_sect then table.insert(out, 1, "[defaultpresets]") end
  if name and not done then out[#out + 1] = key .. "=" .. name end
  return write(defaults_path(), table.concat(out, NL) .. NL)
end

-- ---------------------------------------------------------------------
-- the plugin's state, from the track's chunk
-- ---------------------------------------------------------------------
local FXTAG = { VST = true, JS = true, CLAP = true, AU = true, DX = true, LV2 = true }

-- The header and body lines of the FX block whose FXID is `guid` (an FX's
-- own block, not <JS_PINMAP or anything else beside it).
local function fx_block(chunk, guid)
  local lines = {}
  for l in chunk:gmatch("[^\r\n]+") do lines[#lines + 1] = l:match("^%s*(.-)%s*$") end
  local i, ph, pb, pa = 1, nil, nil, nil
  while i <= #lines do
    local t = lines[i]
    local tag = t:match("^<(%u+)%s") or t:match("^<(%u+)$")
    if tag and FXTAG[tag] then
      local head, body, all, depth = t, {}, {}, 1
      i = i + 1
      while i <= #lines and depth > 0 do
        local u = lines[i]
        if u:sub(1, 1) == "<" then depth = depth + 1
        elseif u == ">" then depth = depth - 1
        elseif depth == 1 then body[#body + 1] = u end
        if depth > 0 then all[#all + 1] = u end     -- the block's own ">" isn't kept
        i = i + 1
      end
      ph, pb, pa = head, body, all
    else
      local g = t:match("^FXID%s+(%b{})")
      if g then
        if g == guid and ph then return ph, pb, pa end
        ph, pb, pa = nil, nil, nil
      end
      i = i + 1
    end
  end
end

-- A preset name as a chunk field: quoted with whichever of " ' ` it
-- doesn't contain, as REAPER does.
local function quoted(name)
  for _, q in ipairs({ '"', "'", "`" }) do
    if not name:find(q, 1, true) then return q .. name .. q end
  end
  return '"' .. name:gsub('"', "") .. '"'
end

-- The plugin's saved state as a preset holds it, or nil and why.
--   VST: the block's base64 lines, decoded and joined.
--   JS:  the block's first line (the slider values), as text.
--   CLAP: every line inside the block -- CFG, the <IN_PINS> and <STATE>
--        blocks with their markers, the base64 as text -- each ended by a
--        zero byte. CFG's last field is the preset's name, so it's written
--        as `name` (checked against REAPER's own save of FabFilter Pro-DS).
function PR.state(track, fx, name)
  local guid = reaper.TrackFX_GetFXGUID(track, fx)
  local ok, chunk = reaper.GetTrackStateChunk(track, "", false)
  if not ok or not guid then return nil, "couldn't read the track" end
  local head, body, all = fx_block(chunk, guid)
  if not head then return nil, "couldn't find the plugin in the track" end
  if head:match("^<CLAP[%s]") then
    local out = {}
    for _, l in ipairs(all) do
      if name and l:match("^CFG%s") then
        local pre = l:match("^(CFG%s+%S+%s+%S+%s+%S+)")
        if pre then l = pre .. " " .. quoted(name) end
      end
      out[#out + 1] = l .. "\0"
    end
    return table.concat(out)
  end
  if head:match("^<JS[%s]") or head == "<JS" then
    return body[1] or ""
  elseif head:match("^<VST[%s]") then
    local parts = {}
    for _, l in ipairs(body) do parts[#parts + 1] = b64dec(l) end
    return table.concat(parts)
  end
  return nil, "saving presets isn't supported for this plugin format yet"
end

-- ---------------------------------------------------------------------
-- listing
-- ---------------------------------------------------------------------
local function sorted(names)
  table.sort(names, function(a, b)
    local la, lb = a:lower(), b:lower()
    if la ~= lb then return la < lb end
    return a < b
  end)
  return names
end

local function factory_names(file)
  if not file then return {} end
  local text = read((file:gsub("%.ini$", "-builtin.ini")))
  local out = {}
  for _, name in (text or ""):gmatch("(%d%d%d%d%d)=([^\r\n]*)") do out[#out + 1] = name end
  return out
end

-- { user = sorted names, factory = names, default = name|nil,
--   can_save = bool, file = path } -- cached per instance until REAPER's
-- preset count for it moves or this module writes.
--
-- REAPER's preset count (TrackFX_GetPresetIndex) is asked for at most
-- every PR.COUNT_EVERY seconds, not every frame: for most plugins it's
-- quick, but some list their whole library to answer -- VSL's Synchron
-- Player takes a third of a second -- and asking every frame stalls the
-- window. One that's slow to answer (PR.SLOW_CALL) is asked only every
-- PR.SLOW_EVERY, or when the preset it's on changes (PR.seen).
PR.COUNT_EVERY = 2
PR.SLOW_CALL   = 0.02
PR.SLOW_EVERY  = 60
local cache = {}
function PR.forget(guid) if guid then cache[guid] = nil else cache = {} end end

-- ---------------------------------------------------------------------
-- a plugin's presets with no instance of it (the add-plugin menus, a
-- plugin button): by its entry in REAPER's list of plugins (the name and
-- identifier EnumInstalledFX gives)
-- ---------------------------------------------------------------------
-- Its preset file, as REAPER names it: VST3 by the plugin's name
-- (vst3-Heater 3.ini), VST2 by its file (vst-reaeq.ini), JS by its path
-- (js-guitar_flanger.ini), CLAP by its id with _ for . -- matched to the
-- presets folder whatever the case. A file REAPER gave a loaded instance
-- (PR.list) is remembered for the plugin and found first.

local function entry_key(name)
  local fmt = (name or ""):match("^(%w+):") or ""
  return fmt .. "|" .. U.plugin_key(name or "")
end

local noted = {}           -- entry key -> file, this session (so as not to write it again)
function PR.note_file(track, fx, file)
  if not file or not reaper.GetExtState then return end
  local okn, name = reaper.TrackFX_GetNamedConfigParm(track, fx, "fx_name")
  if not okn or not name or name == "" then return end
  local k = entry_key(name)
  if noted[k] == file then return end
  noted[k] = file
  if reaper.GetExtState("TS_ChannelView", "presetfile:" .. k) ~= file then
    reaper.SetExtState("TS_ChannelView", "presetfile:" .. k, file, true)
  end
end

local listing = { at = -1, map = {} }    -- lower-case file name -> file name, the presets folder
local function presets_dir()
  return reaper.GetResourcePath() .. package.config:sub(1, 1) .. "presets" .. package.config:sub(1, 1)
end
local function in_folder(base)
  local now = reaper.time_precise()
  if now - listing.at > 5 then
    listing.at, listing.map = now, {}
    local dir = presets_dir()
    local i = 0
    while reaper.EnumerateFiles do
      local f = reaper.EnumerateFiles(dir, i)
      if not f or f == "" then break end
      listing.map[f:lower()] = f
      i = i + 1
    end
  end
  local f = listing.map[(base .. ".ini"):lower()]
  return f and (presets_dir() .. f) or nil
end

-- pure: the names REAPER may have given the plugin's preset file (no ".ini")
function PR.file_guesses(name, ident)
  local fmt = ((name or ""):match("^(%w+):") or ""):upper()
  ident = ident or ""
  local out = {}
  if fmt == "VST3" or fmt == "VST3I" then out[#out + 1] = "vst3-" .. U.plugin_key(name) end
  if fmt == "VST" or fmt == "VSTI" then
    local file = (ident:match("^(.-)<") or ident):match("([^\\/]+)$") or ""
    if file ~= "" then out[#out + 1] = "vst-" .. file:gsub("%.[^.]+$", "") end
  end
  if fmt == "JS" and ident ~= "" then out[#out + 1] = "js-" .. ident:gsub("[\\/]", "_") end
  if (fmt == "CLAP" or fmt == "CLAPI") and ident ~= "" then out[#out + 1] = "clap-" .. ident:gsub("%.", "_") end
  if fmt == "AU" or fmt == "AUI" then out[#out + 1] = "au-" .. U.plugin_key(name) end
  return out
end

local by_entry = {}        -- entry key .. ident -> { at, info }
-- { user = names, factory = names } for a plugin by its name and
-- identifier, or nil when it has none (a few seconds' cache).
function PR.entry_presets(name, ident)
  local k = entry_key(name) .. "\0" .. (ident or "")
  local now = reaper.time_precise()
  local c = by_entry[k]
  if c and now - c.at < 5 then return c.info end
  local file = reaper.GetExtState and reaper.GetExtState("TS_ChannelView", "presetfile:" .. entry_key(name)) or ""
  if file == "" or not read(file) then
    file = nil
    for _, g in ipairs(PR.file_guesses(name, ident)) do
      file = in_folder(g)
      if file then break end
    end
  end
  local info = nil
  if file then
    local user = {}
    for _, p in ipairs(PR.parse(read(file)).presets) do
      if p.name and p.name ~= "" then user[#user + 1] = p.name end
    end
    local factory = factory_names(file)
    if #user > 0 or #factory > 0 then info = { user = sorted(user), factory = factory } end
  end
  by_entry[k] = { at = now, info = info }
  return info
end

function PR.list(track, fx)
  local guid = reaper.TrackFX_GetFXGUID(track, fx) or ""
  local c = cache[guid]
  local now = reaper.time_precise()
  if c and now < c.next_at then return c.info end
  local _, count = reaper.TrackFX_GetPresetIndex(track, fx)
  local took = reaper.time_precise() - now
  local next_at = now + ((took > PR.SLOW_CALL) and PR.SLOW_EVERY or PR.COUNT_EVERY)
  if c and c.count == count then c.next_at = next_at; return c.info end
  local file = preset_file(track, fx)
  local user = {}
  for _, p in ipairs(PR.parse(read(file)).presets) do
    if p.name and p.name ~= "" then user[#user + 1] = p.name end
  end
  local info = {
    user = sorted(user), factory = factory_names(file),
    default = default_of(PR.default_key(track, fx)),
    can_save = file ~= nil and PR.kind(track, fx) ~= nil,
    can_default = PR.default_key(track, fx) ~= nil,
    file = file,
  }
  cache[guid] = { count = count, info = info, next_at = next_at }
  PR.note_file(track, fx, file)
  return info
end

-- The preset the plugin is on, and whether it still matches it (false once
-- a parameter has moved).
function PR.current(track, fx)
  local same, name = reaper.TrackFX_GetPreset(track, fx, "")
  return name or "", same and true or false
end

function PR.is_user(track, fx, name)
  for _, n in ipairs(PR.list(track, fx).user) do if n == name then return true end end
  return false
end

-- ---------------------------------------------------------------------
-- changing them
-- ---------------------------------------------------------------------
local function load_doc(track, fx)
  local file = preset_file(track, fx)
  if not file then return nil, nil, "this plugin has no preset file" end
  return PR.parse(read(file)), file
end

local function done(track, fx, file, doc)
  if not write(file, PR.serialise(doc)) then return false, "couldn't write " .. file end
  PR.forget(reaper.TrackFX_GetFXGUID(track, fx))
  reaper.TrackFX_GetPresetIndex(track, fx)          -- REAPER rereads the file
  return true
end

-- Save the plugin's current state as user preset `name`, replacing one of
-- that name. Leaves the plugin on it.
-- Told of a preset saved, renamed or deleted, for what's kept by preset
-- name elsewhere (Pro: a plugin's crop, TS_CV_PluginWindow):
-- PR.on_saved(track, fx, name), PR.on_renamed(track, fx, old, new),
-- PR.on_deleted(track, fx, name). Set by whoever keeps it.
PR.on_saved, PR.on_renamed, PR.on_deleted = nil, nil, nil

function PR.save(track, fx, name)
  name = (name or ""):gsub("[\r\n]", " "):match("^%s*(.-)%s*$")
  if name == "" then return false, "the preset needs a name" end
  if not PR.kind(track, fx) then return false, "saving presets isn't supported for this plugin format yet" end
  local blob, why = PR.state(track, fx, name)
  if not blob then return false, why end
  local doc, file, err = load_doc(track, fx)
  if not doc then return false, err end
  local entry = { name = name, len = #blob, data = PR.data_lines(blob) }
  local replaced = false
  for i, p in ipairs(doc.presets) do
    if p.name == name then entry.extra = p.extra; doc.presets[i] = entry; replaced = true; break end
  end
  if not replaced then doc.presets[#doc.presets + 1] = entry end
  local ok, e = done(track, fx, file, doc)
  if not ok then return false, e end
  reaper.TrackFX_SetPreset(track, fx, name)         -- the same state: just names it
  if PR.on_saved then PR.on_saved(track, fx, name) end
  return true
end

-- Save as `name` and make it the plugin's default preset.
function PR.save_default(track, fx, name)
  local key = PR.default_key(track, fx)
  if not key then return false, "default presets aren't supported for this plugin format yet" end
  local ok, e = PR.save(track, fx, name)
  if not ok then return false, e end
  if not set_default_entry(key, (name:gsub("[\r\n]", " "):match("^%s*(.-)%s*$"))) then
    return false, "couldn't write reaper-defpresets.ini"
  end
  PR.forget(reaper.TrackFX_GetFXGUID(track, fx))
  return true
end

function PR.rename(track, fx, old, new)
  new = (new or ""):gsub("[\r\n]", " "):match("^%s*(.-)%s*$")
  if new == "" then return false, "the preset needs a name" end
  local doc, file, err = load_doc(track, fx)
  if not doc then return false, err end
  local hit
  for _, p in ipairs(doc.presets) do
    if p.name == new and new ~= old then return false, "there's already a preset called " .. new end
    if p.name == old then hit = p end
  end
  if not hit then return false, "there's no user preset called " .. tostring(old) end
  hit.name = new
  local ok, e = done(track, fx, file, doc)
  if not ok then return false, e end
  local key = PR.default_key(track, fx)
  if key and default_of(key) == old then set_default_entry(key, new) end
  if PR.on_renamed then PR.on_renamed(track, fx, old, new) end
  return true
end

function PR.delete(track, fx, name)
  local doc, file, err = load_doc(track, fx)
  if not doc then return false, err end
  local keep, found = {}, false
  for _, p in ipairs(doc.presets) do
    if p.name == name then found = true else keep[#keep + 1] = p end
  end
  if not found then return false, "there's no user preset called " .. tostring(name) end
  doc.presets = keep
  local ok, e = done(track, fx, file, doc)
  if not ok then return false, e end
  local key = PR.default_key(track, fx)
  if key and default_of(key) == name then set_default_entry(key, nil) end
  if PR.on_deleted then PR.on_deleted(track, fx, name) end
  return true
end

-- ---------------------------------------------------------------------
-- a plugin's own (factory) presets that REAPER doesn't hear about
-- ---------------------------------------------------------------------
-- A user preset is a saved state: REAPER loads it and reads every
-- parameter back. A factory preset is the plugin's own program: REAPER
-- asks the plugin to switch, and some plugins (TDR Slick EQ, as VST3)
-- change without telling it their parameters moved -- the plugin's window
-- shows the preset, ChannelView (which reads REAPER) the old values. So
-- after a load, once the plugin has had a moment: if the preset is a
-- factory one and next to nothing reads as changed, its state is handed
-- straight back to it, which has REAPER read every parameter again. A
-- plugin with no state to hand back (no vst_chunk) is left as it is.
PR.RESYNC_AFTER = 0.25   -- s
local pending = {}       -- guid -> { track, before = { [p] = norm }, n, t }
local function snapshot(track, fx)
  local n = math.min(reaper.TrackFX_GetNumParams(track, fx) or 0, 400)
  local t = {}
  for p = 0, n - 1 do t[p] = reaper.TrackFX_GetParamNormalized(track, fx, p) end
  return t, n
end
local function fx_of(track, guid)
  if not reaper.ValidatePtr(track, "MediaTrack*") then return nil end
  for i = 0, reaper.TrackFX_GetCount(track) - 1 do
    if reaper.TrackFX_GetFXGUID(track, i) == guid then return i end
  end
  -- (inside a container: the flat addresses aren't walked; it's left)
  return nil
end
local function watch(track, fx)
  local guid = reaper.TrackFX_GetFXGUID(track, fx)
  if not guid then return end
  local before, n = snapshot(track, fx)
  pending[guid] = { track = track, before = before, n = n, t = reaper.time_precise() }
end
-- How many of a plugin's parameters differ from `before`.
function PR.moved(track, fx, before, n)
  local c = 0
  for p = 0, (n or 0) - 1 do
    if math.abs((reaper.TrackFX_GetParamNormalized(track, fx, p) or 0) - (before[p] or 0)) > 1e-6 then c = c + 1 end
  end
  return c
end
-- Hands a plugin its own state back (REAPER reads every parameter again).
function PR.resync(track, fx)
  local ok, chunk = reaper.TrackFX_GetNamedConfigParm(track, fx, "vst_chunk")
  if not (ok and chunk and chunk ~= "") then return false end
  return reaper.TrackFX_SetNamedConfigParm(track, fx, "vst_chunk", chunk) and true or false
end
-- Each frame (TS_ChannelView's loop and the web bridge's).
function PR.tick(now)
  now = now or reaper.time_precise()
  for guid, w in pairs(pending) do
    if now - w.t >= PR.RESYNC_AFTER then
      pending[guid] = nil
      local fx = fx_of(w.track, guid)
      if fx then
        local _, name = reaper.TrackFX_GetPreset(w.track, fx, "")
        if name and name ~= "" and not PR.is_user(w.track, fx, name) and PR.moved(w.track, fx, w.before, w.n) <= 1 then
          PR.resync(w.track, fx)
        end
      end
    end
  end
end

-- A preset picked somewhere else (the plugin's own window): when the name
-- the plugin is on changes, it's watched the same way. REAPER still has
-- the old values then, so they serve as "before".
local last_name = {}
function PR.seen(track, fx, name)
  local guid = reaper.TrackFX_GetFXGUID(track, fx)
  if not guid then return end
  local was = last_name[guid]
  last_name[guid] = name
  if was ~= nil and was ~= name then
    -- on another preset: one saved from the plugin's own window shows up
    if cache[guid] then cache[guid].next_at = 0 end
    if name ~= "" and not pending[guid] then watch(track, fx) end
  end
end

-- Load by name (user or factory), the default, or step.
function PR.load(track, fx, name) watch(track, fx); return reaper.TrackFX_SetPreset(track, fx, name) end
function PR.load_default(track, fx) watch(track, fx); return reaper.TrackFX_SetPresetByIndex(track, fx, -1) end
function PR.step(track, fx, dir) watch(track, fx); return reaper.TrackFX_NavigatePresets(track, fx, dir) end

return PR
