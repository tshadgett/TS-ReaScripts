-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_ChannelView_TCP.lua -- a track control panel in ChannelView's image,
  docked beside the arrange view and lined up with it row for row.

  Dock it to the LEFT of the arrange view (a docker attached to the left
  of REAPER's main window is the natural home) and every row sits level
  with its track's lane: same top, same height, scrolling with it. The
  space above the first track -- beside the ruler and the marker and
  region lanes -- is a toolbar of REAPER actions.

  What a row is:
    * a strip of the track's colour down the left, indented per folder
      level the way REAPER's own panel does it
    * the name, and a horizontal peak meter under it
    * the track's icon on the right, when Options ▸ Track buttons ▸ Track icons is on
    * small monitoring / record arm / M / S buttons, each in a fixed
      place: always there, or only while on (Options ▸ Track buttons);
      M, S and arm swipe down the column, as in the mixer

  What you can do to one:
    * click          select it (ctrl adds, shift takes the range) and
                     open its channel panel beside the TCP; click it
                     again to close the panel
    * double-click   rename
    * right-click    ChannelView's own track menu -- the same one, not a
                     copy: rename, colour, spacer, folders
    * drag           reorder (the selection moves with it, as in REAPER)
    * drag an edge   change its height -- every selected track's, when
                     it's one of them; double-click an edge for the
                     default height
    * wheel          scrolls the arrange view; ctrl+wheel zooms it
  The empty space under the last track inserts: double-click for a new
  track, right-click or the "+" tile for new-or-template.

  THE SAME CODE, NOT A COPY. The channel panel is CH.draw_body -- the
  function that draws ChannelView's own Channel panel and every mixer
  strip -- so the fader taper, the meter, ganging, swipe-to-mute and
  double-click-for-default are ChannelView's, because they are
  ChannelView. The track menus are TS_CV_TrackMenu, the colours are
  TS_CV_Config's palette, and Hue and Tint are read from ChannelView's
  own settings, so changing them in either window changes both.

  ALIGNMENT. Nothing here is kept in step with the arrange view by hand:
  each row's position is REAPER's own I_TCPY / I_TCPH for that track,
  read every frame, against where the arrange view actually is on screen
  -- see TS_CV_Arrange. Vertical zoom, heights changed in REAPER's panel,
  folders collapsing and spacers all come through on their own. This
  needs js_ReaScriptAPI, which is the only way a script can find where a
  REAPER window is.

  REAPER's own TCP stays where it is -- no script can remove it. Drag the
  divider between it and the arrange view as narrow as it goes, or give
  it an empty layout in your theme.

  Requires ReaImGui (v0.10 or newer) and js_ReaScriptAPI.
--]]

-- ---------------------------------------------------------------------
-- module loading
-- ---------------------------------------------------------------------

local script_dir = debug.getinfo(1, "S").source:match("@?(.*[\\/])") or ""

if not reaper.ImGui_GetBuiltinPath then
  reaper.MB("ChannelView TCP needs the ReaImGui extension.\n\n" ..
            "Install it with ReaPack: Extensions > ReaPack > Browse packages, " ..
            "search for \"ReaImGui\".", "ChannelView TCP", 0)
  return
end

package.path = script_dir .. "?.lua;"
            .. reaper.ImGui_GetBuiltinPath() .. "/?.lua;"
            .. package.path

local ok_imgui, ImGui = pcall(require, "imgui")
if ok_imgui then ok_imgui, ImGui = pcall(ImGui, "0.10") end
if not ok_imgui then
  reaper.MB("ChannelView TCP could not load ReaImGui:\n\n" .. tostring(ImGui),
            "ChannelView TCP", 0)
  return
end

-- ImGui asserts on an invisible button of zero width or height, and
-- stops the script. A window docked very short (or very narrow) leaves
-- some of them -- a mixer strip's background, a row's -- with no room at
-- all, so a zero is made the smallest size there is instead: that one
-- pixel can't be seen or clicked, but nothing stops.
do
  local invisible = ImGui.InvisibleButton
  ImGui.InvisibleButton = function(c, id, w, h, ...)
    if w == 0 then w = 1 end
    if h == 0 then h = 1 end
    return invisible(c, id, w, h, ...)
  end
end

local C  = require("TS_CV_Config")
local U  = require("TS_CV_Util")
local W  = require("TS_CV_Widgets")
local ST = require("TS_CV_Style")
local CH = require("TS_CV_Channel")
local G  = require("TS_CV_Gang")
local TM = require("TS_CV_TrackMenu")
local TO = require("TS_CV_TrackOps")
local CP = require("TS_CV_ColourPick")
local IC = require("TS_CV_Icons")
local FO = require("TS_CV_Focus")
local AR = require("TS_CV_Arrange")
local TBm = require("TS_CV_Toolbar")
local DR = require("TS_CV_Drawers")
local EN = require("TS_CV_Envelopes")
local SD = require("TS_CV_Sends")
local RV = require("TS_CV_Receives")
local B  = require("TS_CV_Browser")
local LN = require("TS_CV_Lanes")
-- Its own "Run when REAPER starts" block and command id, separate from
-- ChannelView's, so either can be on without the other.
local SU = require("TS_CV_Startup").make("ChannelView TCP", "TS_ChannelView_TCP.lua",
                                         "channelview_tcp_cmd")

W.attach(ImGui); CH.attach(ImGui); TM.attach(ImGui); IC.attach(ImGui); TBm.attach(ImGui)
DR.attach(ImGui)
EN.attach(ImGui); SD.attach(ImGui); RV.attach(ImGui); B.attach(ImGui); LN.attach(ImGui)
-- Asked for while the action context is still this script's, as
-- ChannelView does.
SU.init()
-- The Channel panel's record-input menu lives in TS_CV_Inputs where that
-- module exists; it needs ImGui like everything else it draws with.
do
  local ok, IN = pcall(require, "TS_CV_Inputs")
  if ok and type(IN) == "table" and IN.attach then IN.attach(ImGui) end
end

-- NOTE ON Begin/End PAIRING: as in TS_ChannelView.lua, End() and
-- EndChild() are called only when the matching Begin returned true.

-- ---------------------------------------------------------------------
-- settings
-- ---------------------------------------------------------------------

local function ext_get(k, default)
  local v = reaper.GetExtState(C.TCP_EXT_SECT, k)
  if v == "" then return default end
  return v
end
local function ext_set(k, v) reaper.SetExtState(C.TCP_EXT_SECT, k, tostring(v), true) end

-- ChannelView's own settings. Colour and keyboard focus are one choice
-- made once, not one per window.
local function cv_get(k, default)
  local v = reaper.GetExtState(C.EXT_SECT, k)
  if v == "" then return default end
  return v
end

-- Hue and tint are shared by the TS_ tools -- see TS_Palette in
-- TS_ChannelView.lua. Falls back to ChannelView's own keys when the
-- shared ones are empty, so an existing setting carries over.
local function pal_get()
  local h = reaper.GetExtState("TS_Palette", "base_hue")
  local t = reaper.GetExtState("TS_Palette", "tint")
  if h == "" then h = reaper.GetExtState(C.EXT_SECT, "base_hue") end
  if t == "" then t = reaper.GetExtState(C.EXT_SECT, "tint") end
  return tonumber(h), tonumber(t)
end

C.FOCUS_BACK = cv_get("focus_back", "1") == "1"
-- Options (colours, control styles, sizes): the TCP window's own
-- tab, or ChannelView's while it follows it
local VO = require("TS_CV_VisualOptions")
VO.load(false)
VO.apply("tcp")
VO.attach(ImGui)
CH.group_looks = function() VO.show("tcp", "faders") end

-- View options that mean the same thing in both windows live in
-- ChannelView's own keys: one setting, both windows follow it.
C.SHOW_VALUES     = cv_get("show_values", C.SHOW_VALUES and "1" or "0") == "1"
C.WHEEL_CONTROLS  = cv_get("wheel_controls", "1") == "1"
C.set_channel_w(cv_get("channel_w", tostring(C.CHANNEL_W_DEFAULT)))
C.TCP_INDENT_FOLDERS = ext_get("indent", C.TCP_INDENT_FOLDERS and "1" or "0") == "1"
C.TCP_INDENT      = tonumber(ext_get("indent_px", "")) or C.TCP_INDENT
C.TCP_LANES       = ext_get("lanes", C.TCP_LANES and "1" or "0") == "1"
C.TCP_STATE_CHIPS = ext_get("chips", C.TCP_STATE_CHIPS and "1" or "0") == "1"
C.TCP_ALWAYS      = ext_get("always", C.TCP_ALWAYS)
C.TCP_PDC         = ext_get("pdc", C.TCP_PDC and "1" or "0") == "1"
-- the rows in the track's colour at ChannelView's background strengths
-- (its fader menu ▸ Background / Group looks), or plain
local TCP_TINT    = ext_get("tint", "1") == "1"
C.TCP_PANEL_H     = tonumber(ext_get("panel_h", C.TCP_PANEL_H)) or C.TCP_PANEL_H
local dock_id     = tonumber(ext_get("dock", "0")) or 0

-- The two toolbars are action bars (TS_CV_Drawers) like ChannelView's
-- drawers: whichever bar is in the "TCP by the ruler" place, and the one in
-- "TCP by the transport" -- the space between the bottom of the arrange
-- view and the bottom of the window. Built and arranged in Organise
-- actions, which opens in the toolbars script from here.
-- Two more over and under the overview's column while it's on (Pro):
-- "TCP over the overview" and "TCP under the overview", the TCP's two
-- then stopping where the rows end.
local TB, TB2, TB3, TB4
local function bind_bars()
  local a = DR.ensure("tcp1", "TCP toolbar")
  local b = DR.ensure("tcp2", "TCP transport toolbar")
  local pro = require("TS_CV_Edition").PRO
  local c = pro and DR.ensure("tcp3", "Overview toolbar") or nil
  local d = pro and DR.ensure("tcp4", "Overview footer toolbar") or nil
  TB, TB2, TB3, TB4 = a.tb, b.tb, c and c.tb, d and d.tb
end
DR.load()
DR.organise = function() DR.request_organiser() end
-- a bar moved or switched from here: show whichever bars are here now
DR.on_change = bind_bars
bind_bars()

local ctx = ImGui.CreateContext(C.TCP_WIN_TITLE)
local small_font = ImGui.CreateFont("sans-serif")
ImGui.Attach(ctx, small_font)
W.set_meter_font(small_font)

local app = {
  rows    = {},
  geom    = nil,
  win     = nil,     -- last frame's window rect, for placing the flyout
  anchor  = nil,     -- guid of the last plain click, for shift ranges
  drag    = nil,     -- { track, guid } while a row is being dragged
  resize  = nil,     -- { tracks, h0, my0, scale } while an edge is dragged
  fly     = nil,     -- { track, guid } whose channel panel is open
  suppress = nil,    -- guid whose next click is the tail of a double-click
  open_settings = false,
  overflow = {},
  last_poll = 0,
  first_sel = nil,
  scroll_to = nil,   -- a track newly selected: brought into view
}

-- ---------------------------------------------------------------------
-- keeping up with ChannelView
-- ---------------------------------------------------------------------

