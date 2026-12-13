-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_CV_Sends.lua -- the Sends and Receives panels, pinned to the right.

  One cell per send: the other track's name over its colour, a bypass,
  a level knob, a mode button and a pre/post button. Plus an add control
  in the same dashed style as the insert one, opening the same kind of
  hover menu.

  Both panels are this one file. A receive is the same REAPER object as
  a send, seen from the other end: category 0 on the sending track,
  category -1 on the receiving one, with the same volume, mute, mode and
  channel fields. SD.make(kind) builds a panel for either side; the
  module itself is the Sends panel, and TS_CV_Receives.lua is
  SD.make("receive").

  THREE MODES, in the add menu and on each send's mode button
    Direct   -> the send lands on the receiving track's channels 1/2
    Sidechain-> channels 3/4, and the receiving track is widened to at
                least four channels if it isn't already, because a
                sidechain send into a two-channel track goes nowhere and
                REAPER will not widen it for you.
    MIDI     -> MIDI only, all channels, no audio (REAPER's own "audio:
                none" and "MIDI: all"). For driving an instrument on
                another track from this one.
  Direct and sidechain leave the send's MIDI as REAPER set it. Going back
  to either from MIDI turns the audio on and the MIDI off -- the MIDI was
  the point of the MIDI mode, and leaving it on would make the button lie.
  Each starts with "New track", "New track from template", "New track
  with FX chain" and "New track with plugin", which create the other
  track at the end of the project and route to or from it in one step. The selection is left where it was, so the panel stays
  on the track you were working on.

  Tracks whose name is nothing but punctuation ("--------") are spacers,
  not destinations: people use them to group a template. They render as a
  gap in the menu rather than as something you can send to -- the same
  convention REAPER's own FX folder list uses.
--]]

local C  = require("TS_CV_Config")
local U  = require("TS_CV_Util")
local W  = require("TS_CV_Widgets")
local St = require("TS_CV_State")
local P  = require("TS_CV_Panel")
local TO = require("TS_CV_TrackOps")
local TM = require("TS_CV_TrackMenu")
local CN = require("TS_CV_Chains")
local HO = require("TS_CV_HwOut")

local ImGui

-- I_SENDMODE: 0 post-fader, 1 pre-fx, 3 post-fx (ie. pre-fader).
local POST, PRE = 0, 3

-- What differs between the two sides. `cat` is REAPER's send category as
-- seen from the panel's own track; `other` is the field naming the track
-- at the far end.
local KINDS = {
  send = {
    cat = 0, other = "P_DESTTRACK", key = "##sends", id = "sd",
    title = "Sends", noun = "send", collapsed_default = false,
  },
  receive = {
    cat = -1, other = "P_SRCTRACK", key = "##receives", id = "rv",
    title = "Receives", noun = "receive", collapsed_default = true,
  },
}

-- A track used purely as a spacer in a template: its name is nothing but
-- punctuation. Not somewhere anyone means to send audio.
local function is_separator(name)
  local t = U.trim(name or "")
  return t ~= "" and t:match("^[%-%_%=%~%.%*%s]+$") ~= nil
end

local function project_tracks(track)
  local out = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local _, nm = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
    nm = U.trim(nm)
    out[#out + 1] = {
      track = tr,
      num   = i + 1,
      name  = (nm ~= "") and nm or ("Track " .. (i + 1)),
      sep   = is_separator(nm),
      self  = (tr == track),
      -- REAPER's own TCP spacer, the "Space" column in the track manager.
      -- Grouping you set up in the project should survive into this menu
      -- rather than being flattened out of it.
      space = (reaper.GetMediaTrackInfo_Value(tr, "I_SPACER") or 0) > 0.5,
      col   = U.track_colour(tr, 0xff),
    }
  end
  return out
end

-- The project's tracks as menu items, as the add menus list them: the
-- number and name with the track's colour swatch, a rule where a
-- separator track or a spacer is; `self_tr` listed but not to be picked,
-- `cur` ticked. `pick(track)` on a click; returns true when one was.
local function track_menu_items(ctx, self_tr, cur, id, pick)
  local hit, pending_gap, first = false, false, true
  for _, t in ipairs(project_tracks(self_tr)) do
    if t.sep then
      pending_gap = true
    else
      if (pending_gap or t.space) and not first then ImGui.Separator(ctx) end
      pending_gap, first = false, false
      local label = ("   %d  %s##%s%d"):format(t.num, t.name, id, t.num)
      local clicked = ImGui.MenuItem(ctx, label, nil, t.track == cur, not t.self)
      local ix, iy = ImGui.GetItemRectMin(ctx)
      local _, iy2 = ImGui.GetItemRectMax(ctx)
      local sw = t.col or C.COL.panel_border
      if t.self then sw = U.with_alpha(sw, 0x60) end
      ImGui.DrawList_AddRectFilled(ImGui.GetWindowDrawList(ctx), ix + 2, iy + 2, ix + 9, iy2 - 2, sw, 1.5)
      if clicked then pick(t.track); hit = true end
    end
  end
  return hit
