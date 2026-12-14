-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_ChannelView_SelectedPluginOwnWindow.lua -- the selected plugin's
  panel between its controls, its own window and cropped: the
  plugin-window button in its header (Pro, with TS_FXFrame).

  An action for a keyboard shortcut or a toolbar button. The selected
  plugin is the panel last clicked (outlined), in any of ChannelView's
  windows; the window drawing its panel switches it.
--]]

local NS = "TS_ChannelView"
local _, g = reaper.GetExtState(NS, "sel_fx"):match("^(%S+) (%S+)$")
if g then
  reaper.SetExtState(NS, "plugin_act", ("gui %s %.3f"):format(g, reaper.time_precise()), false)
end
reaper.defer(function() end)    -- no undo point