-- Hue and Tint are shared settings, and either window can change
-- them, so both look twice a second. ExtState is a string lookup; this
-- costs nothing worth measuring.
local function poll_shared(now)
  if now - app.last_poll < 0.5 then return end
  app.last_poll = now
  if VO.poll() then
    VO.apply("tcp")
  elseif VO.follows("tcp") then
    local h, t = pal_get()
    C.apply_colour(h or C.BASE_HUE, t or C.TINT)
  end
  C.FOCUS_BACK = cv_get("focus_back", "1") == "1"
  C.SHOW_VALUES = cv_get("show_values", "1") == "1"
  C.WHEEL_CONTROLS = cv_get("wheel_controls", "1") == "1"
  -- the rows' settings, set in Options
  TCP_TINT = ext_get("tint", "1") == "1"
  C.TCP_INDENT_FOLDERS = ext_get("indent", C.TCP_INDENT_FOLDERS and "1" or "0") == "1"
  C.TCP_INDENT = tonumber(ext_get("indent_px", "")) or C.TCP_INDENT
  C.TCP_ALWAYS = ext_get("always", C.TCP_ALWAYS)
  C.TCP_STATE_CHIPS = ext_get("chips", C.TCP_STATE_CHIPS and "1" or "0") == "1"
  TO.reload_fader_defaults()        -- ChannelView may have changed them
  C.set_channel_w(cv_get("channel_w", tostring(C.CHANNEL_W_DEFAULT)))
end

-- The channel panel follows the selection once it's open: select a
-- track (here, in the arrange view or anywhere else) and the panel shows
-- that one. It never OPENS on selection -- that takes a click on an
-- already-selected track. Only a CHANGE of first-selected track moves
-- it, and an empty selection leaves it where it is.
local function follow_selection()
  local first = reaper.GetSelectedTrack2(0, 0, true)
  if first == app.first_sel then return end
  app.first_sel = first
  -- selected anywhere (the mixer, a control surface...): into view, as
  -- ChannelView's mixer view does
  app.scroll_to = first
  -- the overview opens the newly selected track's row (after the rows
  -- are placed, below)
  app.ov_follow = first
  if app.fly and first and first ~= app.fly.track then
    app.fly = { track = first, guid = reaper.GetTrackGUID(first) }
  end
end

-- ---------------------------------------------------------------------
-- selection
-- ---------------------------------------------------------------------

-- The mixer's rules, in the TCP's order: plain click selects just this
-- one, ctrl adds or removes, shift takes everything from the last plain
-- click to this one -- among the tracks you can see.
local function click_select(e, mods)
  local ctrl  = (mods & ImGui.Mod_Ctrl) ~= 0 or (mods & ImGui.Mod_Super) ~= 0
  local shift = (mods & ImGui.Mod_Shift) ~= 0
  if ctrl then
    local on = G.is_selected(e.track)
    reaper.SetTrackSelected(e.track, not on)
    if not on then app.anchor = e.guid end
  elseif shift and app.anchor and not e.master then
    local range = AR.range(app.rows, app.anchor, e.guid)
    if range then
      reaper.Main_OnCommand(40297, 0)          -- Track: Unselect all tracks
      for _, tr in ipairs(range) do reaper.SetTrackSelected(tr, true) end
    else
      reaper.SetOnlyTrackSelected(e.track)
      app.anchor = e.guid
    end
  else
    reaper.SetOnlyTrackSelected(e.track)
    -- Last touched, as a click in REAPER's own panel makes it: inserts
    -- and a good many actions go by it.
    reaper.Main_OnCommand(40914, 0)            -- first selected is last touched
    app.anchor = e.guid
  end
  -- And the tracks become the context, as they do for a click in REAPER's
  -- own panel: without it the arrange view keeps it, and Insert FX and
  -- the like look for selected items instead.
  FO.tracks_next()
  reaper.UpdateArrange()
end

-- the overview (Pro): its functions after the patch bay's, whose
-- docker drag it shares
local OVW = { mod = nil, widened = 0, row_w = nil, first = nil, next_try = nil }

local function on_click(e)
  local mods = ImGui.GetKeyMods(ctx)
  local was_open = app.fly and app.fly.guid == e.guid
  local was_sel  = G.is_selected(e.track)
  click_select(e, mods)
  if mods ~= 0 then return end
  -- in the overview a click opens the row instead (TS_CV_Overview)
  if OVW.on() then OVW.mod.open_row(e, app.geom, app.rows) return end
  -- The panel: the first click on a track only selects it. A click on a
  -- track that was ALREADY selected opens its panel -- or closes it, if
  -- that's the track it's showing.
  if not was_sel then return end
  if was_open then
    app.fly = nil
  else
    app.fly = { track = e.track, guid = e.guid }
  end
  app.first_sel = reaper.GetSelectedTrack2(0, 0, true)
end

local function selected_or(track)
  if G.is_selected(track) and G.count() > 1 then
    local out = {}
    for i = 0, G.count() - 1 do out[#out + 1] = reaper.GetSelectedTrack2(0, i, true) end
    return out
  end
  return { track }
end

-- ---------------------------------------------------------------------
-- one row
-- ---------------------------------------------------------------------

-- Record monitoring's three states, as the Channel panel shows them.
local TCP_MON = {
  [0] = { col = nil,        tip = "Monitoring off" },
  [1] = { col = "mon_on",   tip = "Monitoring input" },
  [2] = { col = "mon_auto", tip = "Monitoring auto (input while stopped)" },
}

local FOLDER_ICON = { [0] = "folder_full", [1] = "folder_collapsed", [2] = "folder_hidden" }
local FOLDER_TIP  = {
  [0] = "Collapse folder",
  [1] = "Hide children",
  [2] = "Expand folder",
}

local function fit(ctx, text, w)
  local tw = ImGui.CalcTextSize(ctx, text)
  if tw <= w then return text, tw end
  local n = #text
  while n > 1 do
    n = n - 1
    local t = text:sub(1, n) .. "."
    tw = ImGui.CalcTextSize(ctx, t)
    if tw <= w then return t, tw end
  end
  return "", 0
end

-- A track's plugin delay compensation: what its FX chain delays it by, in
-- samples, as REAPER last measured it (the latency it actually applies,
-- else what the plugins report). Read a few times a second, not every
-- frame. 0 for a track with no plugins.
local pdc_cache = {}
local function track_pdc(tr, guid, now)
  local c = pdc_cache[guid]
  if c and now - c.t < 0.4 then return c.v end
  local v = 0
  if reaper.TrackFX_GetCount(tr) > 0 then
    for _, k in ipairs({ "chain_pdc_actual", "chain_pdc_reporting" }) do
      local ok, s = reaper.TrackFX_GetNamedConfigParm(tr, 0, k)
      local n = ok and tonumber(s)
      if n then v = math.max(0, math.floor(n + 0.5)) break end
    end
  end
  pdc_cache[guid] = { t = now, v = v }
  return v
end

-- The sample rate samples are counted at: the project's own when it sets
-- one, else the audio device's.
local function srate()
  if reaper.GetSetProjectInfo(0, "PROJECT_SRATE_USE", 0, false) > 0 then
    local sr = reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false)
    if sr and sr > 0 then return sr end
  end
  local ok, s = reaper.GetAudioDeviceInfo("SRATE")
  return (ok and tonumber(s)) or 48000
end