end

-- The three modes. A send is MIDI when its audio is off (I_SRCCHAN -1)
-- and its MIDI isn't (the low five bits of I_MIDIFLAGS are the source
-- channel: 0 all, 1-16 one, 31 none).
local DIRECT, SIDECHAIN, MIDI = "direct", "sidechain", "midi"
local MIDI_OFF = 31

local function mode_of(srcch, dstch, midiflags)
  if (srcch or 0) < 0 and ((midiflags or 0) & 31) ~= MIDI_OFF then return MIDI end
  if (dstch or 0) >= 2 then return SIDECHAIN end
  return DIRECT
end

local MODE_TIP = {
  [DIRECT]    = "Direct: audio to 1/2",
  [SIDECHAIN] = "Sidechain: audio to 3/4",
  [MIDI]      = "MIDI only, all channels",
}
local NEXT_MODE = { [DIRECT] = SIDECHAIN, [SIDECHAIN] = MIDI, [MIDI] = DIRECT }

-- A sidechain needs somewhere to land: REAPER will happily route to
-- channels 3/4 of a two-channel track and pass no audio.
local function widen(tr)
  if tr and (reaper.GetMediaTrackInfo_Value(tr, "I_NCHAN") or 2) < 4 then
    reaper.SetMediaTrackInfo_Value(tr, "I_NCHAN", 4)
  end
end

