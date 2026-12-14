-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_ChannelView_FloatSelectedPlugin.lua -- open or close the selected
  plugin's window: the Float button in its panel's header.

  An action for a keyboard shortcut or a toolbar button. The selected
  plugin is the panel last clicked (outlined), in any of ChannelView's
  windows. The window drawing its panel does it, as its Float button
  would (Pro, with TS_FXFrame: a frame of ChannelView's). When none is
  drawing it, REAPER's own floating window opens or closes.
--]]

local NS, REQ = "TS_ChannelView", "plugin_act"
local tg, g = reaper.GetExtState(NS, "sel_fx"):match("^(%S+) (%S+)$")

local function alive(k)
  return reaper.time_precise() - (tonumber(reaper.GetExtState(NS, k)) or 0) < 2
end

-- the plugin's track and address (top level or input FX)
local function find()
  for i = -1, reaper.CountTracks(0) - 1 do
    local tr = (i < 0) and reaper.GetMasterTrack(0) or reaper.GetTrack(0, i)
    if reaper.GetTrackGUID(tr) == tg then
      for j = 0, reaper.TrackFX_GetCount(tr) - 1 do
        if reaper.TrackFX_GetFXGUID(tr, j) == g then return tr, j end
      end
      for j = 0, reaper.TrackFX_GetRecCount(tr) - 1 do
        if reaper.TrackFX_GetFXGUID(tr, 0x1000000 + j) == g then return tr, 0x1000000 + j end
      end
      return nil
    end
  end
end

local function native()
  local tr, addr = find()
  if not tr then return end
  reaper.TrackFX_Show(tr, addr, reaper.TrackFX_GetFloatingWindow(tr, addr) and 2 or 3)
end

if not g then
  reaper.defer(function() end)
elseif alive("cv_alive") or alive("rack_alive") or alive("tcp_alive") then
  local t0 = reaper.time_precise()
  local v = ("float %s %.3f"):format(g, t0)
  reaper.SetExtState(NS, REQ, v, false)
  -- not taken (its panel isn't showing): REAPER's window
  local function wait()
    if reaper.GetExtState(NS, REQ) ~= v then return end
    if reaper.time_precise() - t0 < 0.4 then reaper.defer(wait) return end
    reaper.DeleteExtState(NS, REQ, false)
    native()
  end
  reaper.defer(wait)
else
  native()
  reaper.defer(function() end)    -- no undo point
end