local function draw_row_inner(dl, e, x, w, now)
  local tr   = e.track
  local y0   = e.y
  local h    = e.h
  local y1   = y0 + h
  local ix   = x + (C.TCP_INDENT_FOLDERS and e.depth * C.TCP_INDENT or 0)
  local rw   = math.max(1, x + w - ix)
  local col  = U.track_colour(tr, 0xff)
  if e.master and not col then col = 0x8a90a0ff end
  local sel  = G.is_selected(tr)
  local base = col or C.COL.header_bg
  local body_l = ix + C.TCP_STRIP_W

  -- Frame. One pixel short at the bottom, so neighbouring rows read as
  -- separate things with the window colour between them.
  -- The row's body in the track's colour at its group's strength
  -- (ChannelView's Group looks ▸ Background), as the mixer strips are.
  local row_bg = sel and C.COL.header_bg or C.COL.panel_bg
  local tint = (TCP_TINT and not e.master) and TO.track_tint(tr) or 0
  if tint > 0 and col then row_bg = U.tint_readable(row_bg, col, tint) end
  -- (Options' corner rounding for track panels, C.TCP_RR)
  local rr = math.min(C.TCP_RR or 0, (y1 - 1 - y0) * 0.5)
  ImGui.DrawList_AddRectFilled(dl, ix, y0, x + w, y1 - 1, row_bg, rr)
  -- the colour strip: the left of the row's own rounded shape (a strip
  -- only a few pixels wide can't take a rounding wider than itself)
  ImGui.DrawList_PushClipRect(dl, ix, y0, body_l, y1 - 1, true)
  ImGui.DrawList_AddRectFilled(dl, ix, y0, x + w, y1 - 1, base, rr)
  ImGui.DrawList_PopClipRect(dl)
  if e.env > 1 then
    -- Envelope lanes belong to the track: the colour carries on down
    -- beside them, faintly, the way REAPER's own panel does it.
    ImGui.DrawList_AddRectFilled(dl, ix, y1, ix + 3, y1 + e.env - 1,
      U.with_alpha(base, 0x77), 0)
  end
  -- (with the overview on, round the whole strip instead: track_overlays)
  if sel and not app.ov_on then
    local oc = U.sel_colour(C.SEL_OUTLINE, col, C.COL.strip_sel)
    ImGui.DrawList_AddRect(dl, ix + 0.5, y0 + 0.5, x + w - 0.5, y1 - 1.5, oc, rr, 0, 1.0)
  end
  if app.fly and app.fly.guid == e.guid then
    -- The row whose panel is open gets a notch on the right edge,
    -- pointing out at the panel beside it.
    local my = y0 + (h - 1) * 0.5
    local nh = math.min(6, (h - 1) * 0.5)
    ImGui.DrawList_AddTriangleFilled(dl, x + w, my - nh, x + w, my + nh,
      x + w - nh, my, C.COL.accent)
  end

  -- The whole row is one button, submitted first so the folder icon,
  -- the chips and the edge handle on top of it take their own clicks.
  ImGui.SetCursorScreenPos(ctx, ix, y0)
  W.allow_overlap(ctx)
  local pressed = ImGui.InvisibleButton(ctx, "tcprow" .. e.guid, rw, math.max(1, h - 1),
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then TM.open_context(tr) end
  if hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then
    app.suppress = e.guid
    if not e.master then TM.open_rename(tr) end
  end
  if not e.master and not app.drag and not app.resize
     and ImGui.IsItemActive(ctx) and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    -- x and y are output slots in the Lua API and are passed as nil;
    -- the button is the fourth argument.
    local _, dy = ImGui.GetMouseDragDelta(ctx, nil, nil, ImGui.MouseButton_Left)
    if math.abs(dy) >= C.DRAG_THRESHOLD then app.drag = { track = tr, guid = e.guid } end
  end
  if pressed and not app.drag and ImGui.IsMouseReleased(ctx, ImGui.MouseButton_Left) then
    if app.suppress == e.guid then app.suppress = nil else on_click(e) end
  end

  -- Contents.
  local pad = C.TCP_PAD
  local cl  = body_l + pad
  local cr  = x + w - pad - ((app.fly and app.fly.guid == e.guid) and 5 or 0)
  local _, th = ImGui.CalcTextSize(ctx, "Ag")

  if C.TCP_ICONS then
    -- A fixed column, reserved on every row whether or not the track has
    -- an icon, so the meters all end at the same place.
    local col_w = C.TCP_ICON_MAX
    local raw = IC.path_of(tr)
    local s = math.min(h - 1 - pad * 2, col_w)
    if raw and s >= 12 then
      IC.draw(ctx, dl, raw, cr - col_w + (col_w - s) * 0.5, y0 + (h - 1 - s) * 0.5, s, s)
    end
    cr = cr - col_w - pad
  end

  -- Fixed item lanes: a play button and name per lane, level with each
  -- lane. The column is kept on every row while any track uses fixed
  -- lanes, so the meters stay one width. (With the overview on they're at
  -- its far right instead, against the arrange view: lane_column)
  if app.any_lanes and not app.ov_on then
    local lw = C.TCP_LANE_W
    if LN.is_fixed(tr) and LN.count(tr) > 0 then
      ImGui.DrawList_AddLine(dl, cr - lw - 2.5, y0 + 2, cr - lw - 2.5, y1 - 3,
        C.COL.panel_border, 1.0)
      LN.draw(ctx, dl, tr, e, cr - lw, cr, e.guid)
    end
    cr = cr - lw - pad - 3
  end

  -- Where the name and the meter go. A row tall enough gets both at the
  -- top, the way REAPER lays its own panel out; a short one keeps the
  -- name and lets the meter shrink to a line along the bottom; one too
  -- short for both keeps the name alone -- the name is the minimum,
  -- since a meter you can't put a name to says nothing.
  local name_y, meter_y, meter_h
  if h - 1 >= pad + th + 3 + C.TCP_METER_H + pad then
    name_y  = y0 + pad
    meter_y = name_y + th + 3
    meter_h = C.TCP_METER_H
  elseif h - 1 >= th + C.TCP_METER_THIN + 4 then
    meter_h = C.TCP_METER_THIN
    meter_y = y1 - 2 - meter_h
    name_y  = y0 + math.max(1, (meter_y - y0 - th) * 0.5)
  else
    name_y = y0 + (h - 1 - th) * 0.5
  end
  -- Clip the contents to the row: at REAPER's smallest heights the name
  -- is taller than the row it sits in.
  ImGui.DrawList_PushClipRect(dl, ix, y0, x + w, y1 - 1, true)

  if name_y then
    local nl = cl
    if e.folder then
      local isz = math.min(th + 2, 16)
      local fx, fy = cl - 1, name_y + (th - isz) * 0.5
      ImGui.SetCursorScreenPos(ctx, fx, fy)
      if ImGui.InvisibleButton(ctx, "tcpfold" .. e.guid, isz, isz) then
        TO.cycle_folder(tr)
      end
      local ihov = ImGui.IsItemHovered(ctx)
      if ihov then
        ImGui.DrawList_AddRectFilled(dl, fx, fy, fx + isz, fy + isz, C.COL.knob_body_hi, 2.0)
      end
      local m = TO.folder_mode(tr)
      W.ICONS[FOLDER_ICON[m]](dl, fx, fy, isz, ihov and C.COL.icon_hot or C.COL.icon)
      W.tip(ctx, "tcpfold" .. e.guid, FOLDER_TIP[m], ihov, false)
      nl = nl + isz + 4
    end

    -- State chips, right to left, only while on. Each one turns its
    -- state back off -- through the gang, like every other state write.
    local chip_r = cr
    -- Automation: the "+" at the far right of the name line, always
    -- there. Opens the lane menu -- the track's own envelopes and every
    -- plugin's parameters.
    do
      local ps = math.min(C.TCP_CHIP, th + 1)
      chip_r = chip_r - ps
      ImGui.SetCursorScreenPos(ctx, chip_r, name_y + (th - ps) * 0.5)
      if W.icon_button(ctx, "tcpauto" .. e.guid, "plus", ps, false,
          "Add lane") then
        EN.open_menu(tr)
      end
      chip_r = chip_r - 4
    end
    -- Monitoring, record arm, mute and solo, left to right (placed right
    -- to left here, so solo first). Each one
    -- shown has a place of its own that every row keeps, whether the
    -- button is drawn or not, so they line up down the panel: one set to
    -- Always is drawn on every row; the others (with "while on") only
    -- while they're on. The master has no monitoring or record arm and
    -- leaves their places empty. Mute, solo and record arm swipe -- press
    -- one and drag down the column -- the same as the mixer's, and every
    -- write goes through the gang.
    do
      local cs = math.min(C.TCP_CHIP, th + 1)
      local cy = name_y + (th - cs) * 0.5
      local always = C.TCP_ALWAYS
      local function slot(k, on, draw)
        local a = always:find(k, 1, true) ~= nil
        if not (a or C.TCP_STATE_CHIPS) then return end
        chip_r = chip_r - cs
        if a or on then draw(chip_r) end
        chip_r = chip_r - 3
      end
      local function two_state(id, text, icon, key, col, tip, kind)
        local on = CH.read(tr, key) > 0.5
        slot(id:sub(4, 4), on, function(bx)
          local _, dbl, want
          if icon then
            _, dbl, want = W.state_icon(ctx, id .. e.guid, icon, bx, cy, cs, cs, on, col, tip, kind)
          else
            _, dbl, want = W.state_button(ctx, id .. e.guid, text, bx, cy, cs, cs, on, col, tip, kind)
          end
          if dbl then G.set(tr, key, 0)
          elseif want ~= nil then G.set(tr, key, want and 1 or 0) end
        end)
      end
      two_state("tcpS", "S", nil, "I_SOLO", C.COL.solo_on, "Solo", "solo")
      two_state("tcpM", "M", nil, "B_MUTE", C.COL.mute_on, "Mute", "mute")
      if e.master then
        slot("R", false, function() end)
        slot("I", false, function() end)
      else
        two_state("tcpR", nil, "record", "I_RECARM", C.COL.rec_on, "Record arm", "rec")
        local mon = math.floor(CH.read(tr, "I_RECMON")) % 3
        slot("I", mon > 0, function(bx)
          local m = TCP_MON[mon]
          local hit, dbl = W.state_icon(ctx, "tcpI" .. e.guid, "speaker", bx, cy, cs, cs,
            mon > 0, m.col and C.COL[m.col] or nil, m.tip .. "\nClick: cycle")
          if dbl then G.set(tr, "I_RECMON", 0)
          elseif hit then G.set(tr, "I_RECMON", (mon + 1) % 3) end
        end)
      end
    end

    -- The number dim, the name bright -- dim too while muted, so a muted
    -- track reads as one even with the chips turned off.
    local muted = CH.read(tr, "B_MUTE") > 0.5
    local room  = chip_r - 4 - nl
    if room > 8 then
      if e.master then
        local t = fit(ctx, "MASTER", room)
        ImGui.DrawList_AddText(dl, nl, name_y, C.COL.header_text, t)
      else
        local num = tostring(e.num)
        local nw  = ImGui.CalcTextSize(ctx, num)
        local nm  = U.trim(TO.name(tr))
        if nm == "" then nm = "Track " .. e.num end
        if nw + 6 < room then
          ImGui.DrawList_AddText(dl, nl, name_y, C.COL.header_dim, num)
          local t = fit(ctx, nm, room - nw - 6)
          ImGui.DrawList_AddText(dl, nl + nw + 6, name_y,
            muted and C.COL.header_dim or C.COL.header_text, t)
        end
        W.tip(ctx, "tcpname" .. e.guid, num .. "  " .. nm,
          hovered and ImGui.IsMouseHoveringRect(ctx, nl, name_y, chip_r, name_y + th), false)
      end
    end
  end

  -- The meter. Same stores and keys scheme as ChannelView's own meters,
  -- prefixed so the two windows never share a peak hold.
  local mw = cr - cl
  if meter_h and mw > 12 then
    -- Peak only: at this size an RMS hairline is noise, not information.
    local nch = W.meter_channels(tr)
    local lv, pk = {}, {}
    for i = 1, nch do
      local key = "tcp" .. e.guid .. "c" .. i
      lv[i] = U.val2db(U.track_peak(tr, i - 1))
      pk[i] = W.level_peak(key, lv[i], now)
    end
    W.level_meter_h(ctx, dl, cl, meter_y, mw, meter_h, lv, pk, nil)
    local over = hovered and ImGui.IsMouseHoveringRect(ctx, cl, meter_y - 1, cr, meter_y + meter_h + 1)
    local tip = {}
    for i = 1, nch do
      tip[i] = ((nch > 1) and ((i == 1) and "L " or "R ") or "") .. U.db_str(pk[i])
    end
    W.tip(ctx, "tcpmeter" .. e.guid, table.concat(tip, "\n"), over, false)
  end

  -- Its plugin delay, under the meter, when there's any and room for it
  -- (the settings menu turns it on).
  if C.TCP_PDC and meter_h == C.TCP_METER_H and not e.master then
    local spl = track_pdc(tr, e.guid, now)
    if spl > 0 then
      W.push_small(ctx)
      local text = ("PDC %d spl  %.1f ms"):format(spl, spl * 1000 / srate())
      local _, sh = ImGui.CalcTextSize(ctx, text)
      local py = meter_y + meter_h + 2
      if py + sh <= y1 - 2 then
        ImGui.DrawList_AddText(dl, cl, py, C.COL.header_dim, (fit(ctx, text, cr - cl)))
      end
      W.pop_small(ctx)
    end
  end
  -- Collisions (Pro): the bands this track shares with the selected one,
  -- along the panel's foot (over a short row's meter line)
  if app.cl_a and tr ~= app.cl_a and not e.master then
    local m = app.cl.mark(tr, app.cl_aname, TO.name(tr))
    if m and not m.none then
      local bh = math.max(3, C.S(5))
      local by = (meter_h == C.TCP_METER_THIN and meter_y) and (meter_y - bh - 1) or (y1 - 1 - bh - 2)
      if by > y0 + 2 then
        app.cl.draw(ImGui, dl, m, body_l, by, x + w - body_l, false)
        W.tip(ctx, "tcpcl" .. e.guid, m.tip,
          hovered and ImGui.IsMouseHoveringRect(ctx, body_l, by - 1, x + w, by + bh + 1), false)
      end
    end
  end
  -- what's left of the row under its name, meter and delay (the
  -- overview's panel glyphs and chain list use it on the open row)
  e.side = { l = cl, r = cr, top = ((meter_h == C.TCP_METER_H) and (meter_y + meter_h + (C.TCP_PDC and th + 2 or 0))
    or ((name_y or y0) + th)) + 6 }

  ImGui.DrawList_PopClipRect(dl)

  -- The bottom edge: drag for height. Submitted last and WITHOUT
  -- allowing overlap, so across the few pixels it shares with the next
  -- row's top, the edge wins. None on the overview's lens rows but the
  -- open one: their heights are the lens's.
  local role = app.ov_roles and app.ov_roles[e.guid]
  if role and role ~= "open" then return end
  local eh = C.TCP_EDGE
  ImGui.SetCursorScreenPos(ctx, ix, y1 - eh * 0.5)
  ImGui.InvisibleButton(ctx, "tcpedge" .. e.guid, rw, eh)
  local ehov, eact = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
  if ehov or eact then ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeNS) end
  if ImGui.IsItemActivated(ctx) then
    local _, my = ImGui.GetMousePos(ctx)
    -- (the open row: just it, whatever's selected)
    app.resize = { tracks = role and { tr } or selected_or(tr), h0 = e.tcph, my0 = my,
                   scale = (app.geom and app.geom.scale) or 1, last = e.tcph }
  end
  if eact and app.resize then
    local _, my = ImGui.GetMousePos(ctx)
    local nh = math.max(1, app.resize.h0 + (my - app.resize.my0) / app.resize.scale)
    if math.abs(nh - app.resize.last) >= 1 then
      AR.set_height(app.resize.tracks, nh)
      app.resize.last = nh
    end
  end
  if ImGui.IsItemDeactivated(ctx) then app.resize = nil end
  if ehov and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then
    AR.set_height(role and { tr } or selected_or(tr), 0)
  end
  W.tip(ctx, "tcpedge" .. e.guid,
    "Resize", ehov and not eact, false)
end

-- A tinted row's buttons, meter slot and lines in shades of its colour
-- (W.push_tinted), for the length of its draw.
local function draw_row(dl, e, x, w, now)
  local tr = e.track
  local col = U.track_colour(tr, 0xff)
  local tint = (TCP_TINT and not e.master and col) and TO.track_tint(tr) or 0
  local saved
  if tint > 0 then
    local row_bg = G.is_selected(tr) and C.COL.header_bg or C.COL.panel_bg
    saved = W.push_tinted(U.tint_readable(row_bg, col, tint), col)
  end
  draw_row_inner(dl, e, x, w, now)
  W.pop_tinted(saved)
end

-- ---------------------------------------------------------------------
-- the track area
-- ---------------------------------------------------------------------

-- The automation lanes under a track, each level with its own lane in
-- the arrange view: the envelope's I_TCPY / I_TCPH are relative to the
-- track's top, in REAPER's pixels, exactly as the track's are relative to
-- the arrange view's.
local function draw_lanes(dl, e, x, w, top, bot)
  local s = (app.geom and app.geom.scale) or 1
  local ix = x + (C.TCP_INDENT_FOLDERS and e.depth * C.TCP_INDENT or 0)
  local base = U.track_colour(e.track, 0xff) or C.COL.header_bg
  for _, L in ipairs(EN.lanes(e.track, e.tcph)) do
    local ly, lh = e.y + L.tcpy * s, L.tcph * s
    if ly + lh > top and ly < bot and lh >= 4 then
      L.scale = s
      EN.draw_lane(ctx, dl, e.track, L, ix, ly, x + w, lh, base, e.guid .. ":" .. L.idx)
    end
  end
end

-- Folder borders (Options: Folder borders, and their width, C.fold_bw):
-- each folder framed round its tracks' panels, from its row to its last
-- shown track -- along the top in the folder's colour, along the foot in
-- the last track's (as the mixer's bars are: the folder's first, the
-- last track's last), down the right from one to the other. Not the
-- left, where the rows' colour strips already separate the tracks. A
-- folder inside another is framed a little further in. Drawn in a child
-- of its own laid over the rows, taking no input.
-- With the overview on (`ovw` its width), a selected track's outline
-- goes round its whole strip -- its panel and its row in the overview --
-- rather than round the panel alone.
local function track_overlays(x, w, ovw, top, h)
  local bw = C.fold_bw()
  if bw <= 0 and ovw <= 0 then return end
  local rows, g = app.rows, app.geom
  local cut = g and (g.top + (g.pin or 0)) or top
  ImGui.SetCursorScreenPos(ctx, x, top)
  if ImGui.BeginChild(ctx, "tcpfolders", math.max(1, w + ovw), math.max(1, h), 0,
      ImGui.WindowFlags_NoInputs | ImGui.WindowFlags_NoBackground
      | ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse) then
    local dl = ImGui.GetWindowDrawList(ctx)
    local n = #rows
    if ovw > 0 then
      for _, e in ipairs(rows) do
        if e.visible and G.is_selected(e.track) then
          local col = U.track_colour(e.track, 0xff)
          if e.master and not col then col = 0x8a90a0ff end
          local oc = U.sel_colour(C.SEL_OUTLINE, col, C.COL.strip_sel)
          local ix = x + (C.TCP_INDENT_FOLDERS and e.depth * C.TCP_INDENT or 0)
          local rr = math.min(C.TCP_RR or 0, (e.h - 1) * 0.5)
          ImGui.DrawList_PushClipRect(dl, x, e.pinned and top or math.max(top, cut), x + w + ovw, top + h, true)
          -- (two rounded shapes, the row's and the overview's, their
          -- corners meeting where the row ends)
          -- (in a folder with its borders on, the row's right edge runs
          -- down the outermost folder's bar rather than beside it)
          local rx = x + w - 0.5
          if bw > 0 and ((e.depth or 0) > 0 or e.folder) then rx = x + w - 1 - bw * 0.5 end
          ImGui.DrawList_AddRect(dl, ix + 0.5, e.y + 0.5, rx, e.y + e.h - 1.5, oc, rr, 0, 1.0)
          ImGui.DrawList_AddRect(dl, x + w + 1.5, e.y + 0.5, x + w + ovw - 1.5, e.y + e.h - 1.5, oc, rr, 0, 1.0)
          ImGui.DrawList_PopClipRect(dl)
        end
      end
    end
    for i = 1, (bw > 0) and n or 0 do
      local e = rows[i]
      if e.folder and e.h > 0 and not e.pinned then
        local last = nil
        for j = i + 1, n do
          local c = rows[j]
          if c.depth <= e.depth or c.master then break end
          if c.h > 0 then last = c end
        end
        local bot = last and (last.y + last.h + last.env) or nil
        if bot and bot > cut and e.y < top + h then
          local d = e.depth or 0
          local inset = 1 + d * (bw + 2)
          local y0, y1 = e.y + inset - 1, bot - inset - 1
          local xj = x + (C.TCP_INDENT_FOLDERS and d * C.TCP_INDENT or 0)
          local xl = xj + C.TCP_STRIP_W
          local xr = x + w - inset
          local c0 = U.track_colour(e.track, 0xff) or C.COL.header_bg
          local c1 = U.track_colour(last.track, 0xff) or c0
          -- its corners rounded: the top joined on the left to the folder's
          -- own colour strip, turning down into the right side, and the
          -- foot turning up into it
          local r = math.min(math.max(bw * 2 + 2, C.TCP_RR or 0), (y1 - y0) * 0.5)
          local rc = r - bw * 0.5
          local HP = math.pi * 0.5
          ImGui.DrawList_PushClipRect(dl, x, math.max(top, cut), x + w, top + h, true)
          ImGui.DrawList_AddRectFilled(dl, xj + r, y0, xr - r, y0 + bw, c0)
          ImGui.DrawList_AddRectFilled(dl, xl, y1 - bw, xr - r, y1, c1)
          ImGui.DrawList_AddRectFilledMultiColor(dl, xr - bw, y0 + r, xr, y1 - r, c0, c0, c1, c1)
          ImGui.DrawList_PathArcTo(dl, xj + r, y0 + r, rc, math.pi, math.pi + HP, 8)
          ImGui.DrawList_PathStroke(dl, c0, 0, bw)
          ImGui.DrawList_PathArcTo(dl, xr - r, y0 + r, rc, -HP, 0, 8)
          ImGui.DrawList_PathStroke(dl, c0, 0, bw)
          ImGui.DrawList_PathArcTo(dl, xr - r, y1 - r, rc, 0, HP, 8)
          ImGui.DrawList_PathStroke(dl, c1, 0, bw)
          ImGui.DrawList_PopClipRect(dl)
        end
      end
    end
    ImGui.EndChild(ctx)
  end
end

-- With the overview on, the fixed lanes' controls in a column of their own
-- at its far right, against the arrange view, each level with its lane
local function lane_column(cx, cw, top, h)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.DrawList_AddLine(dl, cx + 0.5, top, cx + 0.5, top + h, C.COL.panel_border, 1.0)
  for pass = 1, 2 do
    for _, e in ipairs(app.rows) do
      if e.visible and e.h > 0 and (pass == 2) == (e.pinned == true)
         and LN.is_fixed(e.track) and LN.count(e.track) > 0 then
        ImGui.PushClipRect(ctx, cx, math.max(top, e.clip_top or top), cx + cw, top + h, true)
        LN.draw(ctx, dl, e.track, e, cx + 4, cx + cw - 4, e.guid)
        ImGui.PopClipRect(ctx)
      end
    end
  end
end

-- `ovw`: the overview's column right of the rows (Pro), 0 without it
local function track_area(x, top, w, h, now, ovw)
  local g = app.geom
  ovw = ovw or 0
  app.ov_on = ovw > 0
  local ok = ImGui.BeginChild(ctx, "tcptracks", w + ovw, h, 0,
    ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse)
  if not ok then return end
  local dl = ImGui.GetWindowDrawList(ctx)

  -- The empty space: click to deselect, double-click for a new track,
  -- right-click for the insert menu. First, so every row is on top.
  ImGui.SetCursorScreenPos(ctx, x, top)
  W.allow_overlap(ctx)
  local bg_pressed = ImGui.InvisibleButton(ctx, "tcpbg", math.max(1, w), math.max(1, h),
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local bg_hov = ImGui.IsItemHovered(ctx)
  if bg_hov and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then
    TO.insert_new(nil)
  elseif bg_pressed and ImGui.IsMouseReleased(ctx, ImGui.MouseButton_Left) and not app.drag then
    reaper.Main_OnCommand(40297, 0)          -- Track: Unselect all tracks
    app.anchor, app.fly = nil, nil
    reaper.UpdateArrange()
  end
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then TM.open_insert(nil) end
  -- the divider with the overview, before the rows so it takes the pointer
  if ovw > 0 then OVW.divider(x, w, top, h) end

  local last_bottom = g.top
  for _, e in ipairs(app.rows) do
    if e.h > 0 then last_bottom = math.max(last_bottom, e.y + e.h + e.env) end
  end
  -- The pinned tracks (the master, and any pinned to the top: REAPER
  -- 7.83+) in their band at the top, drawn last; the rest scroll under
  -- it, shown (and clickable) only below it.
  for pass = 1, 2 do
    for _, e in ipairs(app.rows) do
      if e.visible and (pass == 2) == (e.pinned == true) then
        ImGui.PushClipRect(ctx, x, math.max(top, e.clip_top or top), x + w, top + h, true)
        draw_row(dl, e, x, w, now)
        if e.env > 1 then draw_lanes(dl, e, x, w, top, top + h) end
        ImGui.PopClipRect(ctx)
      end
    end
  end
  -- the overview's column: a row clicked there selects its track and opens
  if ovw > 0 and OVW.mod then
    -- (the lanes' controls at its far right, against the arrange view)
    local lcw = app.any_lanes and (C.TCP_LANE_W + 8) or 0
    if lcw > 0 then lane_column(x + w + ovw - lcw, lcw, top, h) end
    local e = OVW.mod.draw(ctx, app.rows, x + w, ovw - lcw, top, top + h, g, now)
    if e then
      click_select(e, 0)
      OVW.mod.open_row(e, g, app.rows)
    end
    -- the open row's own side: which panels it shows, and its chain
    OVW.mod.draw_side(ctx, app.rows, now)
  end
  -- the folders, framed round their tracks' panels; the selected tracks'
  -- outlines round their whole strips while the overview is on
  track_overlays(x, w, ovw, top, h)

  -- The "+" tile, under the last track while there's room for it.
  local ay = last_bottom + 4
  if ay + C.TCP_ADD_H < top + h and ay > top - C.TCP_ADD_H then
    ImGui.SetCursorScreenPos(ctx, x + 4, ay)
    if W.dashed_plus(ctx, "tcpadd", math.max(8, w - 8), C.TCP_ADD_H,
        "Add track") then
      TM.open_insert(nil)
    end
  end

  -- Reordering: a marker at the gap under the pointer, or an outline on
  -- the row a drop would go INTO (as its children); the move on release.
  if app.drag then
    local _, my = ImGui.GetMousePos(ctx)
    local before, ly, into = AR.drop_target(app.rows, my, reaper.CountTracks(0))
    if into and not TO.can_nest_into(app.drag.track, into.track) then into = nil end
    if into then
      ImGui.DrawList_AddRect(dl, x + 1, into.y + 0.5, x + w - 1, into.y + into.h - 1,
        C.COL.drop_marker, 0, 0, 3.0)
      local nm = TO.name(into.track)
      ImGui.SetTooltip(ctx, "Into " .. (nm ~= "" and nm or ("Track " .. into.num)))
    elseif ly then
      ImGui.DrawList_AddRectFilled(dl, x + 2, ly - 1.5, x + w - 2, ly + 1.5,
        C.COL.drop_marker, 1.0)
    end
    if ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then
      app.drag = nil
    elseif not ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
      if reaper.ValidatePtr2(0, app.drag.track, "MediaTrack*") then
        if into then
          if reaper.ValidatePtr2(0, into.track, "MediaTrack*") then
            TO.nest_tracks(app.drag.track, into.track)
          end
        elseif before then
          TO.move_tracks(app.drag.track, before)
        end
      end
      app.drag = nil
    end
  end

  -- The wheel belongs to the arrange view: the TCP has no scroll of its
  -- own, it shows whatever the arrange view is showing. Ctrl+wheel is
  -- vertical zoom, as over REAPER's own track panel.
  if ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_ChildWindows) and not W.wheel_taken() then
    local wheel = ImGui.GetMouseWheel(ctx)
    if wheel ~= 0 then
      local mods = ImGui.GetKeyMods(ctx)
      if (mods & ImGui.Mod_Ctrl) ~= 0 or (mods & ImGui.Mod_Super) ~= 0 then
        reaper.Main_OnCommand(wheel > 0 and 40111 or 40112, 0)  -- View: Zoom in/out vertical
      elseif ovw > 0 and OVW.mod.open_guid() then
        -- the overview with a row open: the wheel steps from row to row
        OVW.mod.step(app.rows, g, wheel > 0 and -1 or 1)
      else
        AR.scroll(-wheel * C.TCP_WHEEL_PX)
      end
    end
  end

  -- Every row moved the cursor by hand; this is the item that makes
  -- that legitimate. See W.child_skipped.
  ImGui.SetCursorScreenPos(ctx, x, top)
  ImGui.Dummy(ctx, 0, 0)
  ImGui.EndChild(ctx)
end

-- ---------------------------------------------------------------------
-- the patch bay (Pro): a column left of the rows
-- ---------------------------------------------------------------------
-- It opens from the chip a ½ s rest on the window's left edge brings up,
-- as ChannelView's mixer bay does, or from its toggle action; pinned, it
-- opens again next time. Docked, the docker widens by its width so the
-- rows keep theirs: the arrange view moves over. A script has no way to
-- set a docker's width, but REAPER takes a drag of the docker's own edge
-- (mouse messages to the docker, the pointer moved along with them and
-- put back after). Floating, the window just grows. Closing gives the
-- width back.
local BAY = { mod = nil, w = 0, widened = 0 }
function BAY.pb()
  if BAY.mod == nil then
    BAY.mod = require("TS_CV_Edition").module("TS_CV_PatchBay") or false
    if BAY.mod then
      BAY.mod.attach(ImGui)
      BAY.mod.init({ pin = "patchbay_pinned_tcp", req = "patchbay_toggle_tcp", cmd = "patchbay_toggle_tcp_cmd" })
    end
  end
  return BAY.mod or nil
end

-- The docker's edge that faces the arrange view, dragged by `delta` px
-- (wider when positive). False when not docked beside the arrange view.
function BAY.dock_drag(delta)
  if not (reaper.JS_Window_Find and reaper.JS_WindowMessage_Send and reaper.JS_Mouse_SetPosition) then return false end
  local h = reaper.JS_Window_Find(C.TCP_WIN_TITLE, true)
  local dock = h and reaper.JS_Window_GetParent(h)
  if not dock or reaper.JS_Window_GetTitle(dock) ~= "REAPER_dock" then return false end
  local ok, l, t, r, b = reaper.JS_Window_GetRect(dock)
  local arr = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000)
  local ok2, al, _, ar = reaper.JS_Window_GetRect(arr)
  if not (ok and ok2) then return false end
  local sx, d
  if al >= r - 4 then sx, d = r - 2, delta          -- left of the arrange view: its right edge
  elseif ar <= l + 4 then sx, d = l + 1, -delta     -- right of it: its left edge
  else return false end
  local sy = math.floor((t + b) / 2)
  local cx, cy = reaper.JS_Window_ScreenToClient(dock, sx, sy)
  local px, py = reaper.GetMousePosition()
  local function msg(m, x)
    reaper.JS_Mouse_SetPosition(sx + (x - cx), sy)
    reaper.JS_WindowMessage_Send(dock, m, (m == "WM_LBUTTONUP") and 0 or 1, 0, x, cy)
  end
  msg("WM_MOUSEMOVE", cx)
  msg("WM_LBUTTONDOWN", cx)
  for i = 1, 10 do msg("WM_MOUSEMOVE", cx + math.floor(d * i / 10)) end
  msg("WM_LBUTTONUP", cx + d)
  reaper.JS_Mouse_SetPosition(px, py)
  return true
end

-- Wider by `delta` (narrower when negative): the docker, or a floating
-- window itself (next frame, before its Begin).
function BAY.resize(delta)
  if BAY.dock_drag(delta) then return true end
  if dock_id == 0 and app.win then app.grow = (app.grow or 0) + delta return true end
  return false
end

-- The rows' own width (REAPER's pixels), kept. REAPER keeps the docker's
-- width as it was when it last saved, which can include what the patch
-- bay or the overview added (given back as this closes, but not when
-- REAPER saves first, quitting), so at start the docker goes back to the
-- rows' width before either widens it again. `ww` the window's width,
-- `s` ImGui's units per REAPER pixel. False while it's being put right
-- (nothing else widens the docker meanwhile).
BAY.ROWS_KEY = "rows_w"
BAY.settled, BAY.first, BAY.next_try = false, nil, 0
function BAY.settle(ww, s)
  s = (s and s > 0) and s or 1
  if ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then return BAY.settled end
  local cur = math.floor(ww / s + 0.5)
  if not BAY.settled then
    local now = reaper.time_precise()
    BAY.first = BAY.first or now
    local want = tonumber(ext_get(BAY.ROWS_KEY, ""))
    if dock_id == 0 or not want or math.abs(want - cur) <= 3 then BAY.settled = true return true end
    -- (a moment first: the window's size is the docker's once it's laid out)
    if now < BAY.next_try or now - BAY.first < 0.3 then return false end
    -- (the docker may not be found for the first frames, and a drag can
    -- be lost while REAPER is starting: tried until it's that width, for
    -- a few seconds)
    if now - BAY.first > 5 then BAY.settled = true
    elseif BAY.dock_drag(want - cur) then BAY.next_try = now + 0.5
    else BAY.next_try = now + 0.25 end
    return false
  end
  -- the rows' width as it is: the whole window while nothing's added,
  -- or what was left of it when the overview widened it
  local rows
  if BAY.widened == 0 and OVW.widened == 0 then rows = cur
  elseif BAY.widened == 0 and OVW.widened > 0 and OVW.row_w and OVW.sane then rows = math.floor(OVW.row_w / s + 0.5) end
  if rows and dock_id ~= 0 and rows > 40 then
    local was = tonumber(ext_get(BAY.ROWS_KEY, ""))
    if not was or math.abs(was - rows) > 3 then ext_set(BAY.ROWS_KEY, rows) end
  end
  return true
end

-- Open or closed this frame: widen or give the width back. Not while the
-- button is down (a click outside is closing it, or a cable is in hand).
function BAY.follow(bay)
  if ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then return end
  local open = bay.is_open()
  if open and BAY.widened == 0 then
    local list = {}
    for _, e in ipairs(app.rows) do list[#list + 1] = { track = e.track, num = e.num } end
    BAY.w = bay.tcp_width(list)
    -- -1: couldn't widen; the rows give up the room instead
    BAY.widened = BAY.resize(BAY.w) and BAY.w or -1
  elseif not open and BAY.widened ~= 0 then
    if BAY.widened > 0 then BAY.resize(-BAY.widened) end
    BAY.widened = 0
  end
end

-- The overview (Pro, TS_CV_Overview): every track's plugins right of
-- the rows. On, the docker widens by its width, as for the patch bay;
-- off, the width goes back. Dragging the docker's edge while it's on
-- changes its width, kept for next time.
function OVW.ov()
  if OVW.mod == nil then
    OVW.mod = require("TS_CV_Edition").module("TS_CV_Overview") or false
    if OVW.mod then
      OVW.mod.attach(ImGui, { dir = script_dir, scroll_to = function(tr) app.scroll_to = tr end })
    end
  end
  return OVW.mod or nil
end
function OVW.on()
  local ov = OVW.ov()
  return ov ~= nil and ov.is_on()
end
-- The track menu's Height (TS_CV_TrackMenu TM.height_menu): the
-- overview's steps for the tracks it's for, the one they're at ticked
function OVW.height_menu(ctx, tr, tracks)
  local ov = OVW.mod
  if not ImGui.BeginMenu(ctx, "Height") then return end
  local at = ov.step_at(tr)
  for i, name in ipairs(ov.STEP_NAMES) do
    if ImGui.MenuItem(ctx, name, nil, at == i) then ov.set_step(tracks, i) end
  end
  ImGui.Separator(ctx)
  if ImGui.BeginMenu(ctx, "All tracks") then
    for i, name in ipairs(ov.STEP_NAMES) do
      if ImGui.MenuItem(ctx, name .. "##all") then ov.set_step(ov.all_tracks(), i) end
    end
    ImGui.EndMenu(ctx)
  end
  ImGui.EndMenu(ctx)
end
-- each frame, before the rows: `ww` the window's width, `bw` the patch
-- bay's, `s` ImGui's units per REAPER pixel (they differ with Windows'
-- display scaling); returns the overview column's width (0 when it's
-- off). The docker is dragged, and the width kept, in REAPER's pixels.
function OVW.follow(ww, bw, s)
  s = (s and s > 0) and s or 1
  local ov = OVW.ov()
  if not ov then return 0 end
  OVW.ww, OVW.bw, OVW.s = ww, bw, s
  ov.poll()
  local on, down = ov.is_on(), ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left)
  if on and OVW.widened == 0 and not down then
    -- Just started (the overview left on): the docker may not be found for
    -- the first frames, so a failed widening is tried again for a few
    -- seconds before the rows give up room to it instead.
    local now = reaper.time_precise()
    OVW.first = OVW.first or now
    if now < (OVW.next_try or 0) then return 0 end
    OVW.row_w = ww - bw
    local w = ov.width()
    if BAY.resize(w) then
      OVW.widened, OVW.check = w, now
    elseif now - OVW.first > 3 then
      OVW.widened = -1
    else
      OVW.next_try = now + 0.25
    end
    return 0
  elseif not on and OVW.widened ~= 0 and not down then
    if OVW.widened > 0 then BAY.resize(-OVW.widened) end
    OVW.widened = 0
  end
  if not on then OVW.first, OVW.next_try, OVW.check = nil, nil, nil end
  if not on or OVW.widened == 0 then return 0 end
  if OVW.widened < 0 then return OVW.share_w(ww, bw) end
  local now_w = math.max(0, ww - bw - OVW.row_w)
  local now_n = math.floor(now_w / s + 0.5)
  OVW.sane = now_n >= ov.W_MIN
  if OVW.check then
    -- the docker grown, or the drag lost (REAPER starting, a window
    -- opening): tried again for a few seconds, then the rows give up room
    local now = reaper.time_precise()
    if OVW.sane then OVW.check = nil
    elseif not down and now - OVW.check > 0.5 then
      OVW.check = nil
      if now - (OVW.first or now) < 5 then OVW.widened, OVW.next_try = 0, 0
      else OVW.widened = -1 end
    end
    if OVW.widened == 0 then return 0 end
    if OVW.widened < 0 then return OVW.share_w(ww, bw) end
    if OVW.check then return now_w end
  end
  -- the docker's edge dragged: that's its width now
  if not down and math.abs(now_n - OVW.widened) > 3 and now_n >= ov.W_MIN then
    OVW.widened = now_n
    ov.set_width(now_n)
  end
  return now_w
end

-- The divider between the rows and the overview (`x`, `w` the rows'): a
-- drag gives the rows more or less of the window, the overview the rest.
-- With the docker widened for the overview, OVW.follow keeps the
-- overview's width when it's let go, BAY.settle the rows'. Without (the
-- window floating, or its docker not found), the rows keep their width
-- and the overview has the rest: widening the window widens the overview.
OVW.ROWS_MIN = 120      -- REAPER's pixels
OVW.rows_px = tonumber(ext_get("ov_rows_w", ""))   -- REAPER's pixels; nil: a third of the window
function OVW.rows_clamp(rows, room)
  local s, ov = OVW.s or 1, OVW.ov()
  local lo = OVW.ROWS_MIN * s
  return math.max(lo, math.min(math.max(lo, room - (ov and ov.W_MIN or 0) * s), rows))
end
function OVW.share_w(ww, bw)
  local room, s = math.max(0, ww - bw), OVW.s or 1
  if not OVW.rows_px then OVW.rows_px = math.floor(room * 0.35 / s) end
  return math.floor(room - OVW.rows_clamp(OVW.rows_px * s, room))
end
function OVW.divider(x, w, top, h)
  if not (OVW.widened ~= 0 and OVW.ww) then return end
  if OVW.widened > 0 and not OVW.row_w then return end
  local ov = OVW.ov()
  if not ov then return end
  ImGui.SetCursorScreenPos(ctx, x + w - 5, top)
  ImGui.InvisibleButton(ctx, "tcpovdiv", 6, math.max(1, h))
  local hov, act = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
  if act then
    local d = ImGui.GetMouseDelta(ctx)
    if d ~= 0 then
      local s = OVW.s or 1
      local room = OVW.ww - OVW.bw
      local lo, hi = OVW.ROWS_MIN * s, room - ov.W_MIN * s
      if OVW.widened > 0 then
        OVW.row_w = math.max(lo, math.min(math.max(lo, hi), OVW.row_w + d))
      elseif room > 0 then
        OVW.rows_px = OVW.rows_clamp((OVW.rows_px or 0) * s + d, room) / s
      end
    end
  end
  if OVW.widened < 0 and ImGui.IsItemDeactivated(ctx) and OVW.rows_px then ext_set("ov_rows_w", math.floor(OVW.rows_px + 0.5)) end
  if hov or act then
    ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeEW)
    ImGui.DrawList_AddLine(ImGui.GetWindowDrawList(ctx), x + w - 0.5, top, x + w - 0.5, top + h, C.COL.accent, 2.0)
  end
  W.tip(ctx, "tcpovdiv", "Drag: the tracks' width beside the overview", hov, act)
end

-- ---------------------------------------------------------------------
-- REAPER's own track panel, kept shut
-- ---------------------------------------------------------------------
-- This window stands in for REAPER's TCP, which is squeezed to nothing
-- beside the arrange view -- but REAPER sometimes opens it again at
-- startup. For the first while after this starts, it's closed again if it
-- has any width: its divider dragged shut the way a mouse would (messages
-- to REAPER's window, the pointer moved along and put back, as for the
-- patch bay's docker).
local NATIVE = { until_t = nil, next_t = 0, WATCH = 20, EVERY = 2 }
function NATIVE.width()
  if not (reaper.JS_Window_ListAllChild and reaper.JS_Window_HandleFromAddress) then return nil end
  local main = reaper.GetMainHwnd()
  local _, list = reaper.JS_Window_ListAllChild(main)
  for addr in (list or ""):gmatch("[^,]+") do
    local c = reaper.JS_Window_HandleFromAddress(addr)
    if c and reaper.JS_Window_GetParent(c) == main and reaper.JS_Window_GetClassName(c) == "REAPERTCPDisplay" then
      local ok, l, t, r, b = reaper.JS_Window_GetRect(c)
      if ok then return r - l, l, r end
    end
  end
  return nil
end
function NATIVE.close()
  local w, l, r = NATIVE.width()
  if not w or w <= 4 then return false end
  local main = reaper.GetMainHwnd()
  local ok, al, at, _, ab = reaper.JS_Window_GetRect(reaper.JS_Window_FindChildByID(main, 1000))
  if not ok or al < r then return false end
  local sx, sy = math.floor((r + al) / 2), math.floor((at + ab) / 2)
  local cx, cy = reaper.JS_Window_ScreenToClient(main, sx, sy)
  local px, py = reaper.GetMousePosition()
  local d = -(w + 2)
  local function msg(m, x)
    reaper.JS_Mouse_SetPosition(sx + (x - cx), sy)
    reaper.JS_WindowMessage_Send(main, m, (m == "WM_LBUTTONUP") and 0 or 1, 0, x, cy)
  end
  msg("WM_MOUSEMOVE", cx)
  msg("WM_LBUTTONDOWN", cx)
  for i = 1, 10 do msg("WM_MOUSEMOVE", cx + math.floor(d * i / 10)) end
  msg("WM_LBUTTONUP", cx + d)
  reaper.JS_Mouse_SetPosition(px, py)
  return true
end
-- once a frame: every couple of seconds for the first twenty, while no
-- button is held
function NATIVE.tick(now)
  NATIVE.until_t = NATIVE.until_t or (now + NATIVE.WATCH)
  if now > NATIVE.until_t or now < NATIVE.next_t then return end
  NATIVE.next_t = now + NATIVE.EVERY
  if not (reaper.JS_WindowMessage_Send and reaper.JS_Mouse_SetPosition) then return end
  if reaper.JS_Mouse_GetState and reaper.JS_Mouse_GetState(1 | 2) ~= 0 then return end
  NATIVE.close()
end

-- ---------------------------------------------------------------------
-- the channel flyout
-- ---------------------------------------------------------------------

-- ChannelView's Channel panel, in a borderless window of its own just
-- right of the TCP, level with the row it belongs to. A window rather
-- than part of this one because a docked window can't widen its own
-- docker: the panel would have to come out of the rows' width, or the
-- arrange view would have to move every time it opened.
local FLY_FLAGS = nil

local function draw_flyout()
  local f = app.fly
  if not f then return end
  if not reaper.ValidatePtr2(0, f.track, "MediaTrack*") then app.fly = nil return end
  local g, win = app.geom, app.win
  if not g or not win then return end

  local row = nil
  for _, e in ipairs(app.rows) do if e.guid == f.guid then row = e break end end
  local H  = math.max(C.HEADER_H + C.S(120), math.min(C.TCP_PANEL_H, g.bottom - g.top))
  -- Channel, then Sends and Receives beside it, as in ChannelView's own
  -- channel view -- the same panels, drawn by the same module.
  local CW   = C.CHANNEL_W
  local sd_w = SD.width_for(f.track, H)
  -- the master has no Receives panel here either (see ChannelView's channel view)
  local no_rv = (f.track == reaper.GetMasterTrack(0))
  local rv_w = no_rv and 0 or RV.width_for(f.track, H)
  local Wd   = CW + C.PANEL_GAP + sd_w + (no_rv and 0 or (C.PANEL_GAP + rv_w))
  local y  = row and row.y or g.top
  y = math.max(g.top, math.min(y, g.bottom - H))
  local x  = win.x + win.w

  FLY_FLAGS = FLY_FLAGS or (ImGui.WindowFlags_NoDecoration | ImGui.WindowFlags_NoDocking
    | ImGui.WindowFlags_NoSavedSettings | ImGui.WindowFlags_NoMove
    | ImGui.WindowFlags_NoScrollWithMouse | ImGui.WindowFlags_NoFocusOnAppearing)

  ImGui.SetNextWindowPos(ctx, x, y, ImGui.Cond_Always)
  ImGui.SetNextWindowSize(ctx, Wd, H, ImGui.Cond_Always)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 0, 0)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowBorderSize, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_WindowBg, C.COL.win_bg)
  local visible = ImGui.Begin(ctx, "##tcpchannel", nil, FLY_FLAGS)
  if visible then
    local dl = ImGui.GetWindowDrawList(ctx)
    local wx, wy = ImGui.GetWindowPos(ctx)
    local tr = f.track
    local col = U.track_colour(tr, 0xff)
    if tr == reaper.GetMasterTrack(0) and not col then col = 0x8a90a0ff end
    local base = col or C.COL.header_bg
    local ink  = U.contrast_text(base)
    local fly_bg = C.COL.panel_bg
    -- ChannelView's own rule for the track (its group's or its own
    -- strength), as the mixer and the Channel panel draw it: not the
    -- TCP's row option, which is about the rows
    local tint = (tr ~= reaper.GetMasterTrack(0)) and TO.track_tint(tr) or 0
    if tint > 0 and col then fly_bg = U.tint_readable(fly_bg, col, tint) end
    ImGui.DrawList_AddRectFilled(dl, wx, wy, wx + CW, wy + H, fly_bg, 3.0)
    local fly_ink = (tint > 0 and col) and W.push_tinted(fly_bg, col) or nil

    -- Background first, so right-click anywhere empty is the track menu,
    -- as on ChannelView's own Channel panel.
    ImGui.SetCursorScreenPos(ctx, wx, wy)
    W.allow_overlap(ctx)
    ImGui.InvisibleButton(ctx, "flybg", CW, H)
    if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then TM.open_context(tr) end

    ImGui.DrawList_AddRect(dl, wx + 0.5, wy + 0.5, wx + CW - 0.5, wy + H - 0.5,
      C.COL.panel_border, 3.0, 0, 1.0)

    -- The cap: ChannelView's own Channel header, in the track's colour
    -- (as the Channel panel's is), with the track's name and a close
    -- button -- the same function, so input FX, automation mode and
    -- whatever else it grows appear here too.
    local label
    if tr == reaper.GetMasterTrack(0) then label = "MASTER"
    else
      local nm = U.trim(TO.name(tr))
      local n = math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER") or 0)
      label = (nm ~= "") and nm or ("Track " .. n)
    end
    CH.draw_header(ctx, dl, wx, wy, CW, tr, {
      title = label, base = base, ink = ink, idp = "tcpfly",
      on_close = function() app.fly = nil end,
    })

    if app.fly then
      CH.draw_body(ctx, dl, wx, wy + C.HEADER_H, CW, H - C.HEADER_H, tr, "tcpf" .. f.guid)
    end
    W.pop_tinted(fly_ink)
    if app.fly then
      ImGui.SetCursorScreenPos(ctx, wx + CW + C.PANEL_GAP, wy)
      SD.draw(ctx, tr, H)
      if not no_rv then
        ImGui.SetCursorScreenPos(ctx, wx + CW + C.PANEL_GAP + sd_w + C.PANEL_GAP, wy)
        RV.draw(ctx, tr, H)
      end
      SD.draw_menu(ctx, tr); SD.draw_ctx(ctx, tr)
      RV.draw_menu(ctx, tr); RV.draw_ctx(ctx, tr)
      -- The plugin search dialog, for the IN button's "Search..."
      B.draw(ctx, tr, false)
    end

    if ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_ChildWindows)
       and ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then
      app.fly = nil
    end

    ImGui.SetCursorScreenPos(ctx, wx, wy)
    ImGui.Dummy(ctx, 0, 0)
    W.draw_tip(ctx)
    ImGui.End(ctx)
  end
  ImGui.PopStyleColor(ctx)
  ImGui.PopStyleVar(ctx, 2)