local function make(kind)
  local K   = KINDS[kind]
  local SD  = {}
  local KEY = K.key
  local CAT = K.cat
  local ID  = K.id
  local RECV = (kind == "receive")

  function SD.attach(imgui) ImGui = imgui end

  -- With the master selected the Sends panel is its hardware Outputs
  -- instead (TS_CV_HwOut): category 1 rather than 0, a channel of the
  -- audio device at the far end rather than a track.
  local function is_outputs(track)
    return (not RECV) and track ~= nil and track == reaper.GetMasterTrack(0)
  end
  local function cat_of(track) return is_outputs(track) and HO.CAT or CAT end
  local function title_of(track) return is_outputs(track) and "Outputs" or K.title end
  local function noun_of(track) return is_outputs(track) and "output" or K.noun end
  SD.is_outputs = is_outputs

  function SD.is_collapsed() return St.is_collapsed(KEY, K.collapsed_default) end
  local function toggle() St.toggle_collapsed(KEY, K.collapsed_default) end

  -- ---------------------------------------------------------------------
  -- reading the sends
  -- ---------------------------------------------------------------------

  local function send_get(track, i, key)
    -- nil, not 0, if the send went away between collecting and reading --
    -- and `nil > 0.5` is a hard error rather than a false
    local v = reaper.GetTrackSendInfo_Value(track, cat_of(track), i, key)
    if v == nil then return 0 end
    return v
  end
  local function send_set(track, i, key, v)
    reaper.SetTrackSendInfo_Value(track, cat_of(track), i, key, v)
  end

  function SD.collect(track)
    local out = {}
    if not track then return out end
    if is_outputs(track) then
      for i = 0, (reaper.GetTrackNumSends(track, HO.CAT) or 0) - 1 do
        local dst = math.floor(send_get(track, i, "I_DSTCHAN"))
        out[#out + 1] = {
          idx = i, hw = true, dst = dst, name = HO.name(dst), label = HO.label(dst), num = 0,
          vol  = send_get(track, i, "D_VOL"),
          mute = send_get(track, i, "B_MUTE") > 0.5,
          mode = math.floor(send_get(track, i, "I_SENDMODE") or 0),
        }
      end
      return out
    end
    local n = reaper.GetTrackNumSends(track, CAT) or 0
    for i = 0, n - 1 do
      local dest = reaper.GetTrackSendInfo_Value(track, CAT, i, K.other)
      local name, colour, num = "?", nil, 0
      if dest then
        local _, nm = reaper.GetSetMediaTrackInfo_String(dest, "P_NAME", "", false)
        num = math.floor(reaper.GetMediaTrackInfo_Value(dest, "IP_TRACKNUMBER") or 0)
        name = (U.trim(nm) ~= "") and U.trim(nm) or ("Track " .. num)
        colour = U.track_colour(dest, 0xff)
      end
      out[#out + 1] = {
        idx    = i,
        name   = name,
        num    = num,
        colour = colour,
        vol    = send_get(track, i, "D_VOL"),
        mute   = send_get(track, i, "B_MUTE") > 0.5,
        mode   = math.floor(send_get(track, i, "I_SENDMODE") or 0),
        dstch  = math.floor(send_get(track, i, "I_DSTCHAN") or 0),
        route  = mode_of(math.floor(send_get(track, i, "I_SRCCHAN") or 0),
                         math.floor(send_get(track, i, "I_DSTCHAN") or 0),
                         math.floor(send_get(track, i, "I_MIDIFLAGS") or 0)),
      }
    end
    return out
  end

  -- The width the panel will take, worked out before anything is drawn so
  -- the scrolling row in the middle knows how much is left for it.
  function SD.width_for(track, panel_h)
    if SD.is_collapsed() then return SD.STRIP_W or C.COLLAPSED_W end
    local n = track and (reaper.GetTrackNumSends(track, cat_of(track)) or 0) or 0
    return SD.width(false, n, panel_h)
  end

  -- Sends sit on the SAME grid the plugin panels use, in double-width
  -- cells: knob in the left half, buttons in the right. A send therefore
  -- lines up row-for-row with the parameters beside it, and the add tile is
  -- just the next cell rather than something bolted on the end.
  function SD.width(collapsed, n_sends, panel_h)
    if collapsed then return SD.STRIP_W or C.COLLAPSED_W end
    local rows = P.rows_for(panel_h or 300)
    local cells = n_sends + 1                      -- +1 for the add tile
    local cols = math.max(1, math.ceil(cells / rows))
    local w = cols * C.SEND_W + (cols - 1) * C.SEND_COL_GAP + C.PANEL_PAD * 2
    if SD.STRIP_W then return math.max(w, SD.STRIP_W) end
    return math.min(C.SENDS_MAX_W, w)
  end

  -- Strip mode (the Rack view): the panel is a band STRIP_W wide, as
  -- short as lets its cells fit across, and folds to a header bar.
  SD.STRIP_W = nil
  function SD.bar_h() return C.HEADER_H + C.S(2) end
  function SD.strip_h(track, w)
    if SD.is_collapsed() then return SD.bar_h() end
    local n = track and (reaper.GetTrackNumSends(track, cat_of(track)) or 0) or 0
    local base = C.HEADER_H + P.footer_h() + C.GRID_TOP_PAD + C.PANEL_PAD
    local per = math.max(1, math.floor((w - C.PANEL_PAD * 2 + C.SEND_COL_GAP) / (C.SEND_W + C.SEND_COL_GAP)))
    local rows = math.max(C.MIN_ROWS, math.ceil((n + 1) / per))
    return base + rows * C.CELL_H
  end

  -- ---------------------------------------------------------------------
  -- the add menu
  -- ---------------------------------------------------------------------

  SD.is_separator = is_separator

  local output_items                -- below, beside the menus that use it
  local pending_menu = false
  local templates    = nil     -- read when the add menu opens
  local chains       = nil     -- likewise, the FXChains folder
  local ctx_send     = nil     -- send index whose right-click menu is open
  local want_ctx     = false

  function SD.open_menu() pending_menu = true end

  -- Lists every track except `track` itself, with spacers marked.
  -- Puts a send into one of the three modes (see the top of this file).
  -- `get`/`set` read and write its fields; `dst` is the receiving track.
  local function apply_mode(get, set, dst, mode)
    if mode == MIDI then
      set("I_SRCCHAN", -1)
      set("I_MIDIFLAGS", 0)                 -- all channels, to the originals
      return
    end
    if (get("I_SRCCHAN") or 0) < 0 then
      -- Back from MIDI: audio on again, and the MIDI off with it.
      set("I_SRCCHAN", 0)
      local mf = math.floor(get("I_MIDIFLAGS") or 0)
      set("I_MIDIFLAGS", (mf & ~31) | MIDI_OFF)
    end
    if mode == SIDECHAIN then widen(dst) end
    set("I_DSTCHAN", mode == SIDECHAIN and 2 or 0)
  end

  -- The track that receives: the far end on Sends, the panel's own track on
  -- Receives. What a sidechain has to widen.
  local function receiver(track, i)
    if RECV then return track end
    return reaper.GetTrackSendInfo_Value(track, CAT, i, K.other)
  end

  -- Puts send `i` of the panel's track into `mode`.
  local function set_mode(track, i, mode)
    apply_mode(function(k) return send_get(track, i, k) end,
               function(k, v) send_set(track, i, k, v) end,
               receiver(track, i), mode)
  end

  -- Creates the send between the panel's track and `other`: from the panel's
  -- track to `other` on the Sends panel, from `other` to it on Receives, in
  -- `mode`: "direct" (or nil), "sidechain" or "midi"; true and false are
  -- also taken, as sidechain and direct.
  function SD.add_send(track, other, mode)
    if not track or not other or track == other then return false end
    if mode == true then mode = SIDECHAIN
    elseif mode ~= SIDECHAIN and mode ~= MIDI then mode = DIRECT end
    local src, dst = track, other
    if RECV then src, dst = other, track end
    reaper.Undo_BeginBlock()
    local idx = reaper.CreateTrackSend(src, dst)
    if idx and idx >= 0 then
      -- CreateTrackSend's index is on the sending track, category 0.
      apply_mode(function(k) return reaper.GetTrackSendInfo_Value(src, 0, idx, k) end,
                 function(k, v) reaper.SetTrackSendInfo_Value(src, 0, idx, k, v) end,
                 dst, mode)
    end
    reaper.Undo_EndBlock(("ChannelView: add %s%s"):format(
      mode == DIRECT and "" or (mode .. " "), K.noun), -1)
    return idx ~= nil and idx >= 0
  end

  -- "New track" / "New track from template" at the top of the add menu:
  -- the new track goes at the end of the project and is routed straight
  -- away. Returns true when a send was made.
  -- (each new track an FX return: the Track rules after, one undo step)
  local function new_return(make, track, mode)
    reaper.Undo_BeginBlock()
    local tr = make()
    local ok = tr and SD.add_send(track, tr, mode)
    if ok then require("TS_CV_TrackRules").after_return(tr) end
    reaper.Undo_EndBlock("ChannelView: new FX return", -1)
    return ok
  end
  local function new_track_items(ctx, track, mode)
    local added = false
    if ImGui.MenuItem(ctx, "   New track##" .. ID .. "nt") then
      if new_return(TO.new_track_at_end, track, mode) then added = true end
    end
    if ImGui.BeginMenu(ctx, "   New track from template##" .. ID .. "tt",
                       TM.has_templates(templates)) then
      TM.template_items(ctx, templates, function(path)
        if new_return(function() return TO.template_at_end(path) end, track, mode) then added = true end
      end)
      ImGui.EndMenu(ctx)
    end
    local f = nil
    if ImGui.BeginMenu(ctx, "   New track with FX chain##" .. ID .. "tc", CN.has_chains(chains)) then
      CN.items(ctx, chains, function(c) f = c end)
      ImGui.EndMenu(ctx)
    end
    if not CN.has_chains(chains) and ImGui.IsItemHovered(ctx) then
      ImGui.SetTooltip(ctx, "No FX chains in " .. (CN.dir()))
    end
    if f and new_return(function() return CN.new_track(f, nil, true) end, track, mode) then added = true end
    -- a new track with one plugin on it, named after it
    local pe, ppre = nil, nil
    if ImGui.BeginMenu(ctx, "   New track with plugin##" .. ID .. "tp") then
      require("TS_CV_Browser").menu_items(ctx, nil, { pick = function(e, _, preset) pe, ppre = e, preset end,
        single = true, search = true, presets = true })
      ImGui.EndMenu(ctx)
    end
    if pe and new_return(function()
        local tr = TO.new_track_at_end()
        if tr then
          reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", pe.short or U.clean_fx_name(pe.name or ""), true)
          local idx = reaper.TrackFX_AddByName(tr, pe.ident, false, -1)
          -- (picked with one of its presets: loaded)
          if ppre and idx and idx >= 0 then reaper.TrackFX_SetPreset(tr, idx, ppre) end
        end
        return tr
      end, track, mode) then added = true end
    ImGui.Separator(ctx)
    return added
  end

  local function track_items(ctx, track, mode)
    local added = new_track_items(ctx, track, mode)
    -- (the panel's own track is listed but not to be picked: a number
    -- missing from the middle of the list reads as a bug in it)
    track_menu_items(ctx, track, nil, ID, function(tr)
      if SD.add_send(track, tr, mode) then added = true end
    end)
    return added
  end

  -- The audio device's outputs as menu items -- the stereo pairs, then the
  -- single channels in a submenu -- calling `pick(dst)` on a click. `cur`,
  -- when given, is ticked. Returns true when one was picked.
  function output_items(ctx, pick, cur)
    local ch = HO.choices()
    local hit = false
    local function item(c)
      if ImGui.MenuItem(ctx, ("%-6s %s##%s%d"):format(c.label, c.name, ID, c.dst), nil, c.dst == cur) then
        pick(c.dst); hit = true
      end
    end
    if #ch.stereo == 0 and #ch.mono == 0 then
      ImGui.TextDisabled(ctx, "No audio device outputs")
    end
    for _, c in ipairs(ch.stereo) do item(c) end
    if #ch.mono > 0 and ImGui.BeginMenu(ctx, "Mono##" .. ID .. "mono") then
      for _, c in ipairs(ch.mono) do item(c) end
      ImGui.EndMenu(ctx)
    end
    return hit
  end

  -- The right-click menu on a send. Returns true if the chain changed.
  function SD.draw_ctx(ctx, track)
    local changed = false
    if want_ctx then
      ImGui.OpenPopup(ctx, ID .. "ctx")
      want_ctx = false
    end
    if ImGui.BeginPopup(ctx, ID .. "ctx") then
      local i = ctx_send
      if i and track and is_outputs(track) then
        -- an output: where it goes, and removing it
        local cur = math.floor(send_get(track, i, "I_DSTCHAN"))
        if output_items(ctx, function(dst) HO.set_dst(track, i, dst) end, cur) then changed = true end
        ImGui.Separator(ctx)
        if ImGui.MenuItem(ctx, "Remove output") then
          reaper.Undo_BeginBlock()
          reaper.RemoveTrackSend(track, HO.CAT, i)
          reaper.Undo_EndBlock("ChannelView: remove hardware output", -1)
          changed = true
        end
      elseif i and track then
        local m = mode_of(math.floor(send_get(track, i, "I_SRCCHAN") or 0),
                          math.floor(send_get(track, i, "I_DSTCHAN") or 0),
                          math.floor(send_get(track, i, "I_MIDIFLAGS") or 0))
        if ImGui.MenuItem(ctx, "Direct (channels 1/2)", nil, m == DIRECT) then
          set_mode(track, i, DIRECT)
        end
        if ImGui.MenuItem(ctx, "Sidechain (channels 3/4)", nil, m == SIDECHAIN) then
          set_mode(track, i, SIDECHAIN)
        end
        if ImGui.MenuItem(ctx, "MIDI (all channels, no audio)", nil, m == MIDI) then
          set_mode(track, i, MIDI)
        end
        ImGui.Separator(ctx)
        if ImGui.MenuItem(ctx, "Remove " .. K.noun) then
          reaper.Undo_BeginBlock()
          reaper.RemoveTrackSend(track, CAT, i)
          reaper.Undo_EndBlock("ChannelView: remove " .. K.noun, -1)
          changed = true
        end
      end
      ImGui.EndPopup(ctx)
    end
    return changed
  end

  -- Returns true on the frame a send was added.
  function SD.draw_menu(ctx, track)
    if pending_menu then
      ImGui.OpenPopup(ctx, ID .. "menu")
      pending_menu = false
      templates = TO.list_templates()        -- once per opening
      chains = CN.list()
    end
    local added = false
    if is_outputs(track) and ImGui.BeginPopup(ctx, ID .. "menu") then
      ImGui.TextDisabled(ctx, "Add a hardware output")
      ImGui.Separator(ctx)
      if output_items(ctx, function(dst) HO.add(track, dst) end) then added = true end
      ImGui.EndPopup(ctx)
    elseif ImGui.BeginPopup(ctx, ID .. "menu") then
      if ImGui.BeginMenu(ctx, "Direct") then
        ImGui.TextDisabled(ctx, "to channels 1/2")
        ImGui.Separator(ctx)
        if track_items(ctx, track, DIRECT) then added = true end
        ImGui.EndMenu(ctx)
      end
      if ImGui.BeginMenu(ctx, "Sidechain") then
        ImGui.TextDisabled(ctx, "to channels 3/4")
        ImGui.Separator(ctx)
        if track_items(ctx, track, SIDECHAIN) then added = true end
        ImGui.EndMenu(ctx)
      end
      if ImGui.BeginMenu(ctx, "MIDI") then
        ImGui.TextDisabled(ctx, "all channels, no audio")
        ImGui.Separator(ctx)
        if track_items(ctx, track, MIDI) then added = true end
        ImGui.EndMenu(ctx)
      end
      ImGui.EndPopup(ctx)
    end
    return added
  end

  -- ---------------------------------------------------------------------
  -- routing
  -- ---------------------------------------------------------------------

  -- REAPER's own routing window, via the action that opens it for the
  -- last-touched track. There is no API that takes a track, so the track
  -- has to BE the last-touched one first -- which it normally already is,
  -- since this window follows the selection both ways, but not if the
  -- selection was changed from a script or a control surface since.
  local ROUTING_ACTION = 40293   -- Track: View routing and I/O for current track

  function SD.open_routing(track)
    if not track then return end
    -- Only reselect when needed. Clobbering a multi-track selection to
    -- open a window the user could have opened from the mixer would be a
    -- poor trade, and this window follows the selection anyway, so the
    -- track is almost always already the one.
    if track ~= reaper.GetSelectedTrack2(0, 0, true) then
      reaper.SetOnlyTrackSelected(track)
    end
    reaper.Main_OnCommand(ROUTING_ACTION, 0)
    -- it closes when it loses focus: ChannelView mustn't take it back
    require("TS_CV_Focus").leave()
  end

  -- { parent/master send, sends out, receives in } -- the same three the
  -- routing button in REAPER's mixer lights up.
  function SD.route_leds(track)
    if not track then return { false, false, false } end
    local master = (track == reaper.GetMasterTrack(0))
    return {
      -- The master has nowhere to send to, so its lamp is off rather than
      -- reporting on a property it does not have.
      (not master) and (reaper.GetMediaTrackInfo_Value(track, "B_MAINSEND") or 0) > 0.5 or false,
      (reaper.GetTrackNumSends(track, 0)  or 0) > 0,
      (reaper.GetTrackNumSends(track, -1) or 0) > 0,
    }
  end

  -- ---------------------------------------------------------------------
  -- drawing
  -- ---------------------------------------------------------------------

  -- the routing button, its lamps lit for what the track has; it opens
  -- REAPER's routing window
  local function route_button(ctx, track, btn)
    local leds = SD.route_leds(track)
    if W.route_button(ctx, ID .. "route", btn, btn, leds,
        ("Routing and I/O\n%s\n%s\n%s")
        :format(leds[1] and "Parent/master send" or "No parent/master send",
                leds[2] and "Sends to tracks"  or "No sends",
                leds[3] and "Has receives" or "No receives")) then
      SD.open_routing(track)
    end
  end

  function SD.draw(ctx, track, avail_h)
    local collapsed = SD.is_collapsed()
    local sends = collapsed and {} or SD.collect(track)
    local w = SD.width(collapsed, #sends, avail_h)

    local sp_x, sp_y = ImGui.GetCursorPos(ctx)
    local ok = ImGui.BeginChild(ctx, ID .. "panel", w, avail_h, 0,
      ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse)
    local req = {}
    if ok then
      local dl = ImGui.GetWindowDrawList(ctx)
      local x, y = ImGui.GetWindowPos(ctx)
      local ww, wh = ImGui.GetWindowSize(ctx)

      ImGui.DrawList_AddRectFilled(dl, x, y, x + ww, y + wh, C.COL.panel_bg, C.PANEL_RR)
      ImGui.DrawList_AddRect(dl, x, y, x + ww, y + wh, C.COL.panel_border, C.PANEL_RR, 0, 1.0)

      if collapsed and SD.STRIP_W then
        -- folded in a strip: a header bar, the title left, the unfold right
        local btn = C.ICON_SIZE
        ImGui.DrawList_AddRectFilled(dl, x, y, x + ww, y + wh, C.COL.header_bg, C.PANEL_RR)
        local n = track and (reaper.GetTrackNumSends(track, cat_of(track)) or 0) or 0
        local label = title_of(track) .. (n > 0 and (" · " .. n) or "")
        local _, th = ImGui.CalcTextSize(ctx, label)
        ImGui.DrawList_AddText(dl, x + 6, y + (wh - th) * 0.5, C.COL.header_dim, label)
        if not RECV then
          ImGui.SetCursorScreenPos(ctx, x + ww - btn * 2 - 9, y + (wh - btn) * 0.5)
          route_button(ctx, track, btn)
        end
        ImGui.SetCursorScreenPos(ctx, x + ww - btn - 3, y + (wh - btn) * 0.5)
        if W.icon_button(ctx, ID .. "exp", "expand", btn, false,
            "Expand " .. K.title:lower()) then
          toggle()
        end
      elseif collapsed then
        local btn = C.ICON_SIZE
        ImGui.SetCursorScreenPos(ctx, x + (ww - btn) * 0.5, y + 4)
        if W.icon_button(ctx, ID .. "exp", "expand", btn, false,
            "Expand " .. K.title:lower()) then
          toggle()
        end
        -- the routing lamps, under it
        local ty = y + 4 + btn + 6
        if not RECV then
          ImGui.SetCursorScreenPos(ctx, x + (ww - btn) * 0.5, y + 4 + btn + 6)
          route_button(ctx, track, btn)
          ty = ty + btn + 6
        end
        local n = track and (reaper.GetTrackNumSends(track, cat_of(track)) or 0) or 0
        W.vertical_text(ctx, dl, x + ww * 0.5, ty,
          title_of(track):upper() .. " " .. n, C.COL.header_dim, wh - (ty - y) - 6)
      else
        -- header
        ImGui.DrawList_AddRectFilled(dl, x, y, x + ww, y + C.HEADER_H, C.COL.header_bg, C.PANEL_RR,
          ImGui.DrawFlags_RoundCornersTop)
        ImGui.DrawList_AddLine(dl, x, y + C.HEADER_H, x + ww, y + C.HEADER_H,
          C.COL.panel_border, 1.0)
        ImGui.DrawList_AddRect(dl, x, y, x + ww, y + wh, C.COL.panel_border, C.PANEL_RR, 0, 1.0)
        local title = title_of(track)
        -- (in the header font, as a plugin panel's name)
        local hf = W.push_font(ctx, "head")
        local _, th = ImGui.CalcTextSize(ctx, title)
        ImGui.DrawList_AddText(dl, x + C.S(6), y + (C.HEADER_H - th) * 0.5,
          C.COL.header_text, title)
        W.pop_font(ctx, hf)
        local btn = C.ICON_SIZE

        -- Routing, to the left of the collapse control, on Sends only --
        -- Receives sits right beside it and would only repeat it. The
        -- lamps report what the panels cannot: the parent send, and
        -- whether anything is arriving from elsewhere.
        if not RECV then
          ImGui.SetCursorScreenPos(ctx, x + ww - btn * 2 - 9, y + 3)
          route_button(ctx, track, btn)
        end

        ImGui.SetCursorScreenPos(ctx, x + ww - btn - 3, y + 3)
        if W.icon_button(ctx, ID .. "col", "collapse", btn, false,
            "Collapse " .. K.title:lower()) then
          toggle()
        end

        if track then
          if SD.draw_sends(ctx, dl, x, y + C.HEADER_H, ww, wh - C.HEADER_H,
                           track, sends) then
            req.changed = true
          end
        end
      end
      ImGui.EndChild(ctx)
    else
      -- Culled: still occupy the space, or the parent's bounds
      -- never grow past it. See W.child_skipped.
      W.child_skipped(ctx, w, avail_h, sp_x, sp_y)
    end
    return w, req
  end

  -- Returns true when a send was removed, so the caller can rescan.
  function SD.draw_sends(ctx, dl, x, y, w, h, track, sends)
    local remove_idx = nil
    local noun = noun_of(track)
    local pad  = C.PANEL_PAD
    local rows = P.rows_for(h + C.HEADER_H)     -- same row count as a panel
    local gx, gy = x + pad, y + C.GRID_TOP_PAD

    -- cell(i) -> top-left of the i'th cell, flowing down then across, in
    -- double-width columns
    local function cell(i)
      local col = math.floor(i / rows)
      local row = i % rows
      return gx + col * (C.SEND_W + C.SEND_COL_GAP), gy + row * C.CELL_H
    end

    for n, sd in ipairs(sends) do
      local cxp, cyp = cell(n - 1)

      -- The destination's colour is a bar down the LEFT edge, the way a
      -- mixer marks a strip: down the side it costs four pixels and leaves
      -- the rest of the cell to its own contents, rather than competing
      -- with the name for the same row across the top.
      local BAR = 4
      ImGui.DrawList_AddRectFilled(dl, cxp + 2, cyp,
        cxp + 2 + BAR, cyp + C.CELL_H - C.S(4),
        sd.colour or (sd.hw and C.COL.header_dim) or C.COL.panel_border, 1.5)

      local ix  = cxp + 2 + BAR + 3          -- inside the bar
      local iw  = C.SEND_W - (ix - cxp) - 3  -- and what's left of the cell

      -- The name goes in the band the knob already reserves for a label,
      -- drawn across the rest of the cell rather than over one half of it.
      -- The knob itself stays at the TOP of its cell: lowering it would run
      -- its value readout off the bottom of the cell and put its face
      -- behind the name.
      local nm  = U.truncate(sd.name, 22)
      local ntw = ImGui.CalcTextSize(ctx, nm)
      while ntw > iw and #nm > 2 do
        nm = nm:sub(1, #nm - 1)
        ntw = ImGui.CalcTextSize(ctx, nm)
      end
      ImGui.DrawList_AddText(dl, ix, cyp, C.COL.label, nm)

      ImGui.SetCursorScreenPos(ctx, ix, cyp)
      local ch, nv, act = W.knob(ctx, ID .. "v" .. sd.idx, "",
        U.vol_to_fader(sd.vol), U.db_text(sd.vol),
        { tooltip = ("%s\n%s dB   %s"):format(sd.name, U.db_text(sd.vol),
            (sd.hw and ("output " .. sd.label)) or
            (sd.route == MIDI and "MIDI") or (sd.route == SIDECHAIN and "sidechain 3/4")
            or "direct 1/2") })
      -- Double-click is unity here, the same as the channel fader: a send
      -- at 0 dB is the thing you keep coming back to.
      if act and act.double_click then nv, ch = U.UNITY_POS, true end
      if ch then send_set(track, sd.idx, "D_VOL", U.fader_to_vol(nv)) end
      if act and act.right_click then ctx_send, want_ctx = sd.idx, true end

      -- The buttons are centred on the knob's FACE, not on the cell: the
      -- name sits above it and the value below, so the cell's own middle is
      -- a few pixels off from the thing the eye actually lines up with.
      local face  = W.knob_face_y(cyp)
      local rx    = ix + C.CELL_W + C.S(2)
      local rw    = C.SEND_W - (rx - cxp) - 3
      local bh, bgap = 15, 3
      local by1   = face - (bh * 2 + bgap) * 0.5
      local by2   = by1 + bh + bgap
      -- "M" is one letter; the mode button needs room for "DIR". The row
      -- is split to suit, rather than in half.
      local mw    = math.floor(rw * 0.4)
      local hw    = rw - mw - bgap
      -- Mute and the mode side by side: one is the send's own state, the
      -- other is where it lands, and stacking them would imply an order
      -- that isn't there.
      local hit, dbl = W.state_button(ctx, ID .. "m" .. sd.idx, "M", rx, by1, mw, bh,
        sd.mute, C.COL.mute_on, "Bypass this " .. noun)
      if hit or dbl then send_set(track, sd.idx, "B_MUTE", (dbl or sd.mute) and 0 or 1) end

      -- The mode: "DIR" for direct, "SC" lit for sidechain, a MIDI socket
      -- on blue for MIDI. A click steps DIR -> SC -> MIDI -> DIR; a
      -- double-click goes straight back to DIR.
      local tip = (not sd.hw) and (MODE_TIP[sd.route] .. "\nClick: " .. NEXT_MODE[sd.route] ..
                  "\nDouble-click: direct") or nil
      if sd.hw then
        -- An output's second button is where it goes: the device channels,
        -- and a click to move it.
        hit, dbl = W.state_button(ctx, ID .. "c" .. sd.idx, sd.label,
          rx + mw + bgap, by1, hw, bh, false, C.COL.accent,
          sd.name .. "\nClick: move to other outputs")
        if hit or dbl then ctx_send, want_ctx = sd.idx, true end
        hit, dbl = false, false
      elseif sd.route == MIDI then
        hit, dbl = W.state_icon(ctx, ID .. "c" .. sd.idx, "midi", rx + mw + bgap, by1,
          hw, bh, true, C.COL.midi_on, tip)
      else
        local sc = (sd.route == SIDECHAIN)
        hit, dbl = W.state_button(ctx, ID .. "c" .. sd.idx, sc and "SC" or "DIR",
          rx + mw + bgap, by1, hw, bh, sc, C.COL.knob_fill_bi, tip)
      end
      if sd.hw then -- nothing more: the click opened the menu
      elseif dbl then set_mode(track, sd.idx, DIRECT)
      elseif hit then set_mode(track, sd.idx, NEXT_MODE[sd.route]) end

      local is_pre = (sd.mode ~= POST)
      hit, dbl = W.state_button(ctx, ID .. "p" .. sd.idx, is_pre and "PRE" or "POST",
        rx, by2, rw, bh, is_pre, C.COL.accent,
        is_pre and "Pre-fader\nClick: post"
                or "Post-fader\nClick: pre")
      -- REAPER's own default for a new send is post-fader, so that is what
      -- a double-click goes back to.
      if dbl then send_set(track, sd.idx, "I_SENDMODE", POST)
      elseif hit then send_set(track, sd.idx, "I_SENDMODE", is_pre and POST or PRE) end

      -- Same corner, same badge as a parameter cell -- here it deletes the
      -- send itself rather than a control, which is why it says so.
      -- Inset past the colour bar: the two share the left edge, and the x
      -- would otherwise sit on top of it.
      if W.remove_badge(ctx, ID .. sd.idx, cxp, cyp, C.SEND_W, C.CELL_H,
                        "Remove " .. noun, BAR + 4) then
        remove_idx = sd.idx
      end
    end

    -- the add tile: simply the next cell on the grid, inset evenly inside
    -- it. Drawn at the cell's own corner it would carry all its slack on
    -- the right and read as pushed left -- most obviously with one column,
    -- where there is nothing beside it to blame the gap on.
    local cx0, cy0 = cell(#sends)
    local aw, ah = C.SEND_W - C.S(6), C.CELL_H - C.S(6)
    local ax, ay = cx0 + (C.SEND_W - aw) * 0.5, cy0 + (C.CELL_H - ah) * 0.5
    ImGui.SetCursorScreenPos(ctx, ax, ay)
    local pressed = ImGui.InvisibleButton(ctx, ID .. "add", aw, ah)
    local hovered = ImGui.IsItemHovered(ctx)
    local colr = hovered and C.COL.accent or C.COL.panel_border
    local dash, gap = 5, 4
    local function dashed_h(yy)
      local px = ax
      while px < ax + aw do
        ImGui.DrawList_AddLine(dl, px, yy, math.min(px + dash, ax + aw), yy, colr, 1.0)
        px = px + dash + gap
      end
    end
    local function dashed_v(xx)
      local py = ay
      while py < ay + ah do
        ImGui.DrawList_AddLine(dl, xx, py, xx, math.min(py + dash, ay + ah), colr, 1.0)
        py = py + dash + gap
      end
    end
    dashed_h(ay); dashed_h(ay + ah - 1); dashed_v(ax); dashed_v(ax + aw - 1)
    W.ICONS.plus(dl, ax + (aw - 18) * 0.5, ay + (ah - 18) * 0.5, 18,
      hovered and C.COL.icon_hot or C.COL.icon)
    W.tip(ctx, ID .. "add", (noun == "output") and "Add hardware output" or ("Add " .. noun),
      hovered, false)
    if pressed then SD.open_menu() end

    -- Deleted at the END of the frame, never in the middle of the loop:
    -- every send after this one shifts down by one, and the cells for them
    -- have already been drawn with the old indices.
    if remove_idx then
      reaper.Undo_BeginBlock()
      reaper.RemoveTrackSend(track, cat_of(track), remove_idx)
      reaper.Undo_EndBlock("ChannelView: remove " .. noun, -1)
      return true
    end
    return false
  end

  return SD
end   -- make

local SD = make("send")
SD.make = make
SD.track_menu_items = track_menu_items
return SD
