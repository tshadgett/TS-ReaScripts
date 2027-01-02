-- @noindex  (a development tool, not a package: never installed)
-- Console 1's module slots, Softube's Flow suites and SSL's 360 Link
-- (TS_CV_Slots, TS_CV_Flow, TS_CV_Link, TS_CV_Zstd: Pro), on states made up
-- here. Needs both editions' files in one folder:
--     lua5.4 dev/TS_CV_SlotsTest.lua [folder of saved states, *_state.b64]
-- With a folder, real saved states are opened and closed again too (they
-- hold other makers' data, so they aren't in the repo).
local HERE = debug.getinfo(1, "S").source:match("@?(.*[\\/])") or "./"
package.path = HERE .. "../?.lua;" .. package.path

local NAMES, TEXT, VALS, CHUNK, NOW, UNDO, LOADS = {}, {}, {}, "", 0, {}, true
local S
reaper = setmetatable({
  time_precise = function() NOW = NOW + 1; return NOW end,
  GetResourcePath = function() return "/nonexistent" end,
  GetOS = function() return "Win64" end,
  GetExtState = function() return "" end,
  GetProjectStateChangeCount = function() return 0 end,
  TrackFX_GetOpen = function() return false end,
  TrackFX_GetFXGUID = function(_, a) return "g" .. a end,
  TrackFX_GetNumParams = function() return 134 end,
  TrackFX_GetParamName = function(_, _, p) return true, NAMES[p] or "" end,
  TrackFX_FormatParamValueNormalized = function(_, _, p, v) return true, TEXT[p] and TEXT[p](v) or "N/A" end,
  TrackFX_GetParamNormalized = function(_, _, p) return VALS[p] or 0 end,
  TrackFX_SetParamNormalized = function(_, _, p, v) VALS[p] = v end,
  TrackFX_GetNamedConfigParm = function(_, _, k) if k == "vst_chunk" then return CHUNK ~= "", CHUNK end return false, "" end,
  TrackFX_SetNamedConfigParm = function(_, _, _, v)
    -- (Console 1 gives a module it could load settings of its own: field 4)
    if LOADS then
      local st = S.open(S.unb64(v))
      for _, x in pairs(st.slots) do if not x.set then x.x[3] = x.x[3] .. "\x22\x01a" end end
      v = S.b64(S.close(st))
    end
    CHUNK = v
    return true
  end,
  Undo_EndBlock2 = function(_, s, f) if f ~= 0 then UNDO[#UNDO + 1] = s end end,
}, { __index = function() return function() return nil end end })

local fails = 0
local function check(name, got, want)
  if got ~= want then fails = fails + 1; print(("FAIL %-46s got %s  want %s"):format(name, tostring(got), tostring(want)))
  else print(("ok   %-46s %s"):format(name, tostring(got))) end
end

local Z = require("TS_CV_Zstd")
S = require("TS_CV_Slots")
check("slots: nothing failed to load", S.err, nil)
check("slots: Flow and 360 Link there", S.FLOW ~= nil and S.LINK ~= nil, true)

do -- packing
  local s = ("Console 1 \0\1\2"):rep(20000)
  check("zstd: stored and read back", Z.decode(Z.store(s)) == s, true)
  local b = ""
  for i = 0, 255 do b = b .. string.char(i) end
  check("base64: back and forth", S.unb64(S.b64(b)) == b and S.unb64(S.b64(b .. "x")) == b .. "x", true)
end

local function vi(n) local o = {} repeat local c = n & 127; n = n >> 7; o[#o + 1] = string.char(n ~= 0 and c | 128 or c) until n == 0 return table.concat(o) end
local function fl(f, b) return vi(f << 3 | 2) .. vi(#b) .. b end
local function c1_state(mods)
  local l = ""
  for _, m in ipairs(mods) do l = l .. fl(1, S.record(m[1], m[2], m[3]) .. "\x22\x01a") end
  local raw = fl(2, fl(1, fl(2, fl(2, l .. vi(3 << 3) .. vi(2)))))
  local outer = fl(1, "head") .. fl(5, Z.store(raw)) .. fl(7, "after")
  return S.b64(string.pack("<I4I4", #outer, 1) .. outer .. "TAIL")
end

local C1 = { name = "VST3: Console 1 (Softube)", guid = "g0", addr = 0 }
local function knob(p, c, r, show) return { type = "knob", param = p, label = "K" .. p, at = { c = c, r = r, w = 4, h = 2.5 }, show = show } end
local function virt(label) return { type = "combo", param = -1, label = label, virtual = { start = 0, choices = {} }, at = { c = 0, r = 0, w = 15, h = 2 } } end

do -- a layout of someone's own is left alone
  for p = 0, 133 do NAMES[p] = "P" .. p; TEXT[p] = function(v) return ("%.1f"):format(v * 10) end end
  CHUNK = c1_state({ { 1, "ST79", "Default" }, { 2, "ST81", "Default" } })
  local own = { knob(6, 0, 0), knob(7, 4, 0), knob(14, 8, 0), virt("Console"), virt("Module order") }
  check("own Console 1 layout: not arranged", S.arrange(own, {}, C1, own), own)
  check("own Console 1 layout: its selector its own", S.chooser(own[4], own), nil)
  check("own Console 1 layout: no order list", S.is_order(own[5], own), false)
  local fl_ = { knob(0, 0, 0), virt("Flow") }
  fl_[2].virtual = nil
  local fx = { name = "VST3: Flow Mixing Suite (Softube)", guid = "g1", addr = 1 }
  check("own Flow layout: not arranged", S.arrange(fl_, {}, fx, fl_), fl_)
  local lk = { knob(1, 0, 0) }
  fx = { name = "VST3: SSL 360 Link (SSL)", guid = "g2", addr = 2 }
  check("own 360 Link layout: not arranged", S.arrange(lk, {}, fx, lk), lk)
  local pick = virt("Hosted plugin")
  check("own 360 Link layout: its selector its own", S.chooser(pick, { pick }), nil)
  check("360 Link: a state it doesn't know is refused", pcall(S.LINK.swap, "nonsense", { none = true }), false)
  check("another plugin: none of it", S.is({ name = "VST3: Pro-Q 4 (FabFilter)" }), false)
end

do -- one made for it
  local lay = { virt("Shape 1 module"), knob(6, 0, 0), knob(7, 4, 0), knob(8, 8, 0), virt("Module order"), virt("Console") }
  TEXT[7] = function() return "N/A" end
  local out = S.arrange(lay, {}, C1, lay)
  local has = {}
  for _, c in ipairs(out) do if c.param and c.param >= 0 then has[c.param] = c end end
  check("made for it: a control not in the module left out", has[6] ~= nil and has[7] == nil and has[8] ~= nil, true)
  check("made for it: a copy, pointing at its own", has[6] ~= lay[2] and has[6].from == lay[2], true)
  check("made for it: a module's selector", S.chooser(lay[1], lay), 1)
  check("made for it: the console's", S.chooser(lay[6], lay), 9)
  check("made for it: the order list", S.is_order(lay[5], lay), true)
end

do -- loading a module: only its slot changes, one undo; one that can't load changes nothing
  local a = { type = "SHAPE", code = "abcd", var = "Default", name = "A", text = "A" }
  local function slots() local st = S.open(S.unb64(CHUNK)); return st.slots[1].code .. " " .. st.slots[2].code, st.tail end
  check("pick: loaded", S.pick({}, C1, 1, a), true)
  local s, tail = slots()
  check("pick: its slot only", s, "abcd ST81")
  check("pick: the rest of the state kept", tail, "TAIL")
  check("pick: one undo", #UNDO .. " " .. tostring(UNDO[1]), "1 Console 1: A")
  LOADS = false
  local was = CHUNK
  check("pick: can't load", (S.pick({}, C1, 1, { code = "zzzz", var = "Default", name = "Z", text = "Z" })), false)
  check("pick: everything as it was", CHUNK == was and #UNDO == 1, true)
  CHUNK = "bm9uc2Vuc2U="
  check("pick: a state it doesn't know", (S.pick({}, C1, 1, a)), false)
  check("pick: and that left alone", CHUNK, "bm9uc2Vuc2U=")
end

do -- what a double click sets: only for the plugins arranged here
  TEXT[103] = function(v) return v == 0 and "Auto" or ("%.0f ms"):format(v * 100) end
  check("default: Console 1's make-up starts at Auto", S.default({}, 0, 103), 0)
  check("default: another plugin's Auto is its own", S.default({}, 5, 103), nil)
end

do -- the order
  for i, c in ipairs(S.ORDER0) do VALS[119 + i] = c / 8 end
  VALS[30] = 0.5
  check("order: read", table.concat(S.order({}, C1), ","), table.concat(S.ORDER0, ","))
  S.move({}, C1, 3, 4)
  check("order: moved one on", table.concat(S.order({}, C1), ","), "0,1,2,3,5,6,4,7,8")
  check("order: the preamp stays", S.move({}, C1, 1, 5), false)
  S.reset_order({}, C1)
  check("order: put back", table.concat(S.order({}, C1), ","), table.concat(S.ORDER0, ","))
end

-- real saved states, where there are any
local dir = arg and arg[1]
if dir then
  local h = io.popen('ls "' .. dir .. '"')
  for f in h:lines() do
    if f:find("%.b64$") then
      local i = io.open(dir .. "/" .. f, "rb")
      local c = i:read("a"); i:close()
      if f:find("^link") or f:find("bxE") then check("saved " .. f, pcall(S.LINK.hosted, c), true); print("     holds " .. tostring(S.LINK.hosted(c)))
        -- another plugin put in it, and taken out (not the Link's bus version)
        if not f:find("^linkbc") then
          local w = { name = 'A & B "Strip"', id = "1a2b3c", file = "C:\\x\\a&b.vst3" }
          local b = S.LINK.swap(S.unb64(c), w)
          check("  ... another plugin in it", S.LINK.hosted(S.b64(b)), w.name)
          check("  ... its size told right", string.unpack("<I4", b) - string.unpack("<I4", S.unb64(c)), #b - #S.unb64(c))
          check("  ... and none", S.LINK.hosted(S.b64(S.LINK.swap(b, { none = true }))), nil)
        end
      elseif f:find("^mix") or f:find("^mas") or f:find("^try") then
        local ok, st = pcall(S.FLOW.open, S.unb64(c))
        check("saved " .. f, ok, true)
        if ok then
          local msg
          for _, x in ipairs(st.at.l) do if x[1] == 1 then msg = x[3] end end
          local n = #st.top
          local again = S.FLOW.open(S.FLOW.close(st, msg, st.at.id or "x"))
          check("  ... closed and opened again", #again.top == n and #again.at.o.order == #st.at.o.order, true)
        end
      end
    end
  end
  h:close()
end

print(fails == 0 and "\nALL PASS" or ("\n" .. fails .. " FAILURES"))
os.exit(fails == 0 and 0 or 1)