end

-- ---------------------------------------------------------------------
-- settings menu
-- ---------------------------------------------------------------------

local DOCKS = {
  { "Floating", 0 }, { "Docker 1", -1 }, { "Docker 2", -2 },
  { "Docker 3", -3 }, { "Docker 4", -4 },
}

local function settings_menu()
  if app.open_settings then
    ImGui.OpenPopup(ctx, "tcp_settings")
    app.open_settings = false
  end
  if not ImGui.BeginPopup(ctx, "tcp_settings") then
    -- Closed: forget what __startup.lua said, so the next opening reads
    -- it afresh (see TS_CV_Startup).
    SU.forget()
    return
  end

  if #app.overflow > 0 and ImGui.BeginMenu(ctx, "More buttons") then
    for i, it in ipairs(app.overflow) do
      if it.menu then
        if ImGui.BeginMenu(ctx, TB.label_of(it) .. "##ovf" .. i) then
          TB.menu_entries(ctx, it.items or {}, "ovf" .. i)
          ImGui.EndMenu(ctx)
        end
      elseif ImGui.MenuItem(ctx, TB.label_of(it) .. "##ovf" .. i) then TB.run(it) end
    end
    ImGui.EndMenu(ctx)
    ImGui.Separator(ctx)
  end

  if ImGui.MenuItem(ctx, "Fixed item lane controls", nil, C.TCP_LANES) then
    C.TCP_LANES = not C.TCP_LANES
    ext_set("lanes", C.TCP_LANES and "1" or "0")
  end
  do
    local bay = BAY.pb()
    if require("TS_CV_Edition").item(ImGui, ctx, "Patch bay", nil, bay and bay.enabled()) and bay then
      bay.set_enabled(not bay.enabled())
    end
    if ImGui.IsItemHovered(ctx) then
      ImGui.SetTooltip(ctx, "Rest on the window's left edge: a chip that opens it.\nOff: no chip, and its actions do nothing.\nShared with ChannelView")
    end
  end
  do
    local ov = OVW.ov()
    if require("TS_CV_Edition").item(ImGui, ctx, "Overview", nil, ov and ov.is_on()) and ov then
      ov.set_on(not ov.is_on())
    end
    if ImGui.IsItemHovered(ctx) then
      ImGui.SetTooltip(ctx, "Every track's plugins beside its row; the arrange view moves over.\nClick a row to open it.")
    end
    if ov and ov.is_on() then
      -- in steps: the neighbours 1 to 3 rows of controls; every other row
      -- names, faceplates, or rows of controls up to the neighbours'
      local function steps(lo, hi)
        local out = {}
        for i = lo, hi do out[#out + 1] = { ov.STEP_NAMES[i], i } end
        return out
      end
      ImGui.AlignTextToFramePadding(ctx)
      ImGui.Text(ctx, "Lens size")
      if ImGui.IsItemHovered(ctx) then
        ImGui.SetTooltip(ctx, "The open row's neighbours")
      end
      ImGui.SameLine(ctx, 110)
      local li = ST.seg(ctx, "ovlens", steps(3, #ov.STEPS), ov.lens_i())
      if li then ov.set_lens_i(li) end
      ImGui.AlignTextToFramePadding(ctx)
      ImGui.Text(ctx, "Minimum height")
      if ImGui.IsItemHovered(ctx) then
        ImGui.SetTooltip(ctx, "Every other row")
      end
      ImGui.SameLine(ctx, 110)
      local mi = ST.seg(ctx, "ovmin", steps(1, ov.lens_i()), ov.min_i())
      if mi then ov.set_min_i(mi) end
      -- every track's row at once, outside the lens (a row open, the lens
      -- sets them)
      local lens_on = ov.open_guid() ~= nil
      ImGui.AlignTextToFramePadding(ctx)
      ImGui.Text(ctx, "All tracks")
      if ImGui.IsItemHovered(ctx) then
        ImGui.SetTooltip(ctx, lens_on and "Not while a row's open" or "Every track's row")
      end
      ImGui.SameLine(ctx, 110)
      local ai = ST.seg(ctx, "ovall", steps(1, #ov.STEPS), (not lens_on) and ov.all_step() or nil, { dim = lens_on })
      if ai and not lens_on then ov.set_step(ov.all_tracks(), ai) end
    end
  end
  if ImGui.MenuItem(ctx, "Plugin delay (PDC) under meters", nil, C.TCP_PDC) then
    C.TCP_PDC = not C.TCP_PDC
    ext_set("pdc", C.TCP_PDC and "1" or "0")
  end
  if ImGui.IsItemHovered(ctx) then
    ImGui.SetTooltip(ctx, "Samples and ms, on tracks with latency\n(tall rows only)")
  end
  ImGui.SetNextItemWidth(ctx, 150)
  local pch, pv = ST.slider_int(ctx, "Channel panel height", math.floor(C.TCP_PANEL_H), 180, 700)
  if pch then C.TCP_PANEL_H = pv; ext_set("panel_h", pv) end

  -- Run at startup: this script's own fenced line in __startup.lua.
  do
    if not SU.checked() then SU.scan() end
    local st_, note = SU.state()
    if ImGui.MenuItem(ctx, "Run when REAPER starts", nil, SU.on(), st_ ~= "nocmd") then
      local ok, why
      if SU.on() then ok, why = SU.remove() else ok, why = SU.add() end
      if not ok then
        reaper.MB("__startup.lua was NOT changed.\n\n" .. tostring(why), "ChannelView TCP", 0)
      end
    end
    if note then ImGui.TextColored(ctx, C.COL.warn, "   " .. U.wrap_note(note, 52)) end
  end

  ImGui.Separator(ctx)
  if ImGui.MenuItem(ctx, "Options\u{2026}") then VO.show("tcp") end
  if ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, "Looks, behaviour and track rules.") end

  if ImGui.BeginMenu(ctx, "Dock") then
    for _, d in ipairs(DOCKS) do
      -- asked for here, done before the window opens next frame: a
      -- SetNextWindowDockID inside the menu would dock the menu
      if ImGui.MenuItem(ctx, d[1], nil, dock_id == d[2]) then app.dock_req = d[2] end
    end
    ImGui.EndMenu(ctx)
  end
  ImGui.Separator(ctx)
  ImGui.TextDisabled(ctx, "Dock left of the arrange view to line up.")
  ImGui.EndPopup(ctx)
end

-- ---------------------------------------------------------------------
-- main loop
-- ---------------------------------------------------------------------

local safe_frame

local function frame()
  -- the bars' list changed elsewhere (ChannelView, the organiser)
  if DR.sync() then bind_bars() end
  local now = reaper.time_precise()
  W.begin_frame()
  -- A swipe ends when the mouse comes up. Said here because a button
  -- shown only while on can vanish under the pointer (unmuting the last
  -- muted track hides its M), leaving no button to notice the release.
  if not ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then W.end_paint() end
  poll_shared(now)
  NATIVE.tick(now)
  -- a heartbeat, so the patch bay's toggle action knows this window is open
  if not app.alive_t or now - app.alive_t > 0.5 then
    app.alive_t = now
    reaper.SetExtState(C.EXT_SECT, "tcp_alive", tostring(now), false)
  end
  follow_selection()
  -- what's kept right on the selected tracks (TS_CV_Upkeep): by this
  -- window or ChannelView, whichever holds it
  if now - (app.upkeep_at or 0) >= C.RESCAN_INTERVAL then
    app.upkeep_at = now
    local _, took = require("TS_CV_Upkeep").run(now)
    if took then require("TS_CV_State").clear_cache() end
  end
  -- A double-click whose second release landed somewhere else never
  -- consumed its suppression; drop it once the mouse is plainly up.
  if app.suppress and not ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left)
     and not ImGui.IsMouseReleased(ctx, ImGui.MouseButton_Left) then
    app.suppress = nil
  end

  -- Rows are placed before either window is drawn: the flyout needs
  -- them, and it is drawn first so its clicks are in before the main
  -- window's end-of-frame bookkeeping (keyboard focus) runs.
  app.geom = AR.available() and AR.geometry(ctx, ImGui) or nil
  if app.geom then
    app.rows = AR.place(AR.collect(), app.geom)
    -- Collisions (Pro): each row against the selected track, as the
    -- mixer's track buttons are
    if app.cl == nil then app.cl = require("TS_CV_Edition").module("TS_CV_Collisions") or false end
    app.cl_a = nil
    if app.cl and app.cl.mode() then
      local sel = reaper.GetSelectedTrack(0, 0)
      if sel then
        app.cl.tick(sel, app.rows)
        app.cl_a, app.cl_aname = sel, TO.name(sel)
      end
    end
    app.any_lanes = C.TCP_LANES and LN.any()
    -- the overview's lens, eased along; it places the open row itself
    if OVW.on() then
      if app.ov_follow then
        for _, e in ipairs(app.rows) do
          if e.track == app.ov_follow then OVW.mod.focus(e, app.geom, app.rows) break end
        end
      end
      OVW.mod.tick(app.rows, app.geom, now)
      app.ov_roles = OVW.mod.lens_roles(app.rows)
      if OVW.mod.open_guid() then app.scroll_to = nil end
    end
    app.ov_follow = nil
    if not OVW.on() then app.ov_roles = nil end
    -- the overview's row heights outside the lens: the track menu's, and
    -- the row height actions' (TS_CV_RowHeight)
    local ov = OVW.ov()
    if ov then ov.heights_tick(app.geom) end
    TM.height_menu = (ov and ov.is_on() and not ov.open_guid()) and OVW.height_menu or nil
    if app.scroll_to then
      for _, e in ipairs(app.rows) do
        if e.track == app.scroll_to then
          local d = AR.into_view(e, app.geom)
          if d then AR.scroll(d) end
          break
        end
      end
      app.scroll_to = nil
    end
  else
    app.rows = {}
  end

  -- (the overview shows the channel in its open row: no flyout)
  if OVW.on() then app.fly = nil end
  draw_flyout()

  ImGui.SetNextWindowSize(ctx, 240, 600, ImGui.Cond_FirstUseEver)
  if app.dock_req then
    -- the Dock menu's pick (0: floating)
    ImGui.SetNextWindowDockID(ctx, app.dock_req, ImGui.Cond_Always)
    dock_id = app.dock_req
    ext_set("dock", dock_id)
    app.dock_req = nil
  elseif dock_id ~= 0 then
    ImGui.SetNextWindowDockID(ctx, dock_id, ImGui.Cond_FirstUseEver)
  end
  if app.grow and app.win then
    ImGui.SetNextWindowSize(ctx, math.max(120, app.win.w + app.grow), app.win.h, ImGui.Cond_Always)
    app.grow = nil
  end
  ImGui.PushStyleColor(ctx, ImGui.Col_WindowBg, C.COL.win_bg)
  ST.push(ctx)
  local text_font = W.push_font(ctx, "text")
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 0, 0)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, 4, 4)
  -- no border: ImGui keeps a border's width clear at the window's edges,
  -- and the rows' right edge (a selected row's outline) would be cut off
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowBorderSize, 0)
  local visible, open = ImGui.Begin(ctx, C.TCP_WIN_TITLE, true,
    ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse)

  if visible then
    local d = ImGui.GetWindowDockID(ctx)
    if d ~= dock_id then dock_id = d; ext_set("dock", d) end

    local wx, wy = ImGui.GetWindowPos(ctx)
    local ww, wh = ImGui.GetWindowSize(ctx)
    app.win = { x = wx, y = wy, w = ww, h = wh }
    local cx, cy = ImGui.GetCursorScreenPos(ctx)
    local g = app.geom

    if not g then
      ImGui.SetCursorScreenPos(ctx, cx + 8, cy + 8)
      ImGui.PushTextWrapPos(ctx, ww - 8)   -- window-local, not screen
      if AR.available() then
        ImGui.TextWrapped(ctx, "Can't find REAPER's arrange view.")
      else
        ImGui.TextWrapped(ctx, "ChannelView TCP needs the js_ReaScriptAPI extension " ..
          "to find where the arrange view is.\n\nExtensions > ReaPack > Browse " ..
          "packages, search for js_ReaScriptAPI, install, and restart REAPER.")
      end
      ImGui.PopTextWrapPos(ctx)
    else
      local bottom = wy + wh
      -- The toolbar is everything above the arrange view's top edge:
      -- the ruler and marker/region lanes' own height, measured.
      local tb_bottom = math.max(cy, math.min(g.top, bottom))

      local area_top = tb_bottom
      local area_bot = math.min(g.bottom, bottom)
      -- the patch bay, left of the rows while it's open
      local settled = BAY.settle(ww, g.scale)
      local bay = settled and BAY.pb() or nil
      local bw = 0
      if bay then
        -- the real pointer: over the arrange view, ReaImGui still reports
        -- the last place it saw in this window
        local ptr
        if reaper.GetMousePosition and ImGui.PointConvertNative then
          local nx, ny = reaper.GetMousePosition()
          ptr = { ImGui.PointConvertNative(ctx, nx, ny) }
        end
        bay.reveal(ctx, app.drag ~= nil, ptr)
        BAY.follow(bay)
        if bay.is_open() and BAY.widened ~= 0 then bw = math.min(BAY.w, math.max(0, ww - 60)) end
      end
      local ovw = settled and OVW.follow(ww, bw, g.scale) or 0
      -- The toolbar: the TCP's as far as the rows go, and with the
      -- overview on, the overview's own over its column (not the TCP's
      -- stretched into it)
      do
        local split = wx + ww - ovw
        local res = TB.draw(ctx, cx, cy, math.max(1, split - cx), tb_bottom - cy - 1)
        if res.menu then app.open_settings = true end
        app.overflow = res.overflow
        local dl = ImGui.GetWindowDrawList(ctx)
        if ovw > 0 and TB3 and tb_bottom > cy then
          local r3 = TB3.draw(ctx, split + 1, cy, ovw - 1, tb_bottom - cy - 1, true)
          for _, it in ipairs(r3.overflow or {}) do app.overflow[#app.overflow + 1] = it end
          ImGui.DrawList_AddLine(dl, split + 0.5, cy, split + 0.5, tb_bottom, C.COL.panel_border, 1.0)
        end
        if tb_bottom > cy then
          ImGui.DrawList_AddLine(dl, wx, tb_bottom - 0.5, wx + ww, tb_bottom - 0.5,
            C.COL.panel_border, 1.0)
        end
      end
      if area_bot - area_top > 4 then
        ImGui.SetCursorScreenPos(ctx, wx + bw, area_top)
        track_area(wx + bw, area_top, ww - bw - ovw, area_bot - area_top, now, ovw)
        if bay then
          -- a rest along the window's left edge brings up the chip, growing
          -- out of that edge; the bay and the rows keep it open (not the
          -- overview beside them, nor the arrange view)
          local area = { wx, area_top, wx + ww - ovw, area_bot }
          bay.remember({ wx, area_top, wx + C.TCP_STRIP_W, area_bot, side = "left", edge = wx }, area)
          bay.chip(ctx)
          if bw > 0 then
            local list = {}
            for _, e in ipairs(app.rows) do list[#list + 1] = { track = e.track, num = e.num } end
            bay.draw_tcp(ctx, { x = wx, y = area_top, w = bw, h = area_bot - area_top, rows = app.rows,
              list = list, sel = G.is_selected, bay_rect = area })
            -- A cable in hand dragged to the top or bottom edge, or past
            -- it: the tracks scroll that way, faster the further past and
            -- the longer it's held there, so far-off tracks can be reached
            -- (smoothly: the fractions carry over from frame to frame)
            local as = nil
            if bay.dragging and bay.dragging() then
              -- (the real pointer: it may be past the window's edge)
              local py = select(2, ImGui.GetMousePos(ctx))
              if reaper.GetMousePosition and ImGui.PointConvertNative then
                local nx, ny = reaper.GetMousePosition()
                py = select(2, ImGui.PointConvertNative(ctx, nx, ny))
              end
              local zone = C.S(10)
              local top_edge = area_top + (g.pin or 0)
              local d = 0
              if py < top_edge + zone then d = py - (top_edge + zone)
              elseif py > area_bot - zone then d = py - (area_bot - zone) end
              if d ~= 0 then
                local t = reaper.time_precise()
                local dir = d < 0 and -1 or 1
                as = BAY.as
                if not as or as.dir ~= dir then as = { t0 = t, last = t, carry = 0, dir = dir } end
                local dt = math.min(0.1, t - as.last)
                as.last = t
                local held = math.min(3, t - as.t0)
                -- REAPER's scroll steps a second (as a control surface
                -- scrolls: setting the scrollbar would end the drag)
                local v = math.min(80, (4 + math.abs(d) / (g.scale or 1) * 0.25) * (1 + 2.5 * held))
                as.carry = as.carry + v * dt * dir
                local n = as.carry >= 0 and math.floor(as.carry) or math.ceil(as.carry)
                if n ~= 0 then
                  AR.scroll_steps(n)
                  as.carry = as.carry - n
                end
              end
            end
            BAY.as = as
            -- the wheel over the bay scrolls (or with Ctrl, zooms) the
            -- arrange view, as over the rows -- unless a cable took it
            local mx, my = ImGui.GetMousePos(ctx)
            if mx >= wx and mx < wx + bw and my >= area_top and my < area_bot
               and ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_ChildWindows) and not W.wheel_taken() then
              local wheel = ImGui.GetMouseWheel(ctx)
              if wheel ~= 0 then
                local mods = ImGui.GetKeyMods(ctx)
                if (mods & ImGui.Mod_Ctrl) ~= 0 or (mods & ImGui.Mod_Super) ~= 0 then
                  reaper.Main_OnCommand(wheel > 0 and 40111 or 40112, 0)  -- View: Zoom in/out vertical
                else
                  AR.scroll(-wheel * C.TCP_WHEEL_PX)
                end
              end
            end
          end
        end
      end

      -- The bottom toolbar: whatever is left below the arrange view --
      -- level with its scrollbar and the transport under it.
      if bottom - area_bot >= C.TB_MIN_H + C.S(2) then
        local dl = ImGui.GetWindowDrawList(ctx)
        ImGui.DrawList_AddLine(dl, wx, area_bot + 0.5, wx + ww, area_bot + 0.5,
          C.COL.panel_border, 1.0)
        -- (with the overview on: as far as the rows go, the overview's
        -- own under its column)
        local split = wx + ww - ovw
        local res2 = TB2.draw(ctx, cx, area_bot + 1, math.max(1, split - cx), bottom - area_bot - 2, true, "up")
        for _, it in ipairs(res2.overflow) do app.overflow[#app.overflow + 1] = it end
        if ovw > 0 and TB4 then
          local r4 = TB4.draw(ctx, split + 1, area_bot + 1, ovw - 1, bottom - area_bot - 2, true, "up")
          for _, it in ipairs(r4.overflow or {}) do app.overflow[#app.overflow + 1] = it end
          ImGui.DrawList_AddLine(dl, split + 0.5, area_bot, split + 0.5, bottom, C.COL.panel_border, 1.0)
        end
      end
      ImGui.SetCursorScreenPos(ctx, cx, cy)
      ImGui.Dummy(ctx, 0, 0)
    end

    if app.fly and ImGui.IsWindowFocused(ctx) and ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then
      app.fly = nil
    end

    TB.draw_menus(ctx)
    TB2.draw_menus(ctx)
    if TB3 then TB3.draw_menus(ctx) end
    if TB4 then TB4.draw_menus(ctx) end
    settings_menu()
    TM.draw(ctx)
    CP.draw(ctx, false) -- the colour picker, for a fader's colour
    EN.draw_menus(ctx)
    LN.draw_menus(ctx)
    FO.update(ctx, ImGui, C.FOCUS_BACK)
    W.draw_tip(ctx)
    ImGui.End(ctx)
  else
    -- Docked behind another tab: no TCP on screen, so no flyout beside it.
    app.win = nil
  end
  ImGui.PopStyleVar(ctx, 3)
  if OVW.mod and OVW.mod.end_frame then OVW.mod.end_frame() end
  VO.draw(ctx, "tcp")      -- View ▸ Options, its own window
  W.pop_font(ctx, text_font)
  ST.pop(ctx)
  ImGui.PopStyleColor(ctx)

  if open then
    reaper.defer(safe_frame)
  else
    TB.cancel_pick(); TB2.cancel_pick()
  end
end

-- ReaImGui can't start a frame while a screen reports no scale (macOS,
-- with the display asleep, say): nothing is drawn yet, so wait and retry.
local dpi_wait
function safe_frame()
  if dpi_wait and reaper.time_precise() - dpi_wait < 0.5 then reaper.defer(safe_frame) return end
  local ok, err = xpcall(frame, function(e)
    return debug.traceback(tostring(e), 2)
  end)
  if ok then dpi_wait = nil return end
  if tostring(err):find("new_dpi_scale", 1, true) then
    dpi_wait = reaper.time_precise()
    reaper.defer(safe_frame)
    return
  end
  TB.cancel_pick(); TB2.cancel_pick()
  reaper.ShowConsoleMsg(
    "\n--- ChannelView TCP stopped on an error ---------------------\n" ..
    tostring(err) ..
    "\n-------------------------------------------------------------\n")
end

reaper.atexit(function()
  TB.cancel_pick(); TB2.cancel_pick()
  require("TS_CV_Upkeep").release()
  -- the patch bay's width, given back
  if BAY.widened > 0 then BAY.resize(-BAY.widened); BAY.widened = 0 end
  -- the overview's too, and every track height it changed
  if OVW.widened > 0 then BAY.resize(-OVW.widened); OVW.widened = 0 end
  if OVW.mod then OVW.mod.restore() end
end)
reaper.defer(safe_frame)
