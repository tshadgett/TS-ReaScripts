-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_CV_Widgets.lua -- the controls a panel is made of.

  Everything is drawn onto the window's draw list rather than using
  ImGui's stock widgets, so a cell can be exactly CELL_W x CELL_H and the
  knob can look like a knob. Each widget occupies one full cell
  (name on top, control in the middle, value underneath) and returns
  `changed, new_normalised_value` plus a small table of interactions the
  panel may want to act on (right-click, double-click).
--]]

local C = require("TS_CV_Config")
local U = require("TS_CV_Util")
local ED = require("TS_CV_Edition")
local SW = ED.switches()
local KP = require("TS_CV_KnobParts")
local LT = ED.light()
local ST = require("TS_CV_Style")

local W   = {}

-- Standard draws a plugin's controls plainly: the default Arc knob, the
-- Flat button, no colours or looks of their own (those are Pro:
-- TS_CV_Edition). The options a control is drawn with, so.
local PLAIN = { style = true, look = true, cap = true, on_col = true, arc = true, img = true,
                style2 = true, look2 = true, cap2 = true, on_cols = true, ink = true, ink_of = true }
local function plain(o)
  if ED.PRO or not o then return o end
  local p = {}
  for k, v in pairs(o) do if not PLAIN[k] then p[k] = v end end
  return p
end
W.plain = plain

-- A control with no style of its own takes Options' default for
-- its kind (C.DEF): `fam` "knob", "button", "combo" or "fader". A copy
-- when it changes anything, so the caller's options are left alone.
local function defaulted(o, fam)
  local d = C.DEF
  if not o or o.style or o.look then return o end
  local st, col
  -- (a knob: its value arc too, when the default has one and it hasn't
  -- one of its own -- centred on a centred knob)
  local add_arc = fam == "knob" and d.knob_arc and o.arc == nil
  if fam == "knob" and d.knob_look then
    local c = {}
    for k, v in pairs(o) do c[k] = v end
    c.look = d.knob_look
    if d.knob_cap and not c.cap then c.cap = W.cap_col(d.knob_cap) end
    if add_arc then c.arc = c.bipolar and "mid" or "pos" end
    return c
  end
  if fam == "knob" then st, col = d.knob, d.knob_cap
  elseif fam == "button" then st, col = d.button, d.button_col
  elseif fam == "combo" then st = d.combo
  end
  if not st and not col and not add_arc then return o end
  local c = {}
  for k, v in pairs(o) do c[k] = v end
  c.style = st
  if add_arc then c.arc = c.bipolar and "mid" or "pos" end
  if fam == "knob" and col and not c.cap then c.cap = W.cap_col(col) end
  if fam == "button" and col and not c.on_col then c.on_col = W.lit_col(col) end
  return c
end
W.defaulted = defaulted
local ImGui                      -- injected by W.attach()

-- The band a cell reserves above its control for the parameter name.
-- Exposed because a caller that draws its OWN label -- the Sends panel,
-- which wants one name across a double-width cell -- has to put it in the
-- same band, and because a knob placed anywhere other than the top of its
-- cell pushes its value readout out of the bottom.
W.LABEL_H = 11

-- The vertical centre of a knob's face, given the top of its cell. The
-- Sends panel lines its buttons up on this; recomputing it there would be
-- two places to get the same three numbers right.
function W.knob_face_y(cell_top)
  return cell_top + W.LABEL_H + C.LABEL_GAP + C.KNOB_D * 0.5
end

local TAU        = math.pi * 2
local A_MIN      = math.pi * 0.75    -- sweep start: lower-left
local A_MAX      = math.pi * 2.25    -- sweep end:   lower-right
local A_SPAN     = A_MAX - A_MIN
local ARC_SEGS   = 32

function W.attach(imgui) ImGui = imgui; SW.attach(imgui); KP.attach(imgui); LT.attach(imgui); ST.attach(imgui, W) end

-- ---------------------------------------------------------------------
-- The 3D effect (View > 3D effect). While a panel is drawn with it, W.hw
-- is its strength (C.METAL_K) and knobs and buttons cast a soft shadow
-- down and to the right, as if lit from the top left; 0 otherwise. The arc
-- knob has none -- it's a printed scale, not a knob.
-- ---------------------------------------------------------------------
W.hw = 0

-- The shadows things standing on the panel cast (TS_CV_Light): a tight
-- contact shadow round the foot, and a soft drop shadow down and right,
-- further and softer the bigger the thing.
function W.hw_shadow_rect(dl, x1, y1, x2, y2, rr)
  if W.hw <= 0 then return end
  LT.rect(dl, x1, y1, x2, y2, rr, W.hw)
end
function W.hw_shadow_circle(dl, cx, cy, r, lift)
  lift = lift or 1                 -- how far it stands off the panel (TS_CV_Light)
  if W.hw <= 0 then return end
  LT.circle(dl, cx, cy, r, W.hw, lift)
end

-- Metal flake: a 128-px tile of fine speckle -- bright and dark grains
-- scattered evenly with no direction (brushed metal has one), the way
-- metallic paint looks close up -- the same recipe as the web page's.
-- Seeded, so it never shimmers. One tile for light plates and one for
-- dark, where white grains show far more. Needs ReaImGui 0.10 (an image
-- made from pixels); without it the flake is simply left out.
local FLAKE_N = 128
local flake = {}
local function flake_tile(ctx, light, k)
  local key = (light and "l" or "d") .. k
  if flake[key] ~= nil then return flake[key] or nil end
  flake[key] = false
  if not (ImGui.CreateImageFromSize and ImGui.Image_SetPixels_Array and reaper.new_array) then return nil end
  local ok, img = pcall(function()
    local N = FLAKE_N
    local px = reaper.new_array(N * N)
    local seed = 0x5eed1234
    local function rnd()          -- xorshift32
      seed = seed ~ ((seed << 13) & 0xffffffff)
      seed = seed ~ (seed >> 17)
      seed = seed ~ ((seed << 5) & 0xffffffff)
      return (seed & 0xffffffff) / 4294967296
    end
    local hiA = math.min(0.9, (light and 0.22 or 0.10) * k)
    local loA = math.min(0.9, (light and 0.07 or 0.14) * k)
    local dens = 0.035 * math.min(2.2, 0.6 + 0.4 * k)
    for i = 1, N * N do
      local r, v, a = rnd(), 0, 0
      if r < dens then v, a = 255, hiA * (0.3 + 0.7 * rnd())
      elseif r < dens * 2 then v, a = 0, loA * (0.3 + 0.7 * rnd())
      else v, a = (rnd() < 0.5) and 255 or 0, 0.02 * k * rnd() end
      px[i] = (v << 24) | (v << 16) | (v << 8) | math.floor(a * 255 + 0.5)
    end
    local im = ImGui.CreateImageFromSize(N, N)
    ImGui.Image_SetPixels_Array(im, 0, 0, N, N, px)
    ImGui.Attach(ctx, im)
    return im
  end)
  if ok and img then flake[key] = img end
  return flake[key] or nil
end
function W.clear_flake() flake = {} end

-- The metallic flake over x1..x2, y1..y2, tiled from the origin ox, oy
-- (the panel's, so neighbouring areas line up) and clipped to the area.
-- `light` picks the tile for a light surface.
function W.flake_rect(ctx, dl, x1, y1, x2, y2, light, ox, oy)
  if x2 <= x1 or y2 <= y1 then return end
  local img = flake_tile(ctx, light, C.METAL_K)
  if not img then return end
  local dpi = (ImGui.GetWindowDpiScale and ImGui.GetWindowDpiScale(ctx)) or 1
  local t = FLAKE_N / math.max(1, dpi)       -- one grain, one screen pixel
  ImGui.DrawList_PushClipRect(dl, x1, y1, x2, y2, true)
  local ty = oy + math.floor((y1 - oy) / t) * t
  while ty < y2 do
    local tx = ox + math.floor((x1 - ox) / t) * t
    while tx < x2 do
      ImGui.DrawList_AddImage(dl, img, tx, ty, tx + t, ty + t)
      tx = tx + t
    end
    ty = ty + t
  end
  ImGui.DrawList_PopClipRect(dl)
end

-- Metallic paint's sheen over a faceplate: a soft lift high on the left,
-- falling to a shade low on the right.
function W.metal_sheen(dl, x, y, w, h)
  local k = C.METAL_K
  local hi = math.floor(0x22 * math.min(2, k))
  local lo = math.floor(0x14 * math.min(2.5, k))
  ImGui.DrawList_AddRectFilledMultiColor(dl, x + 1, y + 1, x + w - 1, y + h - 1,
    0xffffff00 | hi, 0xffffff00 | (hi // 3), 0x00000000 | lo, 0x00000000)
end

-- The box's edges: lit along the top and left, falling away bottom and
-- right. Drawn after the border.
-- Rounds a box's corners after the fact: whatever was drawn square over
-- them (a faceplate's light and finish, a header or foot strip) is covered
-- outside the rounding by `col`, the colour behind the box.
function W.round_off(dl, x, y, w, h, r, col)
  if r < 0.5 then return end
  r = math.min(r, w * 0.5, h * 0.5)
  -- each corner: a quarter ring from the rounding out past the corner
  -- (r to r*sqrt 2 from its centre), stroked; what falls outside the box
  -- is clipped with it
  local pi = math.pi
  local mid, thick = r * (1 + math.sqrt(2)) * 0.5 + 0.5, r * (math.sqrt(2) - 1) + 2
  local corners = {
    { x + r, y + r, pi, 1.5 * pi },
    { x + w - r, y + r, 1.5 * pi, 2 * pi },
    { x + w - r, y + h - r, 0, 0.5 * pi },
    { x + r, y + h - r, 0.5 * pi, pi },
  }
  for _, c in ipairs(corners) do
    ImGui.DrawList_PathArcTo(dl, c[1], c[2], mid, c[3], c[4], 12)
    ImGui.DrawList_PathStroke(dl, col, 0, thick)
  end
end

function W.metal_edges(dl, x, y, w, h, k)
  local hi = 0xffffff00 | math.floor(0x3d * k)
  local lo = 0x00000000 | math.floor(0x4c * k)
  -- following the panel's corners (C.PANEL_RR): the straight runs stop
  -- where the rounding starts, and each corner's arc takes the light of
  -- the edges it joins (half and half where a lit edge meets a shaded one)
  -- (concentric with the edge's own rounding -- ImGui centres it half a
  -- pixel in -- so the light keeps the same pixel's distance from the
  -- edge all the way round)
  local r = math.max(0, math.min(C.PANEL_RR or 0, w * 0.5, h * 0.5) - 1)
  local e = math.max(2, r + 1.5)
  ImGui.DrawList_AddLine(dl, x + e, y + 1.5, x + w - e, y + 1.5, hi, 1.0)
  ImGui.DrawList_AddLine(dl, x + 1.5, y + e, x + 1.5, y + h - e, hi, 1.0)
  ImGui.DrawList_AddLine(dl, x + e, y + h - 1.5, x + w - e, y + h - 1.5, lo, 1.0)
  ImGui.DrawList_AddLine(dl, x + w - 1.5, y + e, x + w - 1.5, y + h - e, lo, 1.0)
  if r >= 1 then
    local pi = math.pi
    -- (a curve's antialiasing spreads a 1 px line over two, which halves
    -- a faint one: a little thicker and stronger, so it reads as the
    -- straight runs do)
    local hi2 = 0xffffff00 | math.floor(math.min(0xff, 0x3d * k * 1.4))
    local lo2 = 0x00000000 | math.floor(math.min(0xff, 0x4c * k * 1.4))
    local function corner(cx, cy, a0, a1, col)
      ImGui.DrawList_PathArcTo(dl, cx, cy, r, a0, a1, math.max(6, math.floor(r)))
      ImGui.DrawList_PathStroke(dl, (col == hi) and hi2 or lo2, 0, 1.4)
    end
    local l, t, rt, b = x + 1.5 + r, y + 1.5 + r, x + w - 1.5 - r, y + h - 1.5 - r
    corner(l, t, pi, 1.5 * pi, hi)                      -- top left: lit
    corner(rt, t, 1.5 * pi, 1.75 * pi, hi)              -- top right
    corner(rt, t, 1.75 * pi, 2 * pi, lo)
    corner(rt, b, 0, 0.5 * pi, lo)                      -- bottom right: shaded
    corner(l, b, 0.5 * pi, 0.75 * pi, lo)               -- bottom left
    corner(l, b, 0.75 * pi, pi, hi)
  end
end

-- A smaller font for meter readouts. Optional: without one the readout
-- falls back to the default size and stacks itself to fit.
local meter_font = nil
function W.set_meter_font(f) meter_font = f end

-- Options' text settings (C.FONTS: "text" the panels' text,
-- "head" their headers, "bar" the toolbars; each { name, size, b, i, u,
-- key }, nil for ReaImGui's own font at its own size). A font is made once
-- per name, weight and slant and kept with the context.
local fonts = {}
function W.font_of(ctx, f)
  if not f then return nil end
  local flags = (f.b and ImGui.FontFlags_Bold or 0) | (f.i and ImGui.FontFlags_Italic or 0)
  if not f.name and flags == 0 then return nil end
  local key = tostring(ctx) .. "|" .. (f.name or "sans-serif") .. "|" .. flags
  local font = fonts[key]
  if font == nil then
    local ok, made = pcall(ImGui.CreateFont, f.name or "sans-serif", flags)
    font = (ok and made) or false
    if font and not pcall(ImGui.Attach, ctx, font) then font = false end
    fonts[key] = font
  end
  return font or nil
end

-- Pushes one of the three ("text", "head", "bar"); true when it pushed,
-- for W.pop_font.
function W.push_font(ctx, which)
  local f = C.FONTS and C.FONTS[which]
  if not f then return false end
  ImGui.PushFont(ctx, W.font_of(ctx, f), f.size)
  return true
end
function W.pop_font(ctx, pushed) if pushed then ImGui.PopFont(ctx) end end

-- Whether that one is underlined, and a line under text at x, y, w wide
-- and h tall.
function W.underlined(which) local f = C.FONTS and C.FONTS[which]; return f and f.u or false end
function W.underline(dl, x, y, w, h, col)
  local ly = math.floor(y + h) + 0.5
  ImGui.DrawList_AddLine(dl, x, ly, x + w, ly, col, 1.0)
end

-- The smaller face, for readouts. Always a pair: when there is no font
-- attached both are no-ops, so the push and the pop stay balanced
-- whether or not one was ever set.
function W.push_small(ctx)
  if meter_font then ImGui.PushFont(ctx, meter_font, C.METER_FONT) end
end

function W.pop_small(ctx)
  if meter_font then ImGui.PopFont(ctx) end
end

-- How many channels a track's meter should show. REAPER never takes a
-- track below two, so in practice this always answers two -- which is
-- also what REAPER itself draws for a mono track, two bars, and this
-- deliberately matches it. A mono SOURCE on a stereo track has a silent
-- right channel and should look like it; do not "fix" this into
-- collapsing to one bar. The guard is only so that a track that did
-- report one channel gets one bar instead of a second pinned at -inf.
-- Two is the ceiling: at fifty pixels a third bar is a stripe.
function W.meter_channels(track)
  local n = track and reaper.GetMediaTrackInfo_Value(track, "I_NCHAN")
  n = math.floor(n or 2)
  return math.max(1, math.min(2, n))
end

-- The wheel is contested: a knob under the pointer uses it to change a
-- value, and the panel row uses it to scroll sideways. Widgets flag when
-- they've taken it, so the row can tell the difference instead of doing
-- both. Reset once per frame.
local wheel_used = false
-- Run at the start of every frame by each window (TS_CV_Thumbs' captures).
W.frame_hooks = {}
function W.begin_frame()
  wheel_used = false
  for _, f in pairs(W.frame_hooks) do f() end
end

-- Plugin pictures (TS_CV_Thumbs, Pro): the module, attached to this
-- window and ticking with it, or nil without Pro.
local thumbs
function W.thumbs()
  if thumbs == nil then
    thumbs = require("TS_CV_Edition").module("TS_CV_Thumbs") or false
    if thumbs then
      thumbs.attach(ImGui)
      W.frame_hooks.thumbs = thumbs.tick
    end
  end
  return thumbs or nil
end
-- The wheel as a control should see it: nothing while View > Use mouse
-- wheel on controls is off, so it goes on to scroll whatever's behind.
function W.control_wheel(ctx)
  if not C.WHEEL_CONTROLS then return 0 end
  return ImGui.GetMouseWheel(ctx)
end
function W.wheel_taken()   return wheel_used end
function W.take_wheel()    wheel_used = true end

-- ---------------------------------------------------------------------
-- tooltips
-- ---------------------------------------------------------------------
-- ImGui's own tooltip follows the pointer and vanishes the moment the
-- item stops being hovered -- which is exactly when you are dragging a
-- knob, since the pointer has usually left the cell by then. So these are
-- drawn by hand: the box appears where the pointer was when it opened,
-- stays put, and stays up for as long as the control is being held.
--
-- Drawn on the foreground list so it is above every panel and child
-- window regardless of what order those were drawn in.

local tips = {}        -- id -> { x, y }
local tip_now = nil    -- the one to paint at the end of the frame

function W.clear_tips() tips = {} end

-- `hovered` shows it; `active` keeps it up and frozen while dragging.
-- A control drawn with its name hidden (TS_CV_Panel): the name, for its
-- tooltip to start with.
W.tip_name = nil
function W.tip(ctx, id, text, hovered, active)
  if W.tip_name and W.tip_name ~= "" and (hovered or active) then
    local n = W.tip_name
    if not text or text == "" then text = n
    elseif text:sub(1, #n + 1) ~= n .. ":" then text = n .. ": " .. text end
  end
  if not text or text == "" then return end
  if not (hovered or active) then
    if not active then tips[id] = nil end
    return
  end
  local t = tips[id]
  if not t then
    local mx, my = ImGui.GetMousePos(ctx)
    t = { x = mx + 14, y = my + 18 }
    tips[id] = t
  end
  tip_now = { x = t.x, y = t.y, text = text }
end

-- A tooltip's box, edge and text: dark with light text, or on a light
-- panel (dark header text) a light box, so the text always shows.
function W.tip_cols()
  local text = C.COL.header_text
  if U.is_light(text) then return 0x0d1116f0, C.COL.knob_ring, text end
  return U.with_alpha(U.lighten(C.COL.panel_bg, 0.6), 0xf4), C.COL.knob_ring, text
end

-- Painted once, after everything else, so nothing can cover it.
function W.draw_tip(ctx)
  local t = tip_now
  tip_now = nil
  if not t then return end

  local dl = ImGui.GetForegroundDrawList(ctx)
  local pad = 5
  local tw, th = ImGui.CalcTextSize(ctx, t.text)

  local x, y = t.x, t.y

  -- Keep it inside the WINDOW, not merely on the screen.
  --
  -- The foreground draw list is clipped to the window ReaImGui is drawing
  -- into, so a tooltip that fits on the monitor but hangs past the right
  -- edge of a docked ChannelView is simply cut off -- which is exactly
  -- what happens to every tooltip in the Sends panel, since that panel IS
  -- the right edge. Clamping to the viewport alone does not help, since
  -- the window itself can end well short of the viewport's own edge.
  --
  -- It flips to the other side of the pointer rather than merely sliding,
  -- so the box never ends up covering the control it describes.
  local bx0, by0, bx1, by1
  if ImGui.GetWindowPos then
    local wx, wy = ImGui.GetWindowPos(ctx)
    local ww, wh = ImGui.GetWindowSize(ctx)
    bx0, by0, bx1, by1 = wx, wy, wx + ww, wy + wh
  end
  local vp = ImGui.GetMainViewport and ImGui.GetMainViewport(ctx)
  if vp then
    local vx, vy = ImGui.Viewport_GetWorkPos(vp)
    local vw, vh = ImGui.Viewport_GetWorkSize(vp)
    -- Whichever is tighter, so neither the window nor the monitor is
    -- overrun when the window is only partly on screen.
    bx0 = bx0 and math.max(bx0, vx) or vx
    by0 = by0 and math.max(by0, vy) or vy
    bx1 = bx1 and math.min(bx1, vx + vw) or (vx + vw)
    by1 = by1 and math.min(by1, vy + vh) or (vy + vh)
  end
  if bx0 then
    if x + tw + pad > bx1 then x = t.x - tw - 28 end
    if x - pad < bx0 then x = bx0 + pad end
    if y + th + pad > by1 then y = t.y - th - 26 end
    if y - pad < by0 then y = by0 + pad end
  end

  local bg, ring, ink = W.tip_cols()
  ImGui.DrawList_AddRectFilled(dl, x - pad, y - pad + 1,
    x + tw + pad, y + th + pad - 1, bg, 3.0)
  ImGui.DrawList_AddRect(dl, x - pad, y - pad + 1,
    x + tw + pad, y + th + pad - 1, ring, 3.0, 0, 1.0)
  ImGui.DrawList_AddText(dl, x, y, ink, t.text)
end

-- The tooltip waiting to be painted, taken off (nil when there's none),
-- and one put back: a window drawn over ChannelView (a canvas's side
-- panel) takes the one its own controls set and paints it with
-- W.tip_window, so the window can't cover it.
function W.take_tip()
  local t = tip_now
  tip_now = nil
  return t
end
function W.put_tip(t) if t then tip_now = t end end

-- A tooltip from W.take_tip in a tooltip window of its own, above every
-- other window, in the same place and colours as W.draw_tip's.
function W.tip_window(ctx, t)
  if not t then return end
  local pad = 5
  local tw, th = ImGui.CalcTextSize(ctx, t.text)
  local x, y = t.x, t.y
  local vp = ImGui.GetMainViewport and ImGui.GetMainViewport(ctx)
  if vp then
    local vx, vy = ImGui.Viewport_GetWorkPos(vp)
    local vw, vh = ImGui.Viewport_GetWorkSize(vp)
    if x + tw + pad > vx + vw then x = t.x - tw - 28 end
    if x - pad < vx then x = vx + pad end
    if y + th + pad > vy + vh then y = t.y - th - 26 end
    if y - pad < vy then y = vy + pad end
  end
  ImGui.SetNextWindowPos(ctx, x - pad, y - pad + 1)
  local bg, ring, ink = W.tip_cols()
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, bg)
  ImGui.PushStyleColor(ctx, ImGui.Col_Border, ring)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, ink)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, pad, pad - 1)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupRounding, 3)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_PopupBorderSize, 1)
  if ImGui.BeginTooltip(ctx) then
    ImGui.Text(ctx, t.text)
    ImGui.EndTooltip(ctx)
  end
  ImGui.PopStyleVar(ctx, 3)
  ImGui.PopStyleColor(ctx, 3)
end

-- ---------------------------------------------------------------------
-- small helpers
-- ---------------------------------------------------------------------

-- A name too wide for its cell is abbreviated (U.abbreviate: short forms,
-- then vowels, then cut) when `abbrev`; anything else -- a value, whose
-- digits all matter -- is simply cut. The result is kept per text, width
-- and font size, so the work is done once, not every frame.
local fit_cache, fit_count = {}, 0

local function centred_text(ctx, dl, cx, y, text, col, max_w, abbrev)
  if not text or text == "" then return end
  local tw, th = ImGui.CalcTextSize(ctx, text)
  if max_w and tw > max_w then
    local tf = C.FONTS and C.FONTS.text
    local key = text .. "\0" .. math.floor(max_w) .. "\0" .. th .. (abbrev and "a" or "") .. (tf and tf.key or "")
    local fitted = fit_cache[key]
    if not fitted then
      local function fits(s) return ImGui.CalcTextSize(ctx, s) <= max_w end
      if abbrev then
        fitted = U.abbreviate(text, fits)
      else
        fitted = text:sub(1, 1)
        for n = #text - 1, 1, -1 do
          local t = text:sub(1, n) .. "."
          if fits(t) then fitted = t break end
        end
      end
      if fit_count > 4000 then fit_cache, fit_count = {}, 0 end
      fit_cache[key] = fitted
      fit_count = fit_count + 1
    end
    text = fitted
    tw = ImGui.CalcTextSize(ctx, text)
  end
  ImGui.DrawList_AddText(dl, cx - tw * 0.5, y, col, text)
  if W.underlined("text") then W.underline(dl, cx - tw * 0.5, y, tw, th, col) end
  return th, tw
end

W.centred_text = centred_text

local function arc(dl, cx, cy, r, a0, a1, col, thick)
  if math.abs(a1 - a0) < 1e-4 then return end
  ImGui.DrawList_PathArcTo(dl, cx, cy, r, a0, a1, ARC_SEGS)
  ImGui.DrawList_PathStroke(dl, col, 0, thick)
end

-- Vertical-drag value editing shared by knob and (horizontally) combo.
-- Returns the new value, or nil when nothing moved this frame.
local function drag_value(ctx, value)
  local _, dy = ImGui.GetMouseDelta(ctx)
  if dy == 0 then return nil end
  local mods = ImGui.GetKeyMods(ctx)
  local sens = C.DRAG_SENS
  if (mods & ImGui.Mod_Shift) ~= 0 then sens = sens * C.FINE_MULT end
  local v = value - dy * sens
  return math.max(0, math.min(1, v))
end
W.drag_value = drag_value

-- A drag's own running position, kept between frames for as long as the
-- button is held. Starting each frame from the value read back from the
-- plugin would lose every move smaller than half a step wherever the value
-- lands on a grid -- a stepped knob's snapping, or a plugin that rounds
-- its own stepped parameter -- so a slow drag would never get anywhere.
-- The pointer's travel adds up here, and only what's sent is snapped.
-- `key` is the control's id (plus a part, for a control with two).
-- W.drag_done forgets it when the button lets go.
local drag_raw = {}
function W.drag_from(ctx, key, value)
  local raw = drag_raw[key]
  if raw == nil then raw = value end
  local nv = drag_value(ctx, raw)
  drag_raw[key] = nv or raw
  return nv
end
function W.drag_done(key) drag_raw[key] = nil end

-- A stepped value's nearest position: the plugin's own choices when they're
-- known (`snaps`, their places 0..1, any order), else the even grid of
-- `st`, else the value as it is.
local function snap_to(v, st, snaps)
  if snaps and #snaps > 1 then
    local best, bd = v, math.huge
    for i = 1, #snaps do
      local d = math.abs(snaps[i] - v)
      if d < bd then best, bd = snaps[i], d end
    end
    return best
  end
  if st then return math.max(0, math.min(1, math.floor(v / st + 0.5) * st)) end
  return v
end
W.snap_to = snap_to

-- One notch of the wheel on a stepped value: the next position up or down.
local function snap_bump(v, st, snaps, dir)
  if snaps and #snaps > 1 then
    local list = {}
    for i = 1, #snaps do list[i] = snaps[i] end
    table.sort(list)
    local at, bd = 1, math.huge
    for i = 1, #list do
      local d = math.abs(list[i] - v)
      if d < bd then at, bd = i, d end
    end
    return list[math.max(1, math.min(#list, at + dir))]
  end
  local k = math.floor(v / st + 0.5) + dir
  return math.max(0, math.min(1, k * st))
end

-- A modulator's ring round a knob (TS_CV_Mod / TS_CV_ModRack): the arc
-- the value can swing over, in the modulator's colour, and a dot where it
-- is right now. `ring` = { col, lo, hi, live (0..1, or nil), hot }.
-- A macro's range (TS_CV_Mod) has `ends` = { from, to }: where the
-- control sits at 0% and at 100%, each a handle you can drag.
function W.ring_radius(r) return r + math.max(4.0, r * 0.32) end
function W.ring_point(cx, cy, r, v)
  local a = A_MIN + A_SPAN * v
  local rr = W.ring_radius(r)
  return cx + math.cos(a) * rr, cy + math.sin(a) * rr
end
-- The value at the pointer's angle round a knob; past either end of the
-- sweep (the gap at the bottom) it's the nearer end.
function W.ring_value(cx, cy, mx, my)
  local a = math.atan(my - cy, mx - cx)
  while a < A_MIN do a = a + 2 * math.pi end
  while a >= A_MIN + 2 * math.pi do a = a - 2 * math.pi end
  local v = (a - A_MIN) / A_SPAN
  if v > 1 then
    local gap = (2 * math.pi - A_SPAN) / A_SPAN
    v = (v - 1 < gap * 0.5) and 1 or 0
  end
  return math.max(0, math.min(1, v))
end
function W.mod_ring(dl, cx, cy, r, ring)
  local rr = W.ring_radius(r)
  local a0, a1 = A_MIN + A_SPAN * ring.lo, A_MIN + A_SPAN * ring.hi
  if a1 - a0 < 0.04 then a1 = a0 + 0.04 end
  ImGui.DrawList_PathClear(dl)
  ImGui.DrawList_PathArcTo(dl, cx, cy, rr, a0, a1, 24)
  ImGui.DrawList_PathStroke(dl, U.with_alpha(ring.col, ring.hot and 0xe0 or 0x90), 0, ring.hot and 3.0 or 2.2)
  if ring.ends then
    local hr = math.max(3.2, r * 0.2)
    for e = 1, #ring.ends do
      local hx, hy = W.ring_point(cx, cy, r, ring.ends[e])
      ImGui.DrawList_AddCircleFilled(dl, hx, hy, hr, C.COL.panel_bg, 12)
      ImGui.DrawList_AddCircle(dl, hx, hy, hr, ring.col, 12, (ring.hot_end == e) and 2.4 or 1.6)
    end
  end
  if ring.live then
    local a = A_MIN + A_SPAN * ring.live
    ImGui.DrawList_AddCircleFilled(dl, cx + math.cos(a) * rr, cy + math.sin(a) * rr,
      math.max(2.2, r * 0.13), ring.col, 10)
  end
end

-- ---------------------------------------------------------------------
-- knob faces
-- ---------------------------------------------------------------------
-- What a knob looks like, apart from what it does: W.knob draws one in its
-- cell, the Style menu draws small ones as previews. `o` is
--   style    "arc" (the theme's own), "skirted", "pointer", "trim", "nose",
--            "bar", "fluted", "bezel", "rbezel" or "hifi"
--   cap      the cap colour, or nil for the style's usual one
--   bipolar  fill from the centre (arc) / no difference (the others)
--   dim      the plugin is bypassed: everything at reduced strength
--   hot      hovered or being turned
--
-- The hardware faces are drawn in a design space of their own, scaled so
-- the knob's BODY -- the skirt, the pointer's reach, the trim pot's rim --
-- is the same size as the arc knob's: one set of numbers serves the
-- 34-pixel panel knob and the preview in the menu alike. (Scaling the
-- whole design, ticks included, into the arc's circle would leave the
-- bodies a third smaller than the arc beside them.) The scale ticks sit
-- just OUTSIDE the body, a fixed few pixels, in the air between the name
-- and the knob; they use knob_ring, which a faceplate retints, so they
-- read on cream as well as on charcoal.
local FACE_BODY = { skirted = 38, pointer = 43, trim = 47,   -- trim sits a size down
                    nose = 40, bar = 37, fluted = 38, bezel = 38,
                    rbezel = 38, hifi = 38, led = 40 }

-- The LED-ring encoder: a ring of little lamps close round a dark knurled
-- knob, lit up to the value (out from the centre when the control is
-- centred), in the cap colour -- the theme's accent unless one is chosen.
-- The lamps are its scale, so it draws no ticks of its own.
local LED_N, LED_AT, LED_DOT, LED_KNOB = 15, 38, 3.0, 31

-- A numbered scale's ticks: at each of `marks` (0..1 along the sweep),
-- just outside a face of radius r. Returns how far out they reach.
local function mark_ticks(dl, cx, cy, r, marks, col)
  local r0, r1 = r + 1.5, r + math.max(2.5, r * 0.26)
  for _, m in ipairs(marks) do
    local t = A_MIN + A_SPAN * m
    local c, s = math.cos(t), math.sin(t)
    ImGui.DrawList_AddLine(dl, cx + c * r0, cy + s * r0, cx + c * r1, cy + s * r1, col, 1.0)
  end
  return r1
end
W.mark_reach = function(r) return r + math.max(2.5, r * 0.26) end

-- A knob's value arc, in place of its scale's ticks or dots (Style >
-- Value arc): the track round the travel, lit from the start ("pos"), from
-- the end back ("neg") or out from the middle ("mid", with a mark there)
-- to the value, in the theme's fill (its centred fill for "mid"), or
-- `own`, a colour of the knob's (Style > Value arc > its colour).
local function value_arc(dl, cx, cy, r, v, mode, dim, own)
  local r0, r1 = r + 1.5, r + math.max(2.5, r * 0.26)
  local rr, w = (r0 + r1) * 0.5, math.max(2.0, (r1 - r0) * 0.8)
  local a = A_MIN + A_SPAN * v
  arc(dl, cx, cy, rr, A_MIN, A_MAX, C.COL.knob_track, w)
  local col = own or ((mode == "mid") and C.COL.knob_fill_bi or C.COL.knob_fill)
  if dim then col = U.with_alpha(col, 0x66) end
  if mode == "neg" then arc(dl, cx, cy, rr, a, A_MAX, col, w)
  elseif mode == "mid" then
    local am = A_MIN + A_SPAN * 0.5
    arc(dl, cx, cy, rr, math.min(a, am), math.max(a, am), col, w)
    ImGui.DrawList_AddLine(dl, cx + math.cos(am) * (r0 - 1), cy + math.sin(am) * (r0 - 1),
      cx + math.cos(am) * (r1 + 1), cy + math.sin(am) * (r1 + 1), C.COL.knob_ring, 1.0)
  else arc(dl, cx, cy, rr, A_MIN, a, col, w) end
end

-- Light falls from the top left on every hardware face, as on the
-- faceplate texture: the angle it comes from, in screen terms.
local LIGHT_A = math.atan(-0.8, -0.6)

-- One colour `t` (0..1) of the way from `a` to `b`, alpha from `a`.
local function lerp_col(a, b, t)
  t = math.max(0, math.min(1, t))
  local out = 0
  for _, sh in ipairs({ 24, 16, 8 }) do
    local x, y = (a >> sh) & 0xff, (b >> sh) & 0xff
    out = out | (math.floor(x + (y - x) * t + 0.5) << sh)
  end
  return out | (a & 0xff)
end

-- How much light a surface facing angle `t` catches: 0 away, 1 toward.
local function lit(t) return (math.cos(t - LIGHT_A) + 1) * 0.5 end

-- A turned metal cap of radius `cr` at (cx, cy) in colour `cap`: lit from
-- the top left and darker bottom right, with the bow-tie sheen of
-- brushed metal running across it and a few machining rings. The sheen
-- belongs to the light, so it stays put as the knob turns.
local function metal_cap(dl, cx, cy, cr, cap, k, hot, fd)
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, cr, fd(lerp_col(cap, 0x000000ff, 0.28)), 32)
  ImGui.DrawList_AddCircleFilled(dl, cx - cr * 0.06, cy - cr * 0.08, cr * 0.9,
    fd(hot and U.lighten(cap, 0.08) or cap), 32)
  -- the sheen: two narrow wedges either side of the centre, across the light
  local d = LIGHT_A + math.pi * 0.5
  local w = math.rad(14)
  for _, s in ipairs({ d, d + math.pi }) do
    ImGui.DrawList_AddTriangleFilled(dl, cx, cy,
      cx + math.cos(s - w) * cr * 0.9, cy + math.sin(s - w) * cr * 0.9,
      cx + math.cos(s + w) * cr * 0.9, cy + math.sin(s + w) * cr * 0.9,
      fd(U.is_light(cap) and 0xffffff55 or 0xffffff26))
  end
  if cr >= 7 then
    for ring = 0.35, 0.8, 0.22 do
      ImGui.DrawList_AddCircle(dl, cx, cy, cr * ring, fd(0x0000000e), 24, 1.0)
    end
  end
  ImGui.DrawList_AddCircle(dl, cx, cy, cr, fd(0x00000080), 32, math.max(1.0, 1.1 * k))
end

-- The fluted knob: one round, domed body in the cap colour (black unless
-- one is chosen) with finger flutes pressed into it near the edge -- dark
-- ovals that turn with it -- a soft light on its top left, and a white
-- pointer running from near the centre out between two flutes.
local FLUTE_R, FLUTE_N, FLUTE_AT = 36, 8, 28.5     -- the body, its flutes, where they sit
local FLUTE_LEN, FLUTE_W         = 4.5, 7.5        -- half a flute's length (around), its width

-- The bezel knob: a black centre (the cap colour) in a wide polished
-- chrome ring, the ring's light fixed while a dark notch in it turns. The
-- reverse bezel swaps them: a satin black ring round a turned-metal
-- centre (the cap colour, silver unless chosen), with a white pointer on
-- the ring.
local BEZEL_R, BEZEL_IN, BEZEL_SEG = 37, 22.5, 48

-- The hi-fi knob: a solid turned-aluminium cylinder (the cap colour,
-- silver unless chosen). Its face is spun metal -- the light catches it
-- along one axis and falls off across the other, the way a conic brushed
-- finish does, and stays put as the knob turns -- inside a narrow bevel
-- that catches the light on top. The pointer is a short dark line cut in
-- the face near its edge.
local HIFI_R, HIFI_FACE = 37, 0.86

-- A lit ring between radii `ri` and `R`, drawn segment by segment: `lo`
-- facing away from the light to `hi` facing it (sharpened by `pw`), with
-- a weaker glint opposite, the way a polished cone reflects.
local function lit_ring(dl, cx, cy, R, ri, lo, hi, pw, glint_amt, fd)
  local n = BEZEL_SEG
  for i = 0, n - 1 do
    local t0, t1 = i * TAU / n, (i + 1) * TAU / n
    local tm = (t0 + t1) * 0.5
    local glint = math.max(0, math.cos(tm - LIGHT_A - math.pi)) ^ 6 * glint_amt
    local col = lerp_col(lo, hi, math.max(lit(tm) ^ pw, glint))
    local c0, s0, c1, s1 = math.cos(t0), math.sin(t0), math.cos(t1), math.sin(t1)
    ImGui.DrawList_AddQuadFilled(dl, cx + c0 * R, cy + s0 * R, cx + c1 * R, cy + s1 * R,
      cx + c1 * ri, cy + s1 * ri, cx + c0 * ri, cy + s0 * ri, fd(col))
  end
end

-- The bar knob: a round dome with a raised bar right across it, the bar
-- being the grip and one end of it the pointer, marked by a short dark
-- line. The cap colour is the whole knob's, dome and bar (silver unless
-- one is chosen). The light comes from the top left, as on the faceplate
-- texture: the dome is darker toward the bottom right, and of the bar's
-- two long edges the one facing the light is bright and the other dark,
-- whichever way the knob is turned.
local BAR_R, BAR_HALF = 36, 9.0        -- the dome's radius, half the bar's width
local BAR_SLOPE, BAR_FALL = 3.5, 2.5   -- the bar's sloping sides, and the shadow beyond one

-- The round-nose knob: a neutral grey body with a short nose, the nose
-- being the pointer -- no line on the cap -- and the colour only in the
-- round cap set into its centre. The nose is a trapezium whose wide end
-- sits on the circle and whose narrow end is the blunt tip; it's drawn as
-- a circle and two triangles (no polygon call needed), and outlined the
-- same way: round the back, then out along the nose and back.
local NOSE_R, NOSE_TIP = 33, 41.5
local NOSE_HALF  = math.rad(15)        -- the nose's base, either side of the pointer
local NOSE_FLAT  = 2.2                 -- half the width of the blunt tip
local NOSE_CAP   = 0.72                -- the coloured cap's radius, of the body's

-- The shadow a hardware knob casts with the 3D effect: the shape of its
-- body -- a disc for the round ones, the pointer for the pointer, the disc
-- and its nose for the nose -- not a circle the size of its whole sweep.
local function knob_shadow(dl, style, cx, cy, k, a)
  local ca, sa = math.cos(a), math.sin(a)
  if style == "pointer" then
    return          -- drawn with it, the shape of it (KP.pointer_body)
  elseif style == "nose" then
    W.hw_shadow_circle(dl, cx, cy, NOSE_R * k)
    -- and the nose's, layer by layer as the disc's
    local R = NOSE_R * k
    for _, l in ipairs((LT.drop(R, W.hw))) do
      local dx, dy = l[1], l[2]
      local tx, ty = cx + ca * NOSE_TIP * k + dx, cy + sa * NOSE_TIP * k + dy
      local p1x, p1y = cx + math.cos(a + NOSE_HALF) * R + dx, cy + math.sin(a + NOSE_HALF) * R + dy
      local p2x, p2y = cx + math.cos(a - NOSE_HALF) * R + dx, cy + math.sin(a - NOSE_HALF) * R + dy
      ImGui.DrawList_AddTriangleFilled(dl, p1x, p1y, tx, ty, p2x, p2y, l[4])
    end
    return
  end
  local body = { skirted = 37, trim = 40, bar = BAR_R, fluted = FLUTE_R,
                 bezel = BEZEL_R, rbezel = BEZEL_R, hifi = HIFI_R, led = LED_KNOB }
  W.hw_shadow_circle(dl, cx, cy, (body[style] or 37) * k)
end

local function cap_ink(cap)
  return U.is_light(cap) and 0x1d1e20ff or 0xf3f3f1ff
end

-- The Studio knob: a shaded round body, lighter toward the top
-- left, with a soft drop beneath it and a white pointer; the value is a
-- thin arc just outside the body, with no track under it.
local function face_studio(dl, cx, cy, r, v, o)
  local a = A_MIN + A_SPAN * v
  local mid = (o.arc == "mid") or (o.arc == nil and o.bipolar)
  local fill_col = o.cap or (mid and C.COL.knob_fill_bi or C.COL.knob_fill)
  if o.dim then fill_col = U.with_alpha(fill_col, 0x66) end
  local R = r - 1
  if o.arc == "neg" then
    arc(dl, cx, cy, R, a, A_MAX, fill_col, 2.2)
  elseif mid then
    local a_mid = A_MIN + A_SPAN * 0.5
    if math.abs(a - a_mid) > 0.01 then
      arc(dl, cx, cy, R, math.min(a, a_mid), math.max(a, a_mid), fill_col, 2.2)
    end
  elseif v > 0.002 then
    arc(dl, cx, cy, R, A_MIN, a, fill_col, 2.2)
  end
  local rb = r - 5
  ImGui.DrawList_AddCircleFilled(dl, cx + 0.8, cy + 1.8, rb + 0.6, 0x00000070, 32)
  local dark = U.tint(C.COL.knob_body, 0x000000ff, 0.35)
  local lite = U.lighten(C.COL.knob_body, o.hot and 0.28 or 0.22)
  local n = 7
  for i = 0, n - 1 do               -- the shading: rings toward the light
    local t = i / (n - 1)
    local rr = rb * (1 - t * 0.78)
    local off = rb * 0.22 * t
    ImGui.DrawList_AddCircleFilled(dl, cx - off, cy - off, rr, lerp_col(dark, lite, t ^ 0.8), 32)
  end
  ImGui.DrawList_AddCircle(dl, cx, cy, rb, 0x0f1012ff, 32, 1.0)
  local p1, p2 = rb * 0.35, rb - 1.5
  ImGui.DrawList_AddLine(dl, cx + math.cos(a) * p1, cy + math.sin(a) * p1,
    cx + math.cos(a) * p2, cy + math.sin(a) * p2, o.dim and 0xf2f2f288 or 0xf2f2f2ff, 2.0)
  if o.marks then mark_ticks(dl, cx, cy, r, o.marks, C.COL.knob_ring) end
end

local function face_arc(dl, cx, cy, r, v, o)
  local a = A_MIN + A_SPAN * v
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, r,
    o.hot and C.COL.knob_body_hi or C.COL.knob_body, 32)
  arc(dl, cx, cy, r - 2, A_MIN, A_MAX, C.COL.knob_track, 3.0)

  -- its value arc's way (Style > Value arc), else centred or not
  local mid = (o.arc == "mid") or (o.arc == nil and o.bipolar)
  local fill_col = o.cap or (mid and C.COL.knob_fill_bi or C.COL.knob_fill)
  if o.dim then fill_col = U.with_alpha(fill_col, 0x66) end
  if o.arc == "neg" then
    arc(dl, cx, cy, r - 2, a, A_MAX, fill_col, 3.0)
  elseif mid then
    local a_mid = A_MIN + A_SPAN * 0.5
    if a >= a_mid then arc(dl, cx, cy, r - 2, a_mid, a, fill_col, 3.0)
    else               arc(dl, cx, cy, r - 2, a, a_mid, fill_col, 3.0) end
    -- centre detent tick
    local mx, my = cx + math.cos(a_mid) * (r - 5), cy + math.sin(a_mid) * (r - 5)
    local mx2, my2 = cx + math.cos(a_mid) * (r + 1), cy + math.sin(a_mid) * (r + 1)
    ImGui.DrawList_AddLine(dl, mx, my, mx2, my2, C.COL.knob_ring, 1.0)
  else
    arc(dl, cx, cy, r - 2, A_MIN, a, fill_col, 3.0)
  end

  -- pointer (shorter with the value inside)
  local p0 = o.short and 0.62 or 0.30
  local px1, py1 = cx + math.cos(a) * (r * p0), cy + math.sin(a) * (r * p0)
  local px2, py2 = cx + math.cos(a) * (r - 5),    cy + math.sin(a) * (r - 5)
  ImGui.DrawList_AddLine(dl, px1, py1, px2, py2, C.COL.knob_pointer, 2.0)
  ImGui.DrawList_AddCircle(dl, cx, cy, r, C.COL.knob_ring, 32, 1.0)
  if o.marks then mark_ticks(dl, cx, cy, r, o.marks, C.COL.knob_ring) end
end

-- The Minimal knob: the arc alone, no body or rim, and a pointer from the
-- centre out to the arc in the arc's colour.
local function face_minimal(dl, cx, cy, r, v, o)
  local a = A_MIN + A_SPAN * v
  arc(dl, cx, cy, r - 2, A_MIN, A_MAX, o.hot and C.COL.knob_ring or C.COL.knob_track, 3.0)
  local mid = (o.arc == "mid") or (o.arc == nil and o.bipolar)
  local fill_col = o.cap or (mid and C.COL.knob_fill_bi or C.COL.knob_fill)
  if o.dim then fill_col = U.with_alpha(fill_col, 0x66) end
  if o.arc == "neg" then
    arc(dl, cx, cy, r - 2, a, A_MAX, fill_col, 3.0)
  elseif mid then
    local a_mid = A_MIN + A_SPAN * 0.5
    if a >= a_mid then arc(dl, cx, cy, r - 2, a_mid, a, fill_col, 3.0)
    else               arc(dl, cx, cy, r - 2, a, a_mid, fill_col, 3.0) end
  else
    arc(dl, cx, cy, r - 2, A_MIN, a, fill_col, 3.0)
  end
  local px2, py2 = cx + math.cos(a) * (r - 2), cy + math.sin(a) * (r - 2)
  ImGui.DrawList_AddLine(dl, cx, cy, px2, py2, fill_col, 2.0)
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, 1.4, fill_col, 8)
  if o.marks then mark_ticks(dl, cx, cy, r, o.marks, C.COL.knob_ring) end
end

-- a strip or row in its track's colour (Group looks ▸ Background)
-- ---------------------------------------------------------------------
-- On a tinted body the theme's neutral greys -- the meter's slot, the
-- fader's, the buttons, the dropdown, the outlines -- lie over the colour
-- like a grey film. For the length of its draw they're swapped for shades
-- of the body itself, and the dim labels for a pale tint of the track's
-- colour; W.pop_tinted puts the theme back. `body` the tinted background,
-- `col` the track's colour (0xRRGGBBAA).
local function shade_of(c, k) return U.tint(c, 0x000000ff, k) end
function W.tinted_inks(body, col)
  local pale = U.tint(0xffffffff, col, 0.30)
  return {
    knob_body    = shade_of(body, 0.58),   -- the meter's slot, a dropdown
    knob_track   = shade_of(body, 0.42),   -- the fader's slot
    toggle_off   = shade_of(body, 0.30),   -- a button, off
    knob_body_hi = U.tint(body, 0xffffffff, 0.08),  -- a button, hovered
    knob_ring    = shade_of(body, 0.28),   -- outlines, ticks, a knob's rim
    panel_border = shade_of(body, 0.35),   -- the strip's own edge
    header_dim   = U.tint(pale, body, 0.25),
    label        = pale,
  }
end
function W.push_tinted(body, col)
  if not (body and col) then return nil end
  local saved = {}
  for k, v in pairs(W.tinted_inks(body, col)) do
    saved[k] = C.COL[k]
    C.COL[k] = v
  end
  return saved
end
function W.pop_tinted(saved)
  if not saved then return end
  for k, v in pairs(saved) do C.COL[k] = v end
end

-- A cap colour by name (C.CAPS), or nil for none chosen. "accent" is the
-- theme's own, so it follows Hue/Tint like the arc does.
-- A custom one (#rrggbb, from the colour picker) is that colour.
function W.cap_col(key)
  local c = key and C.CAP[key]
  if not c then
    local rgb = C.custom_rgb(key)
    return rgb and ((rgb << 8) | 0xff) or nil
  end
  return c.col or C.COL.knob_fill
end

-- What a toggle or button row lights up in: a colour from C.TOGGLE_COLS
-- by name, or a custom one (#rrggbb); nil for the theme's own.
function W.lit_col(key)
  local t = key and C.TOGGLE_COL[key]
  if t then return t.col end
  local rgb = C.custom_rgb(key)
  return rgb and ((rgb << 8) | 0xff) or nil
end

-- ---------------------------------------------------------------------
-- the modulation mark
-- ---------------------------------------------------------------------
-- A parameter under REAPER's parameter modulation (LFO, audio control
-- signal, MIDI or parameter link) gets a mark: a dot in the middle of a
-- knob, a corner on a button, dropdown or fader. The accent says what it
-- means -- unless the accent would vanish on whatever is under it, where
-- it turns black or white instead. Colour aware, the way the knob inks
-- and button text are.
local function lum(col)
  return 0.299 * ((col >> 24) & 0xff) + 0.587 * ((col >> 16) & 0xff) + 0.114 * ((col >> 8) & 0xff)
end
function W.mod_col(surface)
  local a = C.COL.accent
  if surface and math.abs(lum(a) - lum(surface)) < 60 then
    return U.is_light(surface) and 0x1d1e20ff or 0xf3f3f1ff
  end
  return a
end

-- a dot, ringed in whichever of black or white stands off it best
function W.mod_dot(dl, cx, cy, r, surface)
  local col = W.mod_col(surface)
  local ring = U.is_light(col) and 0x000000b0 or 0xffffffb0
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, r + 1.2, ring, 12)
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, r, col, 12)
end

-- a corner, top right of the rectangle ending at (x2, y1)
-- The same corner in a modulator's own colour: a non-knob control driven
-- from the rack (a knob gets a ring instead).
function W.mod_corner_col(dl, x2, y1, s, col)
  local x, y = x2 - 2, y1 + 2
  ImGui.DrawList_AddTriangleFilled(dl, x - s, y, x, y, x, y + s, col)
end

function W.mod_corner(dl, x2, y1, s, surface)
  local col = W.mod_col(surface)
  local x, y = x2 - 2, y1 + 2
  ImGui.DrawList_AddTriangleFilled(dl, x - s, y, x, y, x, y + s, col)
end

-- What's in the middle of a knob of this style: the dot sits on it.
local function knob_centre_col(style, cap, look)
  if look then return KP.centre_col(look, cap) end
  style = C.KNOB_STYLE_ALIAS[style] or style
  if not style and not look and C.DEF.knob then style = C.DEF.knob end
  if not (style and C.KNOB_STYLE[style]) or style == "arc" then return C.COL.knob_body end
  if style == "minimal" then return C.COL.panel_bg end
  if style == "studio" then return U.lighten(C.COL.knob_body, 0.22) end
  if style == "led" then return 0x2c2f33ff end
  if style == "trim" then return 0xa1a6acff end
  if C.KNOB_STYLE[style].parts then
    return KP.centre_col(C.KNOB_STYLE[style].parts, cap or W.cap_col(C.KNOB_STYLE[style].cap))
  end
  local def = C.CAP[C.KNOB_STYLE[style].cap]
  return cap or (def and def.col) or C.COL.knob_fill
end
W.knob_centre_col = knob_centre_col

-- the round styles' bodies, for View > Lighting's wash (the pointer
-- and nose aren't discs)
local WASH_R = { skirted = 37, trim = 40, bar = BAR_R, fluted = FLUTE_R,
                 bezel = BEZEL_R, rbezel = BEZEL_R, hifi = HIFI_R, led = LED_KNOB }

function W.knob_face(dl, cx, cy, r, value, o)
  o = defaulted(o or {}, "knob")
  local v = math.max(0, math.min(1, value or 0))
  local style = C.KNOB_STYLE_ALIAS[o.style] or o.style
  -- a knob's own look (Look<n>) is drawn in place of its style
  local own = o.look
  if not own and (not (style and C.KNOB_STYLE[style]) or style == "arc") then
    -- (the arc is a printed scale, not a knob standing on the plate: no
    -- shadow under it)
    return face_arc(dl, cx, cy, r, v, o)
  end
  if not own and style == "minimal" then return face_minimal(dl, cx, cy, r, v, o) end
  if not own and style == "studio" then return face_studio(dl, cx, cy, r, v, o) end
  local def = own and { parts = own, cap = "black" } or C.KNOB_STYLE[style]
  if def.parts then
    -- built from parts (TS_CV_KnobParts), with the scale round it
    if o.arc then value_arc(dl, cx, cy, r, v, o.arc, o.dim, o.arc_col)
    elseif o.marks then mark_ticks(dl, cx, cy, r, o.marks, C.COL.knob_ring)
    elseif def.parts.scale == "dots" then
      -- a ring of printed dots, as on a console's EQ
      local rd = r + math.max(2.5, r * 0.20)
      for i = 0, 10 do
        local t = A_MIN + A_SPAN * i / 10
        ImGui.DrawList_AddCircleFilled(dl, cx + math.cos(t) * rd, cy + math.sin(t) * rd, math.max(1.0, r * 0.06), C.COL.knob_ring, 8)
      end
    else
      local r0, r1 = r + 1.5, r + math.max(2.5, r * 0.26)
      for i = 0, 10 do
        local t = A_MIN + A_SPAN * i / 10
        local c, s = math.cos(t), math.sin(t)
        ImGui.DrawList_AddLine(dl, cx + c * r0, cy + s * r0, cx + c * r1, cy + s * r1, C.COL.knob_ring, 1.0)
      end
    end
    return KP.draw(dl, cx, cy, r, v, def.parts, { cap = o.cap or (own and own.col) or W.cap_col(def.cap), hot = o.hot, dim = o.dim,
      hw = W.hw, shadow = W.hw_shadow_circle })
  end
  if W.hw > 0 then knob_shadow(dl, style, cx, cy, r / FACE_BODY[style], A_MIN + A_SPAN * v) end

  local k   = r / FACE_BODY[style]
  local a   = A_MIN + A_SPAN * v
  local ca, sa = math.cos(a), math.sin(a)
  local function at(rv) return cx + ca * rv * k, cy + sa * rv * k end
  local function fade(col) return o.dim and U.with_alpha(col, 0x70) or col end
  local base = o.cap or C.CAP[C.KNOB_STYLE[style].cap].col or C.COL.knob_fill
  local cap  = fade(base)
  local ink  = fade(cap_ink(base))
  local tick = C.COL.knob_ring

  local function scale()
    -- (a numbered scale has its own ticks; a value arc takes their place)
    if o.marks or o.arc then return end
    local r0, r1 = r + 1.5, r + math.max(2.5, r * 0.26)
    for i = 0, 10 do
      local t = A_MIN + A_SPAN * i / 10
      local c, s = math.cos(t), math.sin(t)
      ImGui.DrawList_AddLine(dl, cx + c * r0, cy + s * r0,
        cx + c * r1, cy + s * r1, tick, 1.0)
    end
  end

  if o.arc then value_arc(dl, cx, cy, r, v, o.arc, o.dim, o.arc_col)
  elseif o.marks then mark_ticks(dl, cx, cy, r, o.marks, tick) end

  if style == "led" then
    -- the lamps: dark where off, the colour with a soft glow where lit
    local col = o.cap or C.COL.knob_fill
    local off = lerp_col(col, 0x000000ff, 0.72)
    local dr  = math.max(1.2, LED_DOT * k)
    local function on_at(t)
      local e = 0.5 / (LED_N - 1)
      if o.bipolar then
        return t >= math.min(0.5, v) - e and t <= math.max(0.5, v) + e
      end
      return t <= v + e
    end
    for i = 0, LED_N - 1 do
      local t = i / (LED_N - 1)
      local ta = A_MIN + A_SPAN * t
      local lx, ly = cx + math.cos(ta) * LED_AT * k, cy + math.sin(ta) * LED_AT * k
      if on_at(t) then
        ImGui.DrawList_AddCircleFilled(dl, lx, ly, dr * 2.0, fade(U.with_alpha(col, 0x38)), 12)
        ImGui.DrawList_AddCircleFilled(dl, lx, ly, dr, fade(col), 12)
        ImGui.DrawList_AddCircleFilled(dl, lx - dr * 0.25, ly - dr * 0.3, dr * 0.45, fade(0xffffff70), 8)
      else
        ImGui.DrawList_AddCircleFilled(dl, lx, ly, dr, fade(U.with_alpha(off, 0xd0)), 12)
      end
    end
    -- the knob: small, dark, knurled, with a white line
    local R = LED_KNOB * k
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, R, fade(o.hot and 0x34363bff or 0x24262aff), 32)
    for i = 0, 17 do
      local t = a + i * TAU / 18
      local c, s = math.cos(t), math.sin(t)
      ImGui.DrawList_AddLine(dl, cx + c * (R - 3.5 * k), cy + s * (R - 3.5 * k),
        cx + c * (R - 0.5), cy + s * (R - 0.5), fade(0x0e0f10ff), 1.0)
    end
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, R * 0.8, fade(o.hot and 0x3c3f44ff or 0x2c2f33ff), 32)
    ImGui.DrawList_AddCircleFilled(dl, cx - 4 * k, cy - 5 * k, 9 * k, 0xffffff06, 16)
    ImGui.DrawList_AddCircle(dl, cx, cy, R, fade(0x000000a0), 32, math.max(1.0, 1.1 * k))
    local x1, y1 = at(6); local x2, y2 = at(LED_KNOB - 2.5)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, fade(0xf3f3f1ff), math.max(1.5, 3 * k))

  elseif style == "skirted" then
    scale()
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, 37 * k, o.hot and 0x2a2c30ff or 0x18191bff, 32)
    ImGui.DrawList_AddCircle(dl, cx, cy, 37 * k - 0.5, 0xffffff10, 32, 1.0)
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, 26 * k, cap, 32)
    -- matte, like its skirt: barely a lift toward the light
    ImGui.DrawList_AddCircleFilled(dl, cx - 6 * k, cy - 7 * k, 11 * k, o.hot and 0xffffff0b or 0xffffff06, 24)
    ImGui.DrawList_AddCircle(dl, cx, cy, 26 * k, 0x00000073, 32, 1.0)
    local x1, y1 = at(26); local x2, y2 = at(36)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, fade(0xf3f3f1ff), math.max(1.5, 4 * k))
    x1, y1 = at(8); x2, y2 = at(22)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, ink, math.max(1.5, 3.5 * k))

  elseif style == "pointer" then
    scale()
    -- a long pointer with a round cap over its middle, modelled
    -- (TS_CV_KnobParts.pointer_body): its shadow, sides, lit bevel and top
    KP.pointer_body(dl, cx, cy, a, { tail = 14 * k, rt = 16.5 * k, tip = 40 * k, rp = 3.5 * k, h = 4.5 * k,
      hub = 12 * k, l0 = 13 * k, l1 = 40 * k, ink = ink }, o.hot and U.lighten(cap, 0.07) or cap, "plastic",
      { hw = W.hw, fd = fade })

  elseif style == "nose" then
    -- A neutral grey body, nose and all, with the colour only in the round
    -- cap set into its centre.
    scale()
    local R = NOSE_R * k
    local tip_x, tip_y = at(NOSE_TIP)
    local fx, fy = -sa * NOSE_FLAT * k, ca * NOSE_FLAT * k     -- across the pointer
    local t1x, t1y = tip_x + fx, tip_y + fy
    local t2x, t2y = tip_x - fx, tip_y - fy
    local p1x, p1y = cx + math.cos(a + NOSE_HALF) * R, cy + math.sin(a + NOSE_HALF) * R
    local p2x, p2y = cx + math.cos(a - NOSE_HALF) * R, cy + math.sin(a - NOSE_HALF) * R
    local body = fade(o.hot and 0xadadadff or 0xa0a0a0ff)
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, R, body, 36)
    ImGui.DrawList_AddTriangleFilled(dl, p1x, p1y, t1x, t1y, t2x, t2y, body)
    ImGui.DrawList_AddTriangleFilled(dl, p1x, p1y, t2x, t2y, p2x, p2y, body)
    -- the body's edge: round the back, then out along the nose and back
    local edge = fade(0x00000059)
    local w = math.max(1.0, 1.2 * k)
    local n = 40
    local a0, a1 = a + NOSE_HALF, a + TAU - NOSE_HALF
    local px, py = p1x, p1y
    for i = 1, n do
      local t = a0 + (a1 - a0) * i / n
      local qx, qy = cx + math.cos(t) * R, cy + math.sin(t) * R
      ImGui.DrawList_AddLine(dl, px, py, qx, qy, edge, w)
      px, py = qx, qy
    end
    ImGui.DrawList_AddLine(dl, p2x, p2y, t2x, t2y, edge, w)
    ImGui.DrawList_AddLine(dl, t2x, t2y, t1x, t1y, edge, w)
    ImGui.DrawList_AddLine(dl, t1x, t1y, p1x, p1y, edge, w)
    -- the cap: the knob's colour, matte, with a dark seam round it
    local cr = R * NOSE_CAP
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, cr, cap, 32)
    ImGui.DrawList_AddCircleFilled(dl, cx - 5 * k, cy - 6 * k, 11 * k,
      o.hot and 0xffffff0b or 0xffffff06, 24)
    ImGui.DrawList_AddCircle(dl, cx, cy, cr, fade(0x000000a0), 32, math.max(1.0, 1.2 * k))

  elseif style == "bar" then
    scale()
    local R, h = BAR_R * k, BAR_HALF * k
    local base = o.cap or C.CAP[C.KNOB_STYLE[style].cap].col
    if o.hot then base = U.lighten(base, 0.1) end
    -- a soft shadow, then the dome: dark all over, with the body colour
    -- set up and to the left so a darker crescent is left bottom right
    ImGui.DrawList_AddCircleFilled(dl, cx + 0.8 * k, cy + 1.6 * k, R + 0.6 * k, fade(0x00000040), 36)
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, R, fade(0x000000ff), 36)
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, R, fade(U.with_alpha(base, 0xb0)), 36)
    ImGui.DrawList_AddCircleFilled(dl, cx - 0.8 * k, cy - 1.1 * k, R * 0.95, fade(base), 36)
    -- the bar: a flat top, and either side of it a slope running down to
    -- the dome -- in shadow on the side away from the light, catching it on
    -- the other, with a soft fall-off beyond the shadowed one. Each band
    -- ends where its own lines meet the dome's edge, so the ends follow
    -- the curve.
    local ux, uy, vx, vy = ca, sa, -sa, ca            -- along the bar, across it
    local function len(w) w = math.min(math.abs(w), R - 0.01); return math.sqrt(R * R - w * w) end
    local function band(w0, w1, col)                  -- between offsets w0 and w1 across
      local l0, l1 = len(w0), len(w1)
      ImGui.DrawList_AddQuadFilled(dl,
        cx + ux * l0 + vx * w0, cy + uy * l0 + vy * w0,
        cx + ux * l1 + vx * w1, cy + uy * l1 + vy * w1,
        cx - ux * l1 + vx * w1, cy - uy * l1 + vy * w1,
        cx - ux * l0 + vx * w0, cy - uy * l0 + vy * w0, col)
    end
    local lit = ((vx * -0.6 + vy * -0.8) > 0) and 1 or -1   -- +v or -v: the side facing the light
    local s1, s2 = BAR_SLOPE * k, BAR_FALL * k
    -- (gently: the bar is the knob's own colour, a shade up, not a sheen)
    band(-lit * (h + s1), -lit * (h + s1 + s2), fade(0x00000020))
    band(-lit * h, -lit * (h + s1), fade(0x00000048))
    band(lit * h, lit * (h + s1), fade(0xffffff1c))
    band(-h, h, fade(U.lighten(base, 0.12)))
    -- the crests, where the top turns down into the slopes
    local L, lw = len(h), math.max(1.0, 1.2 * k)
    local function crest(w, col)
      ImGui.DrawList_AddLine(dl, cx + ux * L + vx * w, cy + uy * L + vy * w,
        cx - ux * L + vx * w, cy - uy * L + vy * w, col, lw)
    end
    crest(lit * h, fade(0xffffff48))
    crest(-lit * h, fade(0x00000050))
    -- the pointer: a short dark line in the bar's far end
    local px1, py1 = at(BAR_R * 0.48); local px2, py2 = at(BAR_R - 3.5)
    ImGui.DrawList_AddLine(dl, px1, py1, px2, py2, fade(cap_ink(base)), math.max(1.5, 3 * k))
    -- the dome's highlight, over the bar too, and its rim
    ImGui.DrawList_AddCircleFilled(dl, cx - 9 * k, cy - 11 * k, 14 * k,
      o.hot and 0xffffff0b or 0xffffff06, 24)
    ImGui.DrawList_AddCircle(dl, cx, cy, R, fade(0x00000073), 36, math.max(1.0, 1.1 * k))

  elseif style == "fluted" then
    scale()
    local body = o.cap or C.CAP[C.KNOB_STYLE[style].cap].col
    if o.hot then body = U.lighten(body, 0.06) end
    local R = FLUTE_R * k
    ImGui.DrawList_AddCircleFilled(dl, cx + 0.8 * k, cy + 1.6 * k, R + 0.6 * k, fade(0x00000040), 36)
    -- the side, darker, showing as a crescent bottom right below the top
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, R, fade(lerp_col(body, 0x000000ff, 0.45)), 36)
    ImGui.DrawList_AddCircleFilled(dl, cx - 1.0 * k, cy - 1.4 * k, R * 0.95, fade(body), 36)
    -- the flutes: rounded slots running round the edge, set half a flute
    -- off the pointer so it runs between two
    local fcol = fade(lerp_col(body, 0x000000ff, 0.6))
    local h, w = FLUTE_LEN * k, FLUTE_W * k
    for i = 0, FLUTE_N - 1 do
      local t = a + (i + 0.5) * TAU / FLUTE_N
      local mx, my = cx + math.cos(t) * FLUTE_AT * k, cy + math.sin(t) * FLUTE_AT * k
      local tx, ty = -math.sin(t) * h, math.cos(t) * h
      ImGui.DrawList_AddLine(dl, mx - tx, my - ty, mx + tx, my + ty, fcol, w)
      ImGui.DrawList_AddCircleFilled(dl, mx - tx, my - ty, w * 0.5, fcol, 12)
      ImGui.DrawList_AddCircleFilled(dl, mx + tx, my + ty, w * 0.5, fcol, 12)
    end
    -- matte: barely a lift on the dome, top left
    ImGui.DrawList_AddCircleFilled(dl, cx - 6 * k, cy - 8 * k, 15 * k, o.hot and 0xffffff0b or 0xffffff06, 24)
    local x1, y1 = at(9); local x2, y2 = at(FLUTE_R - 2)
    -- white on a dark body, black on a light one
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, fade(U.is_light(body) and 0x1d1e20ff or 0xf3f3f1ff), math.max(1.5, 3.5 * k))
    ImGui.DrawList_AddCircle(dl, cx, cy, R, fade(0x00000073), 36, math.max(1.0, 1.1 * k))

  elseif style == "bezel" then
    scale()
    local R, ri = BEZEL_R * k, BEZEL_IN * k
    ImGui.DrawList_AddCircleFilled(dl, cx + 0.8 * k, cy + 1.6 * k, R + 0.6 * k, fade(0x00000040), 36)
    lit_ring(dl, cx, cy, R, ri, 0x4f5257ff, o.hot and 0xffffffff or 0xf2f3f5ff, 1.6, 0.45, fade)
    ImGui.DrawList_AddCircle(dl, cx, cy, R, fade(0x00000080), 36, math.max(1.0, 1.1 * k))
    -- the notch
    local x1, y1 = at(BEZEL_IN + 1.5); local x2, y2 = at(BEZEL_R - 1.5)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, fade(0x1a1b1dff), math.max(2.0, 3.5 * k))
    -- the centre: matte, with barely a lift toward the light
    local cap = o.cap or C.CAP[C.KNOB_STYLE[style].cap].col
    if o.hot then cap = U.lighten(cap, 0.08) end
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, ri, fade(cap), 32)
    ImGui.DrawList_AddCircleFilled(dl, cx - 3 * k, cy - 4 * k, ri * 0.8, 0xffffff06, 24)
    ImGui.DrawList_AddCircle(dl, cx, cy, ri, fade(0x000000b0), 32, math.max(1.0, 1.3 * k))

  elseif style == "rbezel" then
    scale()
    local R, ri = BEZEL_R * k, BEZEL_IN * k
    ImGui.DrawList_AddCircleFilled(dl, cx + 0.8 * k, cy + 1.6 * k, R + 0.6 * k, fade(0x00000040), 36)
    -- satin black: nearly black all round, a soft broad lift up top left
    lit_ring(dl, cx, cy, R, ri, 0x111214ff, o.hot and 0x3d4045ff or 0x2f3236ff, 1.3, 0.1, fade)
    ImGui.DrawList_AddCircle(dl, cx, cy, R, fade(0x00000099), 36, math.max(1.0, 1.1 * k))
    local x1, y1 = at(BEZEL_IN + 1.5); local x2, y2 = at(BEZEL_R - 2)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, fade(0xf3f3f1ff), math.max(1.5, 3.2 * k))
    -- the seam, then the turned-metal centre
    ImGui.DrawList_AddCircle(dl, cx, cy, ri + 0.8 * k, fade(0x000000c0), 32, math.max(1.0, 1.6 * k))
    metal_cap(dl, cx, cy, ri, o.cap or C.CAP[C.KNOB_STYLE[style].cap].col, k, o.hot, fade)

  elseif style == "hifi" then
    scale()
    local metal = o.cap or C.CAP[C.KNOB_STYLE[style].cap].col
    if o.hot then metal = U.lighten(metal, 0.08) end
    local R = HIFI_R * k
    local ri = R * HIFI_FACE
    ImGui.DrawList_AddCircleFilled(dl, cx + 0.8 * k, cy + 1.6 * k, R + 0.6 * k, fade(0x00000040), 36)
    lit_ring(dl, cx, cy, R, ri, lerp_col(metal, 0x000000ff, 0.55), lerp_col(metal, 0xffffffff, 0.3), 1.2, 0.3, fade)
    -- the spun face: wedges from the centre, bright along the light's
    -- axis and darker across it
    local dark, light = lerp_col(metal, 0x000000ff, 0.3), lerp_col(metal, 0xffffffff, 0.45)
    local n = BEZEL_SEG
    for i = 0, n - 1 do
      local t0, t1 = i * TAU / n, (i + 1) * TAU / n
      local tm = (t0 + t1) * 0.5
      local f = 0.5 + 0.4 * math.cos(2 * (tm - LIGHT_A)) + 0.1 * math.cos(tm - LIGHT_A)
      ImGui.DrawList_AddTriangleFilled(dl, cx, cy,
        cx + math.cos(t0) * ri, cy + math.sin(t0) * ri,
        cx + math.cos(t1 + 0.01) * ri, cy + math.sin(t1 + 0.01) * ri, fade(lerp_col(dark, light, f)))
    end
    ImGui.DrawList_AddCircle(dl, cx, cy, ri, fade(0x00000040), 36, 1.0)
    local x1, y1 = at(HIFI_R * 0.52); local x2, y2 = at(HIFI_R * HIFI_FACE - 2.5)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, fade(U.is_light(metal) and 0x26272aff or 0xf3f3f1ff), math.max(1.5, 3.2 * k))
    ImGui.DrawList_AddCircle(dl, cx, cy, R, fade(0x00000080), 36, math.max(1.0, 1.1 * k))

  else -- trim
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, 40 * k, 0x232528ff, 32)
    ImGui.DrawList_AddCircle(dl, cx, cy, 40 * k, 0x0e0f10ff, 32, 1.0)
    for i = 0, 23 do
      local t = a + i * TAU / 24
      local c, s = math.cos(t), math.sin(t)
      ImGui.DrawList_AddLine(dl, cx + c * 31 * k, cy + s * 31 * k,
        cx + c * 37 * k, cy + s * 37 * k, 0x7b8087ff, 1.0)
    end
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, 30 * k, fade(o.hot and 0xb3b8beff or 0xa1a6acff), 32)
    ImGui.DrawList_AddCircleFilled(dl, cx, cy - 7 * k, 21 * k, 0xffffff0a, 32)
    ImGui.DrawList_AddCircle(dl, cx, cy, 30 * k, 0x3c3f44ff, 32, 1.0)
    local x1, y1 = at(-24); local x2, y2 = at(12)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, 0x2b2d31ff, math.max(1.5, 5 * k))
    local dx, dy = at(21)
    ImGui.DrawList_AddCircleFilled(dl, dx, dy, math.max(1.8, 4.5 * k), cap, 12)
  end
  -- View > Lighting above 100%: the light washed over the whole body
  local wr = WASH_R[style]
  if wr and W.hw > 0 then KP.light_wash(dl, cx, cy, wr * k, fade) end
end

-- ---------------------------------------------------------------------
-- knob
-- ---------------------------------------------------------------------

-- id        : unique ImGui id string for this cell
-- label     : short name drawn above the knob
-- value     : 0..1
-- formatted : the plugin's own value string, drawn below
-- opts      : { bipolar, arc, tooltip, dim, step_norm, snaps, style, cap, size, scale }
--             style/cap: the face (see W.knob_face); nil is the theme's arc
--             size: "small" or "large" (C.SIZES), nil for the ordinary
--             cell. A small knob is a small dial alone, its name and
--             value in the tooltip; a large one is the same cell grown.
--             scale: a numbered scale round the dial, { marks = {0..1},
--             labels = {text}, ink = colour or nil } -- the dial shrinks
--             to make room for the numbers; a medium knob's value moves
--             to its tooltip. Small knobs have no room for one.
-- returns   : changed, value, act   (act = {right_click, double_click})
--
-- opts.step_norm -- one step in normalised units (see TS_CV_Panel.step_norm,
-- the same reading W.combo snaps to) -- turns this into a "stepped knob":
-- same dial, same drag and wheel gestures, but the value can only land on
-- the parameter's own discrete positions instead of moving continuously.
-- For a plugin with a handful of named choices (a slope, a mode) where a
-- full combo list feels heavier than the panel needs. Falsy/nil (the
-- default) is a plain continuous knob.
-- opts.snaps -- the plugin's own choices' places (0..1), when they're
-- known: the knob lands only on those, which matters when a plugin reports
-- a fine step but names only a few positions along it.
-- Ctrl+click (Cmd+click on a Mac) on a knob, fader, dual knob or XY pad
-- asks for a value to be typed (act.type_in) instead of starting a drag;
-- held, it moves nothing until it's let go.
local typing_press = {}
local function type_press(ctx, id, act, active)
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then
    local mods = ImGui.GetKeyMods(ctx)
    if (mods & ImGui.Mod_Ctrl) ~= 0 or (mods & ImGui.Mod_Super) ~= 0 then
      act.type_in, act.double_click = true, false
      typing_press[id] = true
    end
  end
  if not active then typing_press[id] = nil end
  return typing_press[id] == true
end
W.type_press = type_press

-- The box a value is typed into: a small popup by the control, opened
-- when `open_now` (a knob's or fader's act.type_in). Returns the text
-- typed when Enter is pressed; Escape or a click elsewhere drops it.
-- `now`: what it reads now, the box's hint.
local type_bufs = {}
function W.type_box(ctx, id, open_now, title, now)
  local pid = id .. "##typein"
  if open_now then
    ImGui.OpenPopup(ctx, pid)
    type_bufs[pid] = { buf = "", focus = true }
  end
  local out
  if ImGui.BeginPopup(ctx, pid) then
    local t = type_bufs[pid] or { buf = "" }
    type_bufs[pid] = t
    if title and title ~= "" then ImGui.TextDisabled(ctx, title) end
    if t.focus then ImGui.SetKeyboardFocusHere(ctx); t.focus = false end
    ImGui.SetNextItemWidth(ctx, 150)
    local _, v = ImGui.InputTextWithHint(ctx, "##tv", now or "", t.buf)
    t.buf = v
    local enter = ImGui.IsItemDeactivated(ctx) and (ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
      or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter))
    if enter then
      if U.trim(t.buf) ~= "" then out = t.buf end
      ImGui.CloseCurrentPopup(ctx)
    elseif ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then
      ImGui.CloseCurrentPopup(ctx)
    end
    ImGui.EndPopup(ctx)
  else
    type_bufs[pid] = nil
  end
  return out
end

-- A small lamp centred at x, y: lit in `col` with a soft glow, or dark
-- (col false).
function W.lamp(dl, x, y, col)
  if col then
    ImGui.DrawList_AddCircleFilled(dl, x, y, 5.5, U.with_alpha(col, 0x38), 16)
    ImGui.DrawList_AddCircleFilled(dl, x, y, 3.2, col, 12)
    ImGui.DrawList_AddCircleFilled(dl, x - 0.9, y - 0.9, 1.1, U.with_alpha(0xffffffff, 0x70), 8)
  else
    ImGui.DrawList_AddCircleFilled(dl, x, y, 3.2, U.darken(C.COL.knob_track, 0.35), 12)
    ImGui.DrawList_AddCircle(dl, x, y, 3.2, U.with_alpha(0x000000ff, 0x60), 12, 1.0)
  end
end

-- A small x in the top-right corner of a tile (a recipe, a picture) while
-- the tile is hovered, to take it away. Call just after the tile's own
-- item, at its top-left x, y and size. Returns `over` (the pointer on the
-- x: the tile's own click is to be ignored) and `clicked`.
function W.tile_x(ctx, dl, x, y, size)
  if not ImGui.IsItemHovered(ctx) then return false, false end
  local r = 6
  local cx, cy = x + size - r - 1, y + r + 1
  local mx, my = ImGui.GetMousePos(ctx)
  local over = (mx - cx) ^ 2 + (my - cy) ^ 2 <= (r + 1) ^ 2
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, r, over and 0xc0392bff or 0x000000b0, 12)
  local d = r * 0.45
  ImGui.DrawList_AddLine(dl, cx - d, cy - d, cx + d, cy + d, 0xffffffff, 1.5)
  ImGui.DrawList_AddLine(dl, cx - d, cy + d, cx + d, cy - d, 0xffffffff, 1.5)
  return over, over and ImGui.IsMouseReleased(ctx, ImGui.MouseButton_Left)
end

-- Dragging a tile (a recipe, a picture) onto another of its `group` to
-- move it there. Call just after the tile's own item, as its i-th. Returns
-- the place of the tile dropped on this one, or nil.
function W.tile_drag(ctx, group, i, name)
  local kind = "CVTILE_" .. group
  if ImGui.BeginDragDropSource(ctx, 0) then
    ImGui.SetDragDropPayload(ctx, kind, tostring(i))
    ImGui.Text(ctx, name or "")
    ImGui.EndDragDropSource(ctx)
  end
  local from
  if ImGui.BeginDragDropTarget(ctx) then
    local ok, payload = ImGui.AcceptDragDropPayload(ctx, kind)
    if ok then from = tonumber(payload) end
    ImGui.EndDragDropTarget(ctx)
  end
  return from
end

-- Renaming a tile on a right-click: call just after its item. `rename(new)`
-- gives true when it took; `extra(ctx)`, more for the popup under it. One
-- popup at a time, by its id.
local renaming = nil
function W.tile_rename(ctx, id, name, rename, extra)
  extra = extra or nil
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then
    renaming = { id = id, buf = name, rename = rename, extra = extra }
    ImGui.OpenPopup(ctx, "##tile_rename_" .. id)
  end
  if renaming and renaming.id == id and ImGui.BeginPopup(ctx, "##tile_rename_" .. id) then
    ImGui.SetNextItemWidth(ctx, 170)
    if ImGui.IsWindowAppearing(ctx) then ImGui.SetKeyboardFocusHere(ctx) end
    local ch, v = ImGui.InputText(ctx, "##tile_rename_buf", renaming.buf)
    if ch then renaming.buf = v end
    local enter = ImGui.IsItemDeactivated(ctx) and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, "Rename##tile_rename_go") or enter then
      if renaming.rename(renaming.buf) then ImGui.CloseCurrentPopup(ctx) end
    end
    if renaming.extra then renaming.extra(ctx) end
    ImGui.EndPopup(ctx)
  end
end

-- A heading that folds what's under it away (a long list in a menu: the
-- styles, your recipes, your pictures): true while it's open. Each is
-- remembered by `key`, open to start. `flags`: the Selectable's (a menu's
-- stay-open flag).
W.folds = {}
function W.fold_head(ctx, key, label, flags)
  local v = W.folds[key]
  if v == nil then
    v = reaper.GetExtState("TS_ChannelView", "fold_" .. key) ~= "0"
    W.folds[key] = v
  end
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, C.COL.header_dim)
  if ImGui.Selectable(ctx, (v and "\u{25BE}  " or "\u{25B8}  ") .. label .. "##fold_" .. key, false, flags or 0) then
    v = not v
    W.folds[key] = v
    reaper.SetExtState("TS_ChannelView", "fold_" .. key, v and "1" or "0", true)
  end
  ImGui.PopStyleColor(ctx)
  return v
end

-- A knob's or a button's own picture (opts.img, Pro; TS_CV_Finish loads
-- it): the image, its width and height, or nil.
function W.picture(ctx, im, file)
  if not im then return nil end
  if W._fn == nil then W._fn = ED.module("TS_CV_Finish") or false end
  if not W._fn then return nil end
  -- (a file of its own, a button's On, is one picture)
  local own = file and file ~= im.file
  return W._fn.picture(ctx, file or im.file, own and 1 or im.frames, im.dir)
end
-- Frame k (from 0) of a strip of im.frames, down or across, fitted into
-- x1..x2, y1..y2 and centred, its shape kept.
function W.draw_frame(dl, img, iw, ih, im, k, x1, y1, x2, y2, tint)
  local n = math.max(1, im.frames or 1)
  local fw, fh = iw, ih
  local u0, v0, u1, v1 = 0, 0, 1, 1
  local a, b = k / n, (k + 1) / n
  if type(img) == "table" then
    -- a long strip in pieces (TS_CV_Finish.picture): the piece it's in
    local t = img.tiles[k // img.fpt + 1]
    if not t then return end
    a = (math.floor(k * img.fl + 0.5) - t.off) / t.len
    b = (math.floor((k + 1) * img.fl + 0.5) - t.off) / t.len
    img = t.img
  end
  if im.dir == "across" then fw = iw / n; u0, u1 = a, b
  else fh = ih / n; v0, v1 = a, b end
  local s = math.min((x2 - x1) / math.max(1, fw), (y2 - y1) / math.max(1, fh))
  local w, h = fw * s * 0.5, fh * s * 0.5
  local cx, cy = (x1 + x2) * 0.5, (y1 + y2) * 0.5
  ImGui.DrawList_AddImage(dl, img, cx - w, cy - h, cx + w, cy + h, u0, v0, u1, v1, tint or 0xffffffff)
end
-- A picture's shadow (im.shadow "normal" or "tall"), cast by its own
-- shape, so a clear margin round it casts nothing: draw(dx, dy, grow,
-- tint) draws it moved and grown, tinted black. `h`: its half-size.
function W.picture_shadow(im, h, draw)
  local lift = (im.shadow == "tall" and 1.7) or (im.shadow == "normal" and 1) or nil
  if not lift or W.hw <= 0 or not LT.drop then return end
  local layers, ca = LT.drop(h, W.hw, lift)
  for _, l in ipairs(layers) do draw(l[1], l[2], l[3], l[4]) end
  if ca > 0 and LT.UX then draw(-LT.UX * 0.5, -LT.UY * 0.5, 0.4, ca) end
end

-- A knob drawn as its picture, the dial's size (Smaller, Fits, Larger): a
-- filmstrip's frame for the value, or one picture turned with it (upright
-- at the middle of its travel). False when the picture can't be had.
function W.picture_knob(ctx, dl, cx, cy, r, v, im, dim)
  local img, iw, ih = W.picture(ctx, im)
  if not img or not iw or iw <= 0 or ih <= 0 then return false end
  if im.kind == "turn" and type(img) == "table" then return false end
  local S = r * (1 + 0.18 * (im.size or 0))
  local tint = dim and 0xffffff80 or 0xffffffff
  if im.kind == "turn" then
    local a = (v - 0.5) * A_SPAN
    local s = math.min(2 * S / iw, 2 * S / ih)
    local hw, hh = iw * s * 0.5, ih * s * 0.5
    local ca, sa = math.cos(a), math.sin(a)
    local function p(dx, dy) return cx + dx * ca - dy * sa, cy + dx * sa + dy * ca end
    local function quad(dx, dy, g, col)
      local f = (S + g) / S
      local function q(px, py) return cx + (px - cx) * f + dx, cy + (py - cy) * f + dy end
      local a1, b1 = q(p(-hw, -hh))
      local a2, b2 = q(p(hw, -hh))
      local a3, b3 = q(p(hw, hh))
      local a4, b4 = q(p(-hw, hh))
      ImGui.DrawList_AddImageQuad(dl, img, a1, b1, a2, b2, a3, b3, a4, b4, 0, 0, 1, 0, 1, 1, 0, 1, col)
    end
    W.picture_shadow(im, S, quad)
    quad(0, 0, 0, tint)
  else
    local n = math.max(1, im.frames or 1)
    local k = math.floor(math.max(0, math.min(1, v)) * (n - 1) + 0.5)
    if im.hi then k = n - 1 - k end
    W.picture_shadow(im, S, function(dx, dy, g, col)
      W.draw_frame(dl, img, iw, ih, im, k, cx - S + dx - g, cy - S + dy - g, cx + S + dx + g, cy + S + dy + g, col)
    end)
    W.draw_frame(dl, img, iw, ih, im, k, cx - S, cy - S, cx + S, cy + S, tint)
  end
  return true
end

-- A value as it's drawn inside a knob: its number without its units (a
-- kilo kept as k, a side as L or R), anything else as it reads.
local UNIT_WORDS = { dB = true, Hz = true, kHz = true, ms = true, s = true, ["%"] = true }
function W.unitless(s)
  s = U.trim(s or "")
  local num, rest = s:match("^([%+%-]?%d[%d%.,]*)%s*(.*)$")
  if not num then num, rest = s:match("^([%+%-]?%.%d+)%s*(.*)$") end
  if not num then
    local word, unit = s:match("^(.-)%s+(%S+)$")
    if word and UNIT_WORDS[unit] then return word end
    return s
  end
  if rest == "" then return num end
  if rest:match("^[LRC]$") or rest == "x" then return num .. rest end
  if rest:match("^k%a") or rest:match("^k%s*$") or rest:match("^k%s+Hz$") then return num .. "k" end
  if rest:match("^[%a%%\194\176\194\181/]+$") then return num end
  return s
end

-- A number too long for a dial's middle, written shorter: ten thousand and
-- up in kilos, else with fewer decimals, the first way that fits. One that
-- can't be shortened stays as it is.
function W.shorter_value(text, fits)
  local num, tail = text:match("^([%+%-]?%d+%.?%d*)(k?)$")
  if not num or fits(text) then return text end
  local n = tonumber(num)
  if tail == "" and math.abs(n) >= 10000 then n, tail = n / 1000, "k" end
  local best = text
  for d = 2, 0, -1 do
    local s = ("%." .. d .. "f"):format(n)
    if num:sub(1, 1) == "+" and s:sub(1, 1) ~= "+" then s = "+" .. s end
    if d > 0 and tail == "k" then s = s:gsub("%.?0+$", "") end
    if #s + #tail < #best then
      best = s .. tail
      if fits(best) then break end
    end
  end
  return best
end

-- The value in a knob's middle, cut to the dial's width, its ink by the
-- dial's colour (`back`; none for a picture, which gets white on a shadow).
-- `wide`: how many radii it may take across (1.7); `pic`: it's on a picture.
-- Returns how tall it was.
function W.inner_value(ctx, dl, cx, cy, r, text, back, dim, wide, pic)
  text = W.unitless(text)
  if text == "" then return 0 end
  W.push_small(ctx)
  local _, th = ImGui.CalcTextSize(ctx, "0")
  -- (a picture has its own ring to stay inside; on a dial drawn here only
  -- what would be cut is shortened)
  local room = r * (pic and math.min(wide or 1.7, 1.32) or wide or 1.7)
  text = W.shorter_value(text, function(s) return ImGui.CalcTextSize(ctx, s) <= room end)
  local ink, shadow = 0xf2f3f5ff, 0x000000c0
  if back and U.is_light(back) then ink, shadow = 0x16181bff, 0xffffff50 end
  if dim then ink, shadow = U.with_alpha(ink, 0x80), U.with_alpha(shadow, 0x40) end
  local y = math.floor(cy - th * 0.5 + 0.5)
  centred_text(ctx, dl, cx + 1, y + 1, text, shadow, r * (wide or 1.7))
  centred_text(ctx, dl, cx, y, text, ink, r * (wide or 1.7))
  W.pop_small(ctx)
  return th
end

function W.knob(ctx, id, label, value, formatted, opts)
  opts = plain(opts or {})
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local sz = C.SIZES[opts.size or "medium"] or C.SIZES.medium
  local small = opts.size == "small"
  local cw = math.tointeger(C.CELL_W * sz.w / 2) or C.CELL_W * sz.w / 2
  local ch = math.tointeger(C.CELL_H * sz.h / 2) or C.CELL_H * sz.h / 2
  -- a small one's own height, before any frame it's given
  local small_h = ch
  -- its frame, when the panel gives it one (opts.h): what it shows is
  -- placed in it (opts.place)
  if opts.h then ch = opts.h end
  local r = sz.d * 0.5

  W.allow_overlap(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, cw, ch,
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local active  = ImGui.IsItemActive(ctx)

  local act = {
    right_click  = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right),
    double_click = hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
  }

  local st = (opts.step_norm and opts.step_norm > 0) and opts.step_norm or nil
  local snaps = (opts.snaps and #opts.snaps > 1) and opts.snaps or nil
  local stepped = st or snaps
  local typing = type_press(ctx, id, act, active)

  local changed = false
  -- The cell accepts right-clicks so it can raise its context menu, which
  -- also makes IsItemActive true during a right-drag. Only a LEFT drag may
  -- move the value.
  if active and not typing and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    local nv = W.drag_from(ctx, id, value)
    -- The drag's own running position (W.drag_from), snapped to the
    -- nearest position before it's compared against the current value --
    -- so it only reports "changed" once the drag has crossed into the next
    -- position, the way a hardware detented knob feels.
    if nv and stepped then nv = snap_to(nv, st, snaps) end
    if nv and nv ~= value then value, changed = nv, true end
    ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeNS)
  else
    W.drag_done(id)
  end
  if not (active and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left)) and hovered then
    local wheel = W.control_wheel(ctx)
    if wheel ~= 0 then
      if stepped then
        -- One position per notch, from the nearest position so repeated
        -- notches can't drift off it.
        value = snap_bump(value, st, snaps, wheel > 0 and 1 or -1)
      else
        local mods = ImGui.GetKeyMods(ctx)
        local step = C.WHEEL_STEP
        if (mods & ImGui.Mod_Shift) ~= 0 then step = step * C.FINE_MULT end
        value = math.max(0, math.min(1, value + wheel * step))
      end
      changed = true
      W.take_wheel()
    end
  end

  -- geometry: in a frame (opts.h), the name, the dial under it and the
  -- value (or the end numbers) under that, at fixed gaps, at the frame's
  -- top, centre or bottom (opts.place). Without one, or in one too short
  -- for them, the dial centred in the room between the name and the
  -- value line, or in the whole cell when it's small and has neither.
  local label_h = W.LABEL_H
  local cx = x + cw * 0.5
  local cy
  local sc = (not small) and opts.scale and opts.scale.marks and #opts.scale.marks > 0
             and not (opts.img and not opts.img.nums)
             and opts.scale or nil
  local large = opts.size == "large" or opts.size == "xl"
  local vin = opts.vin and not small
  -- (opts.blank: Numbers round the dial > Nothing, no value line either)
  local show_value = C.SHOW_VALUES and not small and (large or not sc) and not vin and not opts.blank
  -- a small one in a frame tall enough shows its name, in small type
  local small_named = small and opts.h ~= nil and (label or "") ~= "" and label_h > 0
                      and ch >= small_h + label_h + 2
  local gy, gb = y, y + ch    -- where what it shows starts and ends
  local fitted, fit_cy, fit_bot, sth = false, nil, nil, nil
  if opts.h and (not small or small_named) then
    W.push_small(ctx)
    sth = select(2, ImGui.CalcTextSize(ctx, "0"))
    W.pop_small(ctx)
    local nb = small_named and (sth + 2) or (label_h + ((label_h > 0) and C.LABEL_GAP or 0))
    local g
    fit_cy = nb + r
    if sc then
      local r1 = W.mark_reach(r)
      -- (an extra large one keeps room for the numbers over its dial)
      if opts.size == "xl" then fit_cy = math.max(fit_cy, label_h - 1 + r1 + 1 + sth) end
      fit_bot = fit_cy + r1 * 0.7072 + 1 + sth
      g = fit_bot + (show_value and 13 or 0)
    else
      g = fit_cy + r + ((show_value and 14) or (small_named and 1) or 0)
    end
    if g <= ch + 2 then
      fitted = true
      local spare = math.max(0, ch - g)
      local place = opts.place
      gy = y + ((place == "bottom") and spare or (place == "centre") and math.floor(spare * 0.5) or 0)
      gb = gy + math.min(g, ch)
    end
  end
  if fitted then
    cy = gy + fit_cy
  elseif small then
    -- no name (in the tooltip, with the value): the middle of its place
    small_named = false
    cy = y + ch * 0.5
  else
    local room = ch - label_h - C.LABEL_GAP - (show_value and 14 or 0)
    cy = y + label_h + C.LABEL_GAP + room * 0.5
  end
  -- With numbers round it the dial keeps its size: it sits as low as lets
  -- the end numbers, under their ticks, clear the foot (or the value
  -- line), and any number that then won't fit in the cell -- into the
  -- name above, past the sides -- is left out, its tick staying.
  local dial_r = r
  local num_top, num_bot, num_th
  if sc and fitted then
    num_top, num_th, num_bot = gy + label_h - 1, sth, gy + fit_bot
  elseif sc then
    W.push_small(ctx)
    local _, th = ImGui.CalcTextSize(ctx, "0")
    W.pop_small(ctx)
    num_top, num_th = y + label_h - 1, th
    num_bot = y + ch - (show_value and 13 or 0)
    local r1 = W.mark_reach(r)
    cy = num_bot - (r1 * 0.7072 + 1 + th)
    cy = math.max(cy, y + label_h + C.LABEL_GAP + r)
  end
  -- What stands out past the dial (a value arc, a scale's ticks) is kept
  -- clear of the name: the dial moves down into the room under it, and is
  -- drawn a little smaller only where there's none. (An Arc, Minimal or
  -- Studio face is all inside its dial.)
  if not small then
    local fo = defaulted(opts, "knob")
    local st = C.KNOB_STYLE_ALIAS[fo.style] or fo.style or "arc"
    local outside = fo.look ~= nil or (C.KNOB_STYLE[st] ~= nil and st ~= "arc" and st ~= "minimal" and st ~= "studio")
    -- a picture: only its value arc, if it has one (its own, or the knob's)
    if opts.img then outside = opts.img.arc == true or opts.arc ~= nil end
    if outside then
      -- (under the name as its font draws it, which can be taller; none
      -- when it has no name over it)
      local name_h = 0
      if label_h > 0 then name_h = select(2, ImGui.CalcTextSize(ctx, "Ag")) or 0 end
      local clear = gy + math.max(label_h, name_h) + ((label_h > 0) and 3 or 1)
      local function reach() return W.mark_reach(dial_r) + (fo.arc and 1.5 or 0.5) end
      local min_r = r * 0.8
      for _ = 1, 24 do
        if sc then
          cy = math.max(num_bot - (W.mark_reach(dial_r) * 0.7072 + 1 + num_th), gy + label_h + C.LABEL_GAP + dial_r)
        else
          local lim = gb - dial_r - (show_value and 12 or 1)
          cy = math.max(cy, math.min(clear + reach(), lim))
        end
        if cy - reach() >= clear - 0.01 or dial_r <= min_r then break end
        dial_r = dial_r - 0.5
      end
    end
  end

  -- a lamp before the name (opts.lamp: its colour, or false for dark)
  local lw = (opts.lamp ~= nil) and 9 or 0
  local lth, ltw
  if small_named then
    W.push_small(ctx)
    lth, ltw = centred_text(ctx, dl, cx + lw * 0.5, gy, label or "", C.COL.label, cw - 2 - lw, true)
    W.pop_small(ctx)
  elseif small then
    -- (no name: the lamp at the dial's top left)
    if lw > 0 then W.lamp(dl, cx - r - 2, cy - r + 2, opts.lamp) end
    lw = 0
  else
    lth, ltw = centred_text(ctx, dl, cx + lw * 0.5, gy, label or "", C.COL.label, cw - 2 - lw, true)
  end
  if lw > 0 then
    W.lamp(dl, cx + lw * 0.5 - (ltw or 0) * 0.5 - 5, gy + (lth or 13) * 0.5 + (small and -1 or 0), opts.lamp)
  end

  local pic = opts.img and W.picture_knob(ctx, dl, cx, cy, dial_r, value, opts.img, opts.dim)
  if pic then
    if opts.img.arc or opts.arc then
      value_arc(dl, cx, cy, dial_r, value, opts.arc or (opts.bipolar and "mid" or "pos"), opts.dim, opts.arc_col)
    end
  else
    W.knob_face(dl, cx, cy, dial_r, value, {
      style = opts.style, cap = opts.cap, bipolar = opts.bipolar, arc = opts.arc, arc_col = opts.arc_col, ctx = ctx, look = opts.look,
      dim = opts.dim, hot = hovered or active, marks = sc and sc.marks, short = vin })
  end
  local vth = vin and W.inner_value(ctx, dl, cx, cy, dial_r, formatted,
    (not pic) and knob_centre_col(opts.style, opts.cap, opts.look) or (opts.img and opts.img.dark and 0xffffffff) or nil, opts.dim, nil, pic) or 0
  if opts.mod then
    -- (under the value, when it's inside)
    local dr = math.max(2.0, dial_r * 0.14)
    local dy = (vth > 0) and math.min(vth * 0.5 + dr + 1, dial_r * 0.6) or 0
    W.mod_dot(dl, cx, cy + dy, (vth > 0) and math.min(dr, 2.5) or dr, knob_centre_col(opts.style, opts.cap, opts.look))
  end
  if opts.ring and not (pic and not opts.img.ring) then W.mod_ring(dl, cx, cy, dial_r, opts.ring) end
  -- where the dial is, for whoever draws to it (the rack's hover lines)
  W.last_knob = { cx = cx, cy = cy, r = dial_r }

  -- the numbers, each just clear of its tick, however wide it is
  if sc then
    W.push_small(ctx)
    local reach = W.mark_reach(dial_r) + 1.0
    local col = sc.ink or C.COL.value
    if opts.dim then col = U.with_alpha(col, 0x70) end
    for i, m in ipairs(sc.marks) do
      local t = sc.labels and sc.labels[i]
      if t and t ~= "" then
        local tw, th = ImGui.CalcTextSize(ctx, t)
        local ta = A_MIN + A_SPAN * m
        local c, s = math.cos(ta), math.sin(ta)
        local tx, ty
        if s > 0.6 then
          -- the ends, low down either side: under their ticks, the way
          -- they're printed on hardware, which keeps them inside the cell
          local r1 = W.mark_reach(dial_r)
          tx, ty = cx + c * r1 - tw * 0.5, cy + s * r1 + 1
        else
          local d = reach + math.abs(c) * tw * 0.5 + math.abs(s) * th * 0.5
          tx, ty = cx + c * d - tw * 0.5, cy + s * d - th * 0.5
        end
        -- one too wide for the cell is left out (its tick stays), rather
        -- than run into the next knob's numbers
        if tx >= x - 1 and tx + tw <= x + cw + 1
           and ty >= num_top and ty + th <= num_bot + 1 then
          ImGui.DrawList_AddText(dl, math.floor(tx + 0.5), math.floor(ty + 0.5), col, t)
        end
      end
    end
    W.pop_small(ctx)
  end

  -- the value in small type, just under the dial, so it sits inside the
  -- cell (and inside any background drawn round it) rather than hanging
  -- off its bottom edge (a large knob with numbers keeps it at the foot)
  if show_value then
    W.push_small(ctx)
    local vy = sc and (gb - 13) or (cy + dial_r + 1)
    centred_text(ctx, dl, cx, vy, formatted or "", C.COL.value, cw - 2)
    W.pop_small(ctx)
  end

  local tip = opts.tooltip
  if small or (sc and not show_value) or opts.blank then
    tip = ((label and label ~= "") and (label .. ": ") or "") .. (formatted or "")
  end
  W.tip(ctx, id, tip, hovered, active)

  return changed, value, act, pressed
end


-- ---------------------------------------------------------------------
-- concentric knob
-- ---------------------------------------------------------------------
-- Two parameters on one knob, as on hardware with a stacked pot: a dark,
-- knurled outer ring with a white pointer turns the first, a smaller
-- matte knob in the cap colour set in its middle turns the second. Its own
-- look (the knob styles don't nest); the cap colour is the inner knob's.
-- Drawn in a design space where the ring's edge is 40 units.
local DUAL_RING, DUAL_IN = 40, 22.5      -- the ring's radius, the inner knob's

local IN_FRAC = DUAL_IN / DUAL_RING        -- the inner knob against the outer's body
-- a matched pair of pictures (the inner's Matched to the outer): both drawn
-- the outer's size, the inner knob taking about this much of it -- where a
-- grab turns the inner
local PAIR_IN = 0.75
local DUAL_INNER = "softtouch"             -- the inner knob on a recipe pair, until one is chosen

-- Its style: nil the default (the dark ring, lit), "arc" the flat one, or
-- a parts recipe for the outer knob (Style<n>) with Inner<n> the inner's;
-- either can be your own look instead (Look<n> / Look2<n>). Flat whenever
-- the 3D effect is off.
function W.dual_flat(o) return W.hw <= 0 or (o ~= nil and o.style == "arc") end

-- The outer and inner looks of a recipe pair, and the recipes they come
-- from (for their colours); nil for the default and the arc.
function W.dual_looks(o)
  if not o or o.style == "arc" then return nil end
  local odef = o.style and C.KNOB_STYLE[C.KNOB_STYLE_ALIAS[o.style] or o.style]
  local outer = o.look or (odef and odef.parts)
  if not outer then return nil end
  local idef = (not o.look2) and (C.KNOB_STYLE[o.style2 or DUAL_INNER] or C.KNOB_STYLE[DUAL_INNER]) or nil
  if idef and not idef.parts then idef = C.KNOB_STYLE[DUAL_INNER] end
  local inner = o.look2 or idef.parts
  return outer, inner, (not o.look) and odef or nil, idef
end

-- the inner knob's radius on a knob of radius r: where a grab turns it
function W.dual_inner_r(r, o)
  if o and o.img2 and o.img2.pair then return PAIR_IN * r end
  if o and o.img then return IN_FRAC * r end
  if W.dual_flat(o) then return (r - 4) * 0.62 end
  local outer = W.dual_looks(o)
  if outer then return IN_FRAC * r / KP.reach(outer) end
  return IN_FRAC * r
end

-- The flat one, as the Arc knob: the outer value's arc round the outside,
-- a flat knob inside it with the inner value's arc (in the cap colour) and
-- two pointers, the long one the outer's, reaching out to its arc.
local function dual_arc(dl, cx, cy, r, v1, v2, o)
  local function fade(col) return o.dim and U.with_alpha(col, 0x66) or col end
  local a1 = A_MIN + A_SPAN * math.max(0, math.min(1, v1 or 0))
  local a2 = A_MIN + A_SPAN * math.max(0, math.min(1, v2 or 0))
  local rk = r - 4
  -- (o.bip1, o.bip2: that one's arc from the middle, as a pan's)
  local mid = A_MIN + A_SPAN * 0.5
  local s1, s2 = o.bip1 and mid or A_MIN, o.bip2 and mid or A_MIN
  arc(dl, cx, cy, r - 1.5, A_MIN, A_MAX, C.COL.knob_track, 3.0)
  arc(dl, cx, cy, r - 1.5, math.min(s1, a1), math.max(s1, a1), fade(C.COL.knob_fill), 3.0)
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, rk, o.hot and C.COL.knob_body_hi or C.COL.knob_body, 32)
  local ri = rk - 3
  arc(dl, cx, cy, ri, A_MIN, A_MAX, C.COL.knob_track, 2.5)
  arc(dl, cx, cy, ri, math.min(s2, a2), math.max(s2, a2), fade(o.cap or C.COL.knob_fill_bi), 2.5)
  local c1, s1, c2, s2 = math.cos(a1), math.sin(a1), math.cos(a2), math.sin(a2)
  ImGui.DrawList_AddLine(dl, cx + c1 * (rk - 1), cy + s1 * (rk - 1), cx + c1 * (r + 1), cy + s1 * (r + 1),
    fade(C.COL.knob_pointer), 2.0)
  ImGui.DrawList_AddLine(dl, cx + c2 * (rk * 0.2), cy + s2 * (rk * 0.2), cx + c2 * (ri - 3), cy + s2 * (ri - 3),
    fade(C.COL.knob_pointer), 2.0)
  ImGui.DrawList_AddCircle(dl, cx, cy, rk, C.COL.knob_ring, 32, 1.0)
  if o.mod2 then W.mod_dot(dl, cx, cy, math.max(2.0, rk * 0.16), C.COL.knob_body) end
  if o.mod1 then
    local t = A_MIN + A_SPAN * 0.5 + math.pi
    W.mod_dot(dl, cx + math.cos(t) * (r - 1.5), cy + math.sin(t) * (r - 1.5), 2.2, C.COL.knob_body)
  end
  return (rk) * 0.62
end

-- A recipe pair: the outer knob drawn as any parts knob, its pointer only
-- across the ring that shows; the inner one on it, a little over half its
-- body, casting its shadow on it. No skirt, washer or nut on the inner.
local function dual_recipe(dl, cx, cy, r, v1, v2, o, outer, inner, odef, idef)
  local po = KP.copy(outer)
  local R = r / KP.reach(po)
  local Rt = R * (po.top_r or 1)
  local ri = IN_FRAC * R
  po.p0 = math.max(po.p0 or 0.30, ri / Rt + 0.10)
  KP.draw(dl, cx, cy, r, v1, po, { cap = odef and W.cap_col(odef.cap) or nil, hot = o.hot == "outer", dim = o.dim,
    hw = W.hw, shadow = W.hw_shadow_circle })
  local pi = KP.copy(inner)
  pi.skirt, pi.washer, pi.nut, pi.sr, pi.sgrip = nil, nil, nil, nil, nil
  if pi.ptr == "skirtline" then pi.ptr = nil end
  local icap = o.cap or (idef and W.cap_col(idef.cap)) or nil
  if not o.no_inner then
    KP.draw(dl, cx, cy, ri * KP.reach(pi), v2, pi, { cap = icap, hot = o.hot == "inner", dim = o.dim,
      hw = W.hw, shadow = W.hw_shadow_circle })
  end
  if o.mod2 then W.mod_dot(dl, cx, cy, math.max(2.0, ri * 0.22), KP.centre_col(pi, icap)) end
  if o.mod1 then
    local t = A_MIN + A_SPAN * 0.5 + math.pi
    local rm = (ri + R) * 0.5
    W.mod_dot(dl, cx + math.cos(t) * rm, cy + math.sin(t) * rm, math.max(1.8, R * 0.065), 0x1b1c1fff)
  end
  return ri
end

-- `o`: cap (the inner's colour), dim, hot ("outer" / "inner" / nil), mod1,
-- mod2, style, style2, look, look2, ctx; img, img2 (the outer's and the
-- inner's own pictures, TS_CV_Mappings img_of).
local dual_drawn
function W.dual_face(dl, cx, cy, r, v1, v2, o)
  o = o or {}
  local ctx = o.ctx
  if not (ctx and (o.img or o.img2)) then return dual_drawn(dl, cx, cy, r, v1, v2, o) end
  local ri
  -- the outer: its picture, or as it's drawn with the inner left off
  local pic = o.img and W.picture_knob(ctx, dl, cx, cy, r, v1 or 0, o.img, o.dim)
  if pic then
    ri = (o.img2 and o.img2.pair) and PAIR_IN * r or IN_FRAC * r
    if not o.img2 then
      -- the inner as it's drawn on a recipe pair
      local _, inner, _, idef = W.dual_looks({ style = o.style ~= "arc" and o.style or DUAL_INNER, look = o.look,
        style2 = o.style2, look2 = o.look2 })
      inner = inner or C.KNOB_STYLE[DUAL_INNER].parts
      local pi = KP.copy(inner)
      pi.skirt, pi.washer, pi.nut, pi.sr, pi.sgrip = nil, nil, nil, nil, nil
      if pi.ptr == "skirtline" then pi.ptr = nil end
      local icap = o.cap or (idef and W.cap_col(idef.cap)) or nil
      KP.draw(dl, cx, cy, ri * KP.reach(pi), v2, pi, { cap = icap, hot = o.hot == "inner", dim = o.dim,
        hw = W.hw, shadow = W.hw_shadow_circle })
    end
  else
    local p = {}
    for kk, vv in pairs(o) do p[kk] = vv end
    p.no_inner = o.img2 ~= nil and not W.dual_flat(o)
    ri = dual_drawn(dl, cx, cy, r, v1, v2, p)
  end
  -- (a matched pair's inner is drawn the outer's size: the knob is in its
  -- middle, a clear ring round it)
  if o.img2 then W.picture_knob(ctx, dl, cx, cy, o.img2.pair and r or ri, v2 or 0, o.img2, o.dim) end
  if pic and o.mod1 then
    local t = A_MIN + A_SPAN * 0.5 + math.pi
    local rm = (ri + r) * 0.5
    W.mod_dot(dl, cx + math.cos(t) * rm, cy + math.sin(t) * rm, math.max(1.8, r * 0.065), 0x1b1c1fff)
  end
  if (pic or o.img2) and o.mod2 then W.mod_dot(dl, cx, cy, math.max(2.0, ri * 0.22), 0x1b1c1fff) end
  return ri
end
dual_drawn = function(dl, cx, cy, r, v1, v2, o)
  if W.dual_flat(o) then return dual_arc(dl, cx, cy, r, v1, v2, o) end
  local k = r / DUAL_RING
  local function fade(col) return o.dim and U.with_alpha(col, 0x70) or col end
  local a1 = A_MIN + A_SPAN * math.max(0, math.min(1, v1 or 0))
  local a2 = A_MIN + A_SPAN * math.max(0, math.min(1, v2 or 0))
  local function at(a, rv) return cx + math.cos(a) * rv * k, cy + math.sin(a) * rv * k end
  -- the scale, for the ring
  local tick = C.COL.knob_ring
  local r0, r1 = r + 1.5, r + math.max(2.5, r * 0.26)
  for i = 0, 10 do
    local t = A_MIN + A_SPAN * i / 10
    local c, sn = math.cos(t), math.sin(t)
    ImGui.DrawList_AddLine(dl, cx + c * r0, cy + sn * r0, cx + c * r1, cy + sn * r1, tick, 1.0)
  end
  local outer, inner, odef, idef = W.dual_looks(o)
  if outer then return dual_recipe(dl, cx, cy, r, v1, v2, o, outer, inner, odef, idef) end
  -- lit like the parts knobs (TS_CV_KnobParts): its shadows, the ring's
  -- knurled edge catching the light on the top left, its flat top, then the
  -- inner knob standing proud of it, casting its own shadow on the ring
  W.hw_shadow_circle(dl, cx, cy, r)
  local rb = o.hot == "outer" and 0x2a2c30ff or 0x1b1c1fff
  if W.hw > 0 then
    KP.lit_ring(dl, cx, cy, r, 36 * k, U.darken(rb, 0.45), U.lighten(rb, 0.16), 40, nil, fade)
  else
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, r, fade(rb), 40)
  end
  for i = 0, 35 do
    local t = a1 + i * TAU / 36
    local x1, y1 = at(t, 36.5); local x2, y2 = at(t, 39.6)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, fade(0x0c0d0e90), math.max(1.0, 1.3 * k))
  end
  if W.hw > 0 then
    KP.flat_face(dl, cx, cy, 36 * k, rb, fade, 0.1)
  else
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, 36 * k, fade(rb), 40)
  end
  ImGui.DrawList_AddCircle(dl, cx, cy, r, fade(0x00000099), 40, math.max(1.0, 1.1 * k))
  if W.hw > 0 then KP.light_wash(dl, cx, cy, r, fade) end
  local px1, py1 = at(a1, 27); local px2, py2 = at(a1, 36)
  ImGui.DrawList_AddLine(dl, px1, py1, px2, py2, fade(0xf3f3f1ff), math.max(1.5, 4 * k))
  -- the seam, then the inner knob in the cap colour, satin
  local base = o.cap or C.COL.knob_fill
  if o.hot == "inner" then base = U.lighten(base, 0.1) end
  local ri = DUAL_IN * k
  if o.no_inner then return ri end
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, 24.5 * k, fade(0x0b0c0dff), 32)
  if W.hw > 0 then
    W.hw_shadow_circle(dl, cx, cy, ri, 0.6)
    KP.lit_ring(dl, cx, cy, ri, ri * 0.86, U.darken(base, 0.40), U.lighten(base, 0.12), 32, nil, fade)
    KP.lit_disc(dl, cx, cy, ri * 0.86, base, fade, 0.22)
    KP.light_wash(dl, cx, cy, ri, fade)
  else
    ImGui.DrawList_AddCircleFilled(dl, cx, cy, ri, fade(base), 32)
  end
  ImGui.DrawList_AddCircle(dl, cx, cy, ri, fade(0x00000080), 32, math.max(1.0, 1.2 * k))
  local qx1, qy1 = at(a2, 7); local qx2, qy2 = at(a2, 19)
  ImGui.DrawList_AddLine(dl, qx1, qy1, qx2, qy2, fade(cap_ink(base)), math.max(1.5, 3.5 * k))
  -- modulation: a dot on the inner knob for its own, a mark on the ring
  if o.mod2 then W.mod_dot(dl, cx, cy, math.max(2.0, ri * 0.22), base) end
  if o.mod1 then
    local mx, my = at(A_MIN + A_SPAN * 0.5 + math.pi, 31)
    W.mod_dot(dl, mx, my, math.max(1.8, 2.6 * k), 0x1b1c1fff)
  end
  return ri
end

-- Two values on one line, the one being turned lit: "1.2k / +3.0".
local function pair_text(ctx, dl, cx, y, a, b, lit, max_w, prefer)
  local sep = " / "
  local wa = ImGui.CalcTextSize(ctx, a)
  local ws = ImGui.CalcTextSize(ctx, sep)
  local wb = ImGui.CalcTextSize(ctx, b)
  local tot = wa + ws + wb
  if max_w and tot > max_w then
    -- too wide: just the one being turned, or pointed at, or the first
    local one = ((lit or prefer) == 2) and b or a
    centred_text(ctx, dl, cx, y, one, lit and C.COL.accent or C.COL.value, max_w)
    return
  end
  local x = math.floor(cx - tot * 0.5 + 0.5)
  ImGui.DrawList_AddText(dl, x, y, lit == 1 and C.COL.accent or C.COL.value, a)
  ImGui.DrawList_AddText(dl, x + wa, y, C.COL.value, sep)
  ImGui.DrawList_AddText(dl, x + wa + ws, y, lit == 2 and C.COL.accent or C.COL.value, b)
end
W.pair_text = pair_text

local dual_grab = {}   -- id -> "outer" / "inner": which one this drag turns

-- A concentric knob in its cell at the cursor: the knob's size (medium,
-- large or extra large), its name line (both names), the knob, the value
-- line (both values). Where a drag starts says which one it turns: on the
-- inner knob the inner, anywhere else the ring. The wheel turns the inner, Shift+wheel
-- the ring. Returns changed1, v1, changed2, v2, act, where
-- act.double_click is "outer" or "inner" (the one under the pointer).
-- `o`: size, cap, dim, mod1, mod2, shown1, shown2, tip; bip1, bip2 (the
-- ring's or the inner knob's arc from the middle).
function W.dual_knob(ctx, id, label, v1, v2, o)
  o = plain(o or {})
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local sz = (o.size == "large" or o.size == "xl") and C.SIZES[o.size] or C.SIZES.medium
  local cw = math.tointeger(C.CELL_W * sz.w / 2) or C.CELL_W * sz.w / 2
  local ch = math.tointeger(C.CELL_H * sz.h / 2) or C.CELL_H * sz.h / 2
  -- (o.h: the place it's given, when the panel gives it one)
  if o.h and o.h > 0 then ch = o.h end
  local r = sz.d * 0.5
  W.allow_overlap(ctx)
  ImGui.InvisibleButton(ctx, id, cw, ch, ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local active = ImGui.IsItemActive(ctx)
  -- (o.blank: nothing under it, the values in its tooltip)
  local show_value = C.SHOW_VALUES and not o.blank
  local room = ch - W.LABEL_H - C.LABEL_GAP - (show_value and 14 or 0)
  local cx, cy = x + cw * 0.5, y + W.LABEL_H + C.LABEL_GAP + room * 0.5
  local look = { style = o.style, style2 = o.style2, look = o.look, look2 = o.look2, img = o.img, img2 = o.img2 }
  local ri = W.dual_inner_r(r, look)
  local mx, my = ImGui.GetMousePos(ctx)
  local function zone()
    local dx, dy = mx - cx, my - cy
    return (dx * dx + dy * dy <= (ri * 1.15) ^ 2) and "inner" or "outer"
  end
  if ImGui.IsItemActivated(ctx) then dual_grab[id] = zone() end
  local act = {
    right_click  = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right),
    double_click = (hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left)) and zone() or nil,
  }
  -- Ctrl+click: a value typed for the knob under the pointer ("inner" or
  -- "outer" in act.type_in)
  local typing = type_press(ctx, id, act, active)
  if act.type_in then act.type_in = zone() end
  local c1, c2 = false, false
  local turning
  if active and not typing and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    turning = dual_grab[id] or "outer"
    if turning == "inner" then
      local nv = W.drag_from(ctx, id .. ":in", v2)
      if nv and nv ~= v2 then v2, c2 = nv, true end
    else
      local nv = W.drag_from(ctx, id .. ":out", v1)
      if nv and nv ~= v1 then v1, c1 = nv, true end
    end
    ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeNS)
  else
    W.drag_done(id .. ":in"); W.drag_done(id .. ":out")
  end
  if not turning and hovered then
    local wheel = W.control_wheel(ctx)
    if wheel ~= 0 then
      local outer = (ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0
      if outer then v1 = math.max(0, math.min(1, v1 + wheel * C.WHEEL_STEP)); c1 = true
      else v2 = math.max(0, math.min(1, v2 + wheel * C.WHEEL_STEP)); c2 = true end
      W.take_wheel()
    end
  end
  centred_text(ctx, dl, cx, y, label or "", C.COL.label, cw - 2, true)
  local hot = turning or (hovered and zone()) or nil
  W.dual_face(dl, cx, cy, r, v1, v2, { cap = o.cap, dim = o.dim, hot = hot, mod1 = o.mod1, mod2 = o.mod2,
    bip1 = o.bip1, bip2 = o.bip2,
    style = o.style, style2 = o.style2, look = o.look, look2 = o.look2, img = o.img, img2 = o.img2, ctx = ctx })
  -- where it is, for a link's rings: the ring's radius and the inner knob's
  W.last_knob = { cx = cx, cy = cy, r = r, ri = ri, dual = true }
  -- its value inside: the inner knob's in its middle, the ring's under it
  if o.vin then
    -- (the inner knob is small: its value may reach over its edge)
    W.inner_value(ctx, dl, cx, cy, ri, o.shown2, knob_centre_col(o.style2 or o.style, o.cap, o.look2 or o.look), o.dim,
      math.max(2.2, r * 1.5 / ri))
  end
  if show_value and o.vin then
    W.push_small(ctx)
    centred_text(ctx, dl, cx, cy + r + 1, o.shown1 or "", C.COL.value, cw - 2)
    W.pop_small(ctx)
  elseif show_value then
    W.push_small(ctx)
    pair_text(ctx, dl, cx, cy + r + 1, o.shown1 or "", o.shown2 or "",
      (turning == "outer" and 1) or (turning == "inner" and 2) or nil, cw - 2,
      (hot == "inner") and 2 or 1)
    W.pop_small(ctx)
  end
  W.tip(ctx, id, o.tip, hovered, active)
  return c1, v1, c2, v2, act
end

-- ---------------------------------------------------------------------
-- XY pad
-- ---------------------------------------------------------------------
-- Two parameters on one pad: X across, Y up. In the cell (x, y, w, h) the
-- layout gave it: its name line over the pad, its value line under. A
-- click or touch puts the dot there and it follows; Shift-drag moves it
-- finely from where it is, with no jump. Double-click resets both; the
-- wheel moves Y, Shift+wheel X. Returns changed_x, vx, changed_y, vy, act.
-- `o`: cap (the dot's colour), dim, mod, shown_x, shown_y, tip, bipolar
-- (centre lines drawn stronger).
local xy_fine = {}
function W.xypad(ctx, id, x, y, w, h, vx, vy, label, o)
  o = plain(o or {})
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.SetCursorScreenPos(ctx, x, y)
  W.allow_overlap(ctx)
  ImGui.InvisibleButton(ctx, id, w, h, ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local active = ImGui.IsItemActive(ctx)
  local show_value = C.SHOW_VALUES
  local px1, py1 = x + 4, y + W.LABEL_H + C.LABEL_GAP + C.S(1)
  local px2, py2 = x + w - 4, y + h - (show_value and 15 or 4)
  local pw, ph = math.max(8, px2 - px1), math.max(8, py2 - py1)
  local dot = 5.5
  -- where values sit, for whoever draws beside it (a link's bars): X from
  -- x1 (0) to x2 (1), Y from y2 (0) up to y1 (1); the pad's own edges
  W.last_xy = { x1 = px1 + dot, x2 = px2 - dot, y1 = py1 + dot, y2 = py2 - dot,
                left = px1, bottom = py2 }
  local function from_mouse()
    local mx, my = ImGui.GetMousePos(ctx)
    return math.max(0, math.min(1, (mx - px1 - dot) / math.max(1, pw - 2 * dot))),
           math.max(0, math.min(1, 1 - (my - py1 - dot) / math.max(1, ph - 2 * dot)))
  end
  local act = {
    right_click  = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right),
    double_click = hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
  }
  -- Ctrl+click: a value typed for X (the pad's left half) or Y (its right),
  -- "x" or "y" in act.type_in; the dot stays put
  local typing = type_press(ctx, id, act, active)
  if act.type_in then
    local mx = ImGui.GetMousePos(ctx)
    act.type_in = (mx > x + w * 0.5) and "y" or "x"
  end
  local cx_, cy_ = false, false
  local shift = (ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0
  if ImGui.IsItemActivated(ctx) then xy_fine[id] = shift end
  if active and not typing and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) and not act.double_click then
    local nx, ny
    if shift then
      local dx, dy = ImGui.GetMouseDelta(ctx)
      nx = math.max(0, math.min(1, vx + dx * C.FINE_MULT / math.max(1, pw)))
      ny = math.max(0, math.min(1, vy - dy * C.FINE_MULT / math.max(1, ph)))
    elseif xy_fine[id] then
      -- began fine: carries on relative, at full speed, without a jump
      local dx, dy = ImGui.GetMouseDelta(ctx)
      nx = math.max(0, math.min(1, vx + dx / math.max(1, pw)))
      ny = math.max(0, math.min(1, vy - dy / math.max(1, ph)))
    else
      nx, ny = from_mouse()
    end
    if nx ~= vx then vx, cx_ = nx, true end
    if ny ~= vy then vy, cy_ = ny, true end
  elseif hovered then
    local wheel = W.control_wheel(ctx)
    if wheel ~= 0 then
      if shift then vx = math.max(0, math.min(1, vx + wheel * C.WHEEL_STEP)); cx_ = true
      else vy = math.max(0, math.min(1, vy + wheel * C.WHEEL_STEP)); cy_ = true end
      W.take_wheel()
    end
  end
  local function fade(col) return o.dim and U.with_alpha(col, 0x70) or col end
  centred_text(ctx, dl, x + w * 0.5, y, label or "", C.COL.label, w - 4, true)
  -- the pad: set into the panel, a faint grid, the centre lines stronger
  local under = o.under or C.COL.panel_bg
  local light = U.is_light(under)
  ImGui.DrawList_AddRectFilled(dl, px1, py1, px2, py2, light and 0x0000002e or 0x00000059, 4.0)
  ImGui.DrawList_AddRect(dl, px1, py1, px2, py2, light and 0x00000066 or 0x00000099, 4.0, 0, 1.0)
  ImGui.DrawList_AddLine(dl, px1 + 1, py1 + 0.5, px2 - 1, py1 + 0.5, 0x00000040, 1.0)
  local grid = light and 0x0000001c or 0xffffff12
  for i = 1, 3 do
    local gx = px1 + pw * i / 4
    local gy = py1 + ph * i / 4
    local g = (i == 2) and (light and 0x00000030 or 0xffffff20) or grid
    ImGui.DrawList_AddLine(dl, gx, py1 + 1, gx, py2 - 1, g, 1.0)
    ImGui.DrawList_AddLine(dl, px1 + 1, gy, px2 - 1, gy, g, 1.0)
  end
  -- the crosshair and the dot, in the cap colour
  local col = o.cap or C.COL.knob_fill
  local dx = px1 + dot + vx * (pw - 2 * dot)
  local dy = py1 + dot + (1 - vy) * (ph - 2 * dot)
  ImGui.DrawList_AddLine(dl, dx, py1 + 1, dx, py2 - 1, fade(U.with_alpha(col, 0x70)), 1.0)
  ImGui.DrawList_AddLine(dl, px1 + 1, dy, px2 - 1, dy, fade(U.with_alpha(col, 0x70)), 1.0)
  local hot = hovered or active
  if hot then ImGui.DrawList_AddCircleFilled(dl, dx, dy, dot + 4, fade(U.with_alpha(col, 0x30)), 20) end
  ImGui.DrawList_AddCircleFilled(dl, dx, dy, dot, fade(col), 20)
  ImGui.DrawList_AddCircle(dl, dx, dy, dot, fade(0x000000a0), 20, 1.0)
  if o.mod then W.mod_corner(dl, px2, py1, 6, 0x101112ff) end
  if show_value then
    W.push_small(ctx)
    pair_text(ctx, dl, x + w * 0.5, py2 + 2, o.shown_x or "", o.shown_y or "", nil, w - 4)
    W.pop_small(ctx)
  end
  W.tip(ctx, id, o.tip, hovered, active)
  return cx_, vx, cy_, vy, act
end

-- ---------------------------------------------------------------------
-- toggle
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- button faces: how a toggle or a button row's buttons look
-- ---------------------------------------------------------------------
-- A button's Style (its right-click Style menu, saved in the Style line's
-- style field; nil is flat):
--   lens     a lit lens: tinted dark glass when off; on, a hot centre
--            fading out to the colour, a glow round it, a glossy top
--   window   an LED window: a neutral button with a small LED strip
--            across its top that lights
--   backlit  a backlit cap: dark, and on, its edge and lettering glow
-- Drawn over (x1, y1)-(x2, y2) with corner radius rr. `col` is the lit
-- colour. Returns the ink for its text, how far down to move the text
-- (the window's strip takes the top), and a colour to glow the text in.
local function vfill(dl, x1, y1, x2, y2, top, bot)
  ImGui.DrawList_AddRectFilledMultiColor(dl, x1, y1, x2, y2, top, top, bot, bot)
end

local function glow(dl, x1, y1, x2, y2, rr, col, steps, a0)
  for i = steps, 1, -1 do
    local a = math.floor(a0 * (steps - i + 1) / steps / 1.6)
    ImGui.DrawList_AddRectFilled(dl, x1 - i, y1 - i, x2 + i, y2 + i, U.with_alpha(col, a), rr + i)
  end
end

-- the faced styles: only these stand off the plate and cast a shadow;
-- a flat button (or a combo) is printed on it
W.FACED = { lens = true, window = true, backlit = true }

function W.button_face(dl, x1, y1, x2, y2, rr, on, col, style, hot)
  local w, h = x2 - x1, y2 - y1
  if style == "minimal" or style == "solid" then
    -- Minimal: a flat block, no outline. Solid: the same lit, with a fine
    -- edge unlit and rounder corners. The text judged against the fill.
    local solid = style == "solid"
    local r2 = solid and math.max(rr, 4.0) or math.min(rr, 2.0)
    local bg = on and col or C.COL.toggle_off
    if hot then bg = on and U.lighten(bg, 0.08) or C.COL.knob_body_hi end
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, bg, r2)
    if solid and not on then ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, C.COL.knob_ring, r2, 0, 1.0) end
    return on and (U.is_light(bg) and 0x0d1116ff or 0xf4f4f2ff) or C.COL.toggle_text, 0, nil
  elseif style == "lens" then
    if on then
      glow(dl, x1, y1, x2, y2, rr, col, 5, 0x60)
      ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, lerp_col(col, 0x000000ff, 0.28), rr)
      ImGui.DrawList_AddRectFilled(dl, x1 + 1.5, y1 + 1.5, x2 - 1.5, y2 - 1.5, col, rr)
      -- the hot centre: brighter toward the middle
      for k = 1, 6 do
        local ix, iy = w * (0.08 + k * 0.05), h * (0.10 + k * 0.05)
        ImGui.DrawList_AddRectFilled(dl, x1 + ix, y1 + iy, x2 - ix, y2 - iy,
          U.with_alpha(U.lighten(col, 0.1 + k * 0.07), 0x38), math.min(rr + 4, h * 0.5))
      end
      vfill(dl, x1 + 3, y1 + 2, x2 - 3, y1 + h * 0.42, 0xffffff60, 0xffffff00)
      ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, lerp_col(col, 0x000000ff, 0.45), rr, 0, 1.0)
      return U.is_light(col) and 0x1a1408ff or 0xf8f8f6ff, 0, nil
    end
    local base = lerp_col(0x1d1f22ff, col, hot and 0.30 or 0.22)
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, base, rr)
    vfill(dl, x1 + 1, y1 + h * 0.5, x2 - 1, y2 - 1, 0x00000000, 0x00000060)
    vfill(dl, x1 + 3, y1 + 2, x2 - 3, y1 + h * 0.42, 0xffffff28, 0xffffff00)
    ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, 0x000000a8, rr, 0, 1.0)
    return lerp_col(0x7a7a7aff, col, 0.45), 0, nil

  elseif style == "window" then
    local body = hot and U.lighten(C.COL.toggle_off, 0.08) or C.COL.toggle_off
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, body, rr)
    vfill(dl, x1 + 1, y1 + 1, x2 - 1, y1 + h * 0.5, 0xffffff14, 0xffffff00)
    ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, C.COL.knob_ring, rr, 0, 1.0)
    -- the strip: shorter and thinner on a short button
    local sh = (h < 18) and 2 or 3
    local sx = math.max(4, w * 0.22)
    local sy = y1 + ((h < 18) and 2.5 or 3.5)
    if on then
      glow(dl, x1 + sx, sy, x2 - sx, sy + sh, 1.5, col, 3, 0x70)
      ImGui.DrawList_AddRectFilled(dl, x1 + sx, sy, x2 - sx, sy + sh, U.lighten(col, 0.45), 1.5)
    else
      ImGui.DrawList_AddRectFilled(dl, x1 + sx, sy, x2 - sx, sy + sh, lerp_col(0x111111ff, col, 0.22), 1.5)
    end
    return on and U.lighten(C.COL.toggle_text, 0.15) or C.COL.toggle_text, sh * 0.5 + 1, nil

  elseif style == "backlit" then
    local body = hot and U.lighten(C.COL.toggle_off, 0.06) or C.COL.toggle_off
    if on then glow(dl, x1, y1, x2, y2, rr, col, 4, 0x40) end
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, body, rr)
    vfill(dl, x1 + 1, y1 + 1, x2 - 1, y1 + h * 0.5, 0xffffff12, 0xffffff00)
    if on then
      for i = 4, 1, -1 do       -- light leaking in from the edge
        ImGui.DrawList_AddRect(dl, x1 + i, y1 + i, x2 - i, y2 - i, U.with_alpha(col, 0x0c * (5 - i)), rr, 0, 1.5)
      end
      ImGui.DrawList_AddRect(dl, x1 + 0.5, y1 + 0.5, x2 - 0.5, y2 - 0.5, U.lighten(col, 0.25), rr, 0, 1.6)
      return U.lighten(col, 0.55), 0, col
    end
    ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, 0x00000099, rr, 0, 1.0)
    return U.with_alpha(C.COL.toggle_text, 0x99), 0, nil
  end
  return nil
end

-- Text with a soft glow behind it, for a backlit button's lettering.
local function glow_text(ctx, dl, cx, ty, t, ink, gcol, maxw)
  if gcol then
    for _, d in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
      centred_text(ctx, dl, cx + d[1], ty + d[2], t, U.with_alpha(gcol, 0x55), maxw, true)
    end
  end
  centred_text(ctx, dl, cx, ty, t, ink, maxw, true)
end

-- opts.text: what the button says, in place of ON / OFF -- its button
-- text or the state's name (TS_CV_Mappings.button_text).
-- opts.under: the reading under it (TS_CV_Mappings.under_text), false for
-- none; nil: `formatted`, unless the button says it already.
-- opts.on_col: the colour it lights when on (C.TOGGLE_COLS), in place of
-- the theme's; its text goes dark or light to read on it.
-- opts.style: its face -- lens, window or backlit (W.button_face), or a
-- hardware switch (TS_CV_Switches: bat, rocker, lamp ...); nil flat.
-- opts.size: "small" makes it a half-height cell that is all button, like
-- a lit push-button on hardware -- no name above or value below, so the
-- caller puts the name on the button when the state has no name of its own.
function W.toggle(ctx, id, label, value, formatted, opts)
  opts = defaulted(plain(opts or {}), "button")
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local small = opts.size == "small"
  -- (opts.w: a grid's place, any width; else a cell)
  local cw, ch = opts.w or C.CELL_W, small and (C.CELL_H // 2) or C.CELL_H

  W.allow_overlap(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, cw, ch,
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local act = {
    right_click  = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right),
    double_click = hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
  }

  -- `pressed` fires for either button, so flip only on a left click.
  local changed = false
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then
    value = (value >= 0.5) and 0 or 1
    changed = true
  end

  local on = value >= 0.5
  local label_h = W.LABEL_H
  local bx1, by1 = x + C.CTL_MARGIN, y + label_h + C.LABEL_GAP + C.S(1)
  local bx2, by2 = x + cw - C.CTL_MARGIN, y + label_h + C.LABEL_GAP + C.S(1) + C.KNOB_D - C.S(8)
  -- small: as a row of buttons half a cell tall (W.button_row's short)
  if small then by1 = y + 3; by2 = by1 + math.min(C.KNOB_D - C.S(8), ch - 4) end
  local cx = x + cw * 0.5

  if not small then
    centred_text(ctx, dl, cx, y, label or "", C.COL.label, cw - 2, true)
  end

  -- its own picture: Off and On, two frames of a strip or two files
  if opts.img then
    local im = opts.img
    local file = (on and im.file2) or im.file
    local img, iw, ih = W.picture(ctx, im, file)
    if img and iw and iw > 0 and ih > 0 then
      local one = file ~= im.file
      local k = (not one and on) and math.min(1, (im.frames or 1) - 1) or 0
      local py1 = small and (y + 2) or (y + label_h + C.LABEL_GAP)
      local py2 = small and (y + ch - 2) or (py1 + C.KNOB_D)
      local grow = 1 + 0.18 * (im.size or 0)
      local m = (py2 - py1) * (grow - 1) * 0.5
      local fim = one and { frames = 1 } or im
      local bx1, by1, bx2, by2 = x + 3 - m, py1 - m, x + cw - 3 + m, py2 + m
      W.picture_shadow(im, math.min(bx2 - bx1, by2 - by1) * 0.5, function(dx, dy, g, col)
        W.draw_frame(dl, img, iw, ih, fim, k, bx1 + dx - g, by1 + dy - g, bx2 + dx + g, by2 + dy + g, col)
      end)
      W.draw_frame(dl, img, iw, ih, fim, k, bx1, by1, bx2, by2, hovered and 0xffffffff or 0xf2f2f2ff)
      if opts.mod then W.mod_corner(dl, x + cw - 6, py1, 5, on and (opts.on_col or C.COL.toggle_on) or C.COL.toggle_off) end
      W.tip(ctx, id, opts.tooltip, hovered, ImGui.IsItemActive(ctx))
      return changed, value, act, pressed
    end
  end

  local txt = opts.text or (on and "ON" or "OFF")
  local _, th = ImGui.CalcTextSize(ctx, txt)
  if SW.is(opts.style) then
    -- a hardware switch, in the space a knob takes; in the theme's flat
    -- look when the 3D effect is off
    local sy1 = small and (y + 2) or (y + label_h + C.LABEL_GAP)
    local sy2 = small and (y + ch - 2) or (sy1 + C.KNOB_D)
    SW.draw(ctx, dl, opts.style, x + 4, sy1, x + cw - 4, sy2, on, opts.on_col or C.COL.toggle_on,
      (W.hw or 0) <= 0, txt, hovered, opts.on_col)
    if opts.mod then
      W.mod_corner(dl, x + cw - 6, sy1, 5, on and (opts.on_col or C.COL.toggle_on) or C.COL.toggle_off)
    end
    -- what the state's called, under it (a lamp says it on its cap)
    if not small then
      local under = (opts.style ~= "lamp" and (opts.under or opts.text))
        or (opts.style == "lamp" and opts.under) or (C.SHOW_VALUES and not opts.text and formatted) or nil
      if under then
        W.push_small(ctx)
        centred_text(ctx, dl, cx, sy2 + 1, under, C.COL.value, cw - 2)
        W.pop_small(ctx)
      end
    end
    W.tip(ctx, id, opts.tooltip, hovered, ImGui.IsItemActive(ctx))
    return changed, value, act, pressed
  end
  if W.FACED[opts.style or ""] then W.hw_shadow_rect(dl, bx1, by1, bx2, by2, 3.0) end
  local ink, dy, gcol = W.button_face(dl, bx1, by1, bx2, by2, 3.0, on,
    opts.on_col or C.COL.toggle_on, opts.style, hovered)
  if not ink then
    local bg = on and (opts.on_col or C.COL.toggle_on) or C.COL.toggle_off
    if hovered then bg = U.with_alpha(bg, 0xdd) end
    ImGui.DrawList_AddRectFilled(dl, bx1, by1, bx2, by2, bg, 3.0)
    ImGui.DrawList_AddRect(dl, bx1, by1, bx2, by2, C.COL.knob_ring, 3.0, 0, 1.0)
    ink, dy = on and ((opts.on_col and not U.is_light(opts.on_col)) and 0xf4f4f2ff or 0x0d1116ff)
              or C.COL.toggle_text, 0
  end
  -- (in the small type a row of buttons uses, so the two match)
  W.push_small(ctx)
  local _, sth = ImGui.CalcTextSize(ctx, txt)
  glow_text(ctx, dl, cx, (by1 + by2) * 0.5 - sth * 0.5 + dy, txt, ink, gcol, bx2 - bx1 - 4)
  W.pop_small(ctx)
  if opts.mod then
    W.mod_corner(dl, bx2, by1, 5, on and (opts.on_col or C.COL.toggle_on) or C.COL.toggle_off)
  end

  local under = opts.under
  if under == nil then under = not opts.text and formatted end
  if C.SHOW_VALUES and under and not small then
    W.push_small(ctx)
    centred_text(ctx, dl, cx, by2 + 2, under, C.COL.value, cw - 2)
    W.pop_small(ctx)
  end
  W.tip(ctx, id, opts.tooltip, hovered, ImGui.IsItemActive(ctx))

  return changed, value, act, pressed
end

-- ---------------------------------------------------------------------
-- button row (a stepped parameter's choices as buttons)
-- ---------------------------------------------------------------------

-- A dropdown shown as buttons: one per choice, the current one lit, like
-- the VCA / FET / OPT row on a hardware compressor. `choices` is the
-- panel's list, { norm, text } each; `opts`:
--   dir      "across" (a row under the name), "down" (a column) or "grid"
--            (rows, as near square as the count allows: C.button_grid)
--   n        how many buttons the cell was given room for
--   w, h     the cell, in pixels
--   on_col   the lit colour (C.TOGGLE_COLS), nil for the theme's
--   on_cols  a lit colour per choice (by its place), in place of on_col
--   style    the buttons' face (W.button_face), nil for flat
--   gap      px between the buttons (at 100%), nil for the usual
--   rev      every button lit but the current one
--   tooltip
-- returns changed, value, act -- the value being the clicked choice's.
-- Labels are in the small type, shortened to fit; the full one is in the
-- tooltip of whichever button is under the pointer.
-- A step button (opts.dir "step"): one button that steps through the
-- choices -- click for the next, round from the end, Shift+click back,
-- the wheel along them -- with lamps: beside it (opts.leds nil, with
-- their names unless opts.ledn is false), in a row over it ("over", the
-- choice's name on the cap), in a column over it, names on their left
-- ("column"), or none ("none", the name on the cap in its colour). A lamp
-- for each choice, lit for its own (or every one up to it, opts.upto) in
-- its colour; or the button's own lamps (opts.pattern: names, cols, and
-- bits, what each choice lights). Its face is a button's (W.button_face)
-- or a push-button switch's (lamp, round button, jewel lamp). Drawn under
-- the name the row put up.
local STEP_SWITCH = { lamp = true, roundbtn = true, jewel = true }
W.STEP_SWITCH = STEP_SWITCH
-- How tall a step button's place has to be for its name over it, with
-- `n` lamps: a button 18 px tall at least, its lamps (8 px apart down its
-- side or over it, a row over it) too. Shorter, it's all button, its name
-- in the tooltip.
function W.step_named_h(o, n)
  local body = (o.leds == "none") and 18 or (o.leds == "over") and 28
    or (o.leds == "column") and ((n or 2) * 8 + 20) or math.max(18, (n or 2) * 8)
  return W.LABEL_H + C.LABEL_GAP + body
end
local function step_button(ctx, dl, x, y, cw, ch, hovered, value, choices, n, cur, opts)
  local changed = false
  local base_col = opts.on_col or C.COL.toggle_on
  local on_cols = opts.on_cols or {}
  local pat = opts.pattern
  -- the lamps: how many, each one's name, colour and whether it's lit
  local m = pat and #pat.names or n
  local function lamp_name(i) if pat then return pat.names[i] or "" end return choices[i].text or "" end
  local function lamp_col(i) if pat then return pat.cols[i] or base_col end return on_cols[i] or base_col end
  local function lamp_lit(i)
    if pat then return (((pat.bits[cur] or 0) >> (i - 1)) & 1) == 1 end
    return opts.upto and (i <= cur) or (i == cur)
  end
  local where = opts.leds
  local names = (where == nil or where == "column") and opts.ledn ~= false
  -- no button: just the named lamps, a list to click
  local hide = opts.nobtn and names and not pat
  local top, bot = opts.no_name and (y + 2) or (y + W.LABEL_H + C.LABEL_GAP), y + ch - 2

  -- where the cap and the lamps go: a cap up to 26 px tall, at the top
  -- of its room, its centre or its bottom (opts.place)
  local place = opts.place or "top"
  local function cap_in(l, r, t, b)
    local hh = math.min(26, b - t) * 0.5
    local mid = (place == "centre") and (t + b) * 0.5 or (place == "bottom") and (b - hh) or (t + hh)
    return l, mid - hh, r, mid + hh
  end
  local bx1, by1, bx2, by2
  local lamps, name_left = {}, false
  if where == "over" then
    local sp = math.min(12, (cw - 8) / math.max(1, m))
    local lx0 = x + cw * 0.5 - sp * (m - 1) * 0.5
    for i = 1, m do lamps[i] = { lx0 + (i - 1) * sp, top + 5 } end
    bx1, by1, bx2, by2 = cap_in(x + 4, x + cw - 4, top + 12, bot)
  elseif where == "column" then
    -- a column over the cap, names on their left, as on the hardware; the
    -- cap at the foot, the same size whatever the count, so a row of them
    -- lines up
    local caph = hide and 0 or math.min(26, math.max(14, bot - top - m * 8 - 2))
    local sp = math.max(8, math.min(12, (bot - caph - 2 - top) / math.max(1, m)))
    local lx = names and (x + cw - 9) or (x + cw * 0.5)
    for i = 1, m do lamps[i] = { lx, top + 5 + (i - 1) * sp } end
    name_left = names
    bx1, by1, bx2, by2 = x + 4, bot - caph, x + cw - 4, bot
  elseif where == "none" then
    if opts.img and n > 1 and (opts.img.frames or 1) >= n and not opts.img.file2 then
      -- (a picture for each choice, lamps and all: the whole place)
      bx1, by1, bx2, by2 = x + 2, top, x + cw - 2, bot
    else
      bx1, by1, bx2, by2 = cap_in(x + 4, x + cw - 4, top + 2, bot)
    end
  else
    local capw = hide and -4 or names and math.min(34, cw * 0.42) or math.max(20, cw - 22)
    local sp = math.min(12, (bot - top) / math.max(1, m))
    local span = sp * (m - 1)
    -- (in line with the cap beside them, or from the top or foot alone)
    local ly0 = (top + bot) * 0.5 - span * 0.5
    local caph = math.min(26, bot - top)
    if place == "top" then
      ly0 = top + sp * 0.5
      if not hide then ly0 = math.max(ly0, top + caph * 0.5 - span * 0.5) end
    elseif place == "bottom" then
      ly0 = bot - sp * 0.5 - span
      if not hide then ly0 = math.min(ly0, bot - caph * 0.5 - span * 0.5) end
    end
    for i = 1, m do lamps[i] = { x + 13 + capw, ly0 + (i - 1) * sp } end
    bx1, by1, bx2, by2 = cap_in(x + 4, x + 4 + capw, top, bot)
  end

  local mx, my = ImGui.GetMousePos(ctx)
  -- the lamp (and its name) under the pointer: a click goes straight there
  local on_lamp
  if hovered and not pat and where ~= "none" and #lamps > 1 then
    local sp = math.abs((lamps[2][1] - lamps[1][1]) + (lamps[2][2] - lamps[1][2]))
    local half = math.max(4, sp * 0.5)
    for i = 1, math.min(n, #lamps) do
      local lx, ly = lamps[i][1], lamps[i][2]
      local inside
      if where == "over" then
        inside = math.abs(mx - lx) <= half and math.abs(my - ly) <= 6
      elseif name_left then
        inside = math.abs(my - ly) <= half and mx >= x and mx <= lx + 6
      else
        inside = math.abs(my - ly) <= half and mx >= lx - 6 and mx <= x + cw
      end
      if inside then on_lamp = i break end
    end
  end
  local to
  if hovered and ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then
    if on_lamp then to = on_lamp
    elseif not hide then
      local back = (ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0
      to = (cur - 1 + (back and -1 or 1)) % n + 1
    end
  elseif hovered and not W.wheel_taken() then
    local wv = W.control_wheel(ctx)
    if wv ~= 0 then
      W.take_wheel()
      to = math.max(1, math.min(n, cur + (wv > 0 and 1 or -1)))
    end
  end
  if to and to ~= cur then cur, value, changed = to, choices[to].norm, true end
  local cap_text = (where == "over" or where == "none" or not names) and (choices[cur].text or "") or nil
  local hot = hovered and not hide and not on_lamp and mx >= bx1 and mx <= bx2 and my >= by1 and my <= by2
  -- lit while it's held down, as a momentary button is
  local held = ImGui.IsItemActive(ctx) and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) and not on_lamp
  local ink_col = (where == "none" and not pat and not held) and (on_cols[cur] or nil) or nil
  local cap_col = pat and base_col or (on_cols[cur] or base_col)
  -- its own pictures: Off, and On while held
  local pic_img, piw, pih
  if opts.img and not hide then
    local file = (held and opts.img.file2) or opts.img.file
    pic_img, piw, pih = W.picture(ctx, opts.img, file)
    if pic_img and piw and piw > 0 and pih > 0 then
      local own = file ~= opts.img.file
      local k = (not own and held) and math.min(1, (opts.img.frames or 1) - 1) or 0
      -- a frame for each choice (and, with twice as many, each one held);
      -- two frames beside lamps stay Off and On, two choices or not
      local nf = opts.img.frames or 1
      if not own and n > 1 and nf >= n and (nf > 2 or where == "none") then
        k = (nf >= 2 * n) and ((cur - 1) * 2 + (held and 1 or 0)) or (cur - 1)
      end
      local g = (by2 - by1) * 0.18 * (opts.img.size or 0) * 0.5
      local fim = own and { frames = 1 } or opts.img
      W.picture_shadow(opts.img, math.min(bx2 - bx1, by2 - by1) * 0.5 + g, function(dx, dy, gg, col)
        W.draw_frame(dl, pic_img, piw, pih, fim, k, bx1 - g + dx - gg, by1 - g + dy - gg, bx2 + g + dx + gg, by2 + g + dy + gg, col)
      end)
      W.draw_frame(dl, pic_img, piw, pih, fim, k, bx1 - g, by1 - g, bx2 + g, by2 + g)
    else
      pic_img = nil
    end
  end
  if pic_img or hide then
    -- (the picture is the whole cap; or there's none)
  elseif STEP_SWITCH[opts.style or ""] then
    SW.draw(ctx, dl, opts.style, bx1, by1, bx2, by2, held, cap_col, not C.EFFECT_3D,
      cap_text or "", hot, nil)
  else
    if W.FACED[opts.style or ""] then W.hw_shadow_rect(dl, bx1, by1, bx2, by2, 2.0) end
    local ink, dy, gcol = W.button_face(dl, bx1, by1, bx2, by2, 2.5, held, cap_col, opts.style, hot)
    if not ink then
      ImGui.DrawList_AddRectFilled(dl, bx1, by1, bx2, by2,
        held and cap_col or (hot and C.COL.knob_body_hi or C.COL.toggle_off), 2.5)
      ImGui.DrawList_AddRect(dl, bx1, by1, bx2, by2, C.COL.knob_ring, 2.5, 0, 1.0)
      ink, dy = held and (U.is_light(cap_col) and 0x0d1116ff or 0xf4f4f2ff) or C.COL.toggle_text, 0
    end
    if cap_text and cap_text ~= "" then
      W.push_small(ctx)
      local _, th = ImGui.CalcTextSize(ctx, cap_text)
      glow_text(ctx, dl, (bx1 + bx2) * 0.5, (by1 + by2) * 0.5 - th * 0.5 + (dy or 0), cap_text,
        ink_col or ink, (not ink_col) and gcol or nil, bx2 - bx1 - 4)
      W.pop_small(ctx)
    end
  end

  -- the lamps, and their names beside them (or on their left)
  if where ~= "none" then
    if names then W.push_small(ctx) end
    for i, l in ipairs(lamps) do
      local lit = lamp_lit(i)
      W.lamp(dl, l[1], l[2], lit and lamp_col(i) or false)
      if names then
        local t = lamp_name(i)
        local room = name_left and (l[1] - 7 - x - 1) or (x + cw - (l[1] + 7) - 1)
        if room > 6 then
          local tw, th = ImGui.CalcTextSize(ctx, t)
          while tw > room and #t > 1 do t = t:sub(1, -2); tw = ImGui.CalcTextSize(ctx, t) end
          local tx = name_left and (l[1] - 7 - tw) or (l[1] + 7)
          ImGui.DrawList_AddText(dl, tx, l[2] - th * 0.5, (lit or on_lamp == i) and C.COL.header_text or C.COL.label, t)
        end
      end
    end
    if names then W.pop_small(ctx) end
  end
  if opts.mod then W.mod_corner(dl, bx2, by1, 5, C.COL.toggle_off) end
  W.tip(ctx, opts.id_tip, opts.no_name and ((opts.label or "") .. ": " .. (choices[cur].text or ""))
    or opts.tooltip or choices[cur].text, hovered, false)
  return changed, value
end

function W.button_row(ctx, id, label, value, choices, opts)
  opts = defaulted(plain(opts or {}), "button")
  if SW.is(opts.style) and not (opts.dir == "step" and STEP_SWITCH[opts.style]) then
    opts.style = nil     -- (a switch can't be a row)
  end
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local cw, ch = opts.w or C.CELL_W, opts.h or C.CELL_H

  W.allow_overlap(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, cw, ch,
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local act = { right_click = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right), double_click = false }

  local cx = x + cw * 0.5
  -- (a step button too short for its name over it: all button)
  -- (and one whose own picture, a frame per choice, is the whole place:
  -- it fills the place to the pixel, so no name over it)
  local whole_pic = opts.dir == "step" and opts.leds == "none" and opts.img and not opts.img.file2
    and (opts.img.frames or 1) >= math.min(#choices, opts.n or #choices) and #choices > 1
  if opts.dir == "step" and (whole_pic or ch < W.step_named_h(opts, opts.pattern and #opts.pattern.names
                                                   or math.min(#choices, opts.n or #choices))) then
    opts.no_name, opts.label = true, label
  elseif not opts.short and not (opts.dir ~= "step" and opts.dir ~= "grid" and opts.dir ~= "down"
      and opts.img and not opts.img.file2
      and (opts.img.frames or 1) >= 2 * math.min(#choices, opts.n or #choices)) then
    -- (half a cell tall: just the buttons, their name in the tooltip, as
    -- a dropdown's box)
    centred_text(ctx, dl, cx, y, label or "", C.COL.label, cw - 2, true)
  end

  local n = math.min(#choices, opts.n or #choices)
  if n < 1 then return false, value, act, pressed end

  -- the current choice: the one nearest the value
  local cur, best = 1, math.huge
  for i = 1, n do
    local d = math.abs((choices[i].norm or 0) - value)
    if d < best then cur, best = i, d end
  end

  if opts.dir == "step" then
    opts.id_tip = id
    local changed
    changed, value = step_button(ctx, dl, x, y, cw, ch, hovered, value, choices, n, cur, opts)
    return changed, value, act, pressed
  end

  -- a row of its own pictures (an Off and an On for each button): the
  -- names are on the faceplate, so no name over it, and the buttons fill
  -- the place, as tall as it is (x+4 .. x+w-4, y+3 .. y+h-1)
  local pic_row = opts.dir ~= "grid" and opts.dir ~= "down" and opts.img and not opts.img.file2
    and (opts.img.frames or 1) >= 2 * n
  -- each button's rect
  local top = (opts.short or pic_row) and (y + 2) or (y + W.LABEL_H + C.LABEL_GAP)
  local rects = {}
  if opts.dir == "grid" then
    local cols, nr = C.button_grid(n)
    local M, g = C.CTL_MARGIN, opts.gap and C.S(opts.gap) or 2
    local bw = (cw - 2 * M - (cols - 1) * g) / cols
    local bh = math.max(12, math.floor((y + ch - top - 2 - (nr - 1) * g) / nr))
    for i = 1, n do
      local col, row = (i - 1) % cols, (i - 1) // cols
      local l, t = x + M + col * (bw + g), top + row * (bh + g)
      rects[i] = { l, t, l + bw, t + bh }
    end
  elseif opts.dir == "down" then
    -- taller as the cell grows, as a row's grow wider
    local g = opts.gap and C.S(opts.gap) or 2
    local bh = math.max(14, math.floor((y + ch - top - 2 - (n - 1) * g) / n))
    for i = 1, n do
      local by = top + (i - 1) * (bh + g)
      rects[i] = { x + C.CTL_MARGIN, by, x + cw - C.CTL_MARGIN, by + bh }
    end
  else
    local bx0, bx1 = x + C.CTL_MARGIN, x + cw - C.CTL_MARGIN
    local g = opts.gap and C.S(opts.gap) or 1
    local bw = (bx1 - bx0 - (n - 1) * g) / n
    -- as tall as a button (W.toggle's), where there's room
    local by1 = top + 1
    local bh = math.max(14, math.min((pic_row and not opts.short) and math.huge or (C.KNOB_D - C.S(8)), y + ch - by1 - 1))
    for i = 1, n do
      local l = bx0 + (i - 1) * (bw + g)
      rects[i] = { l, by1, l + bw, by1 + bh }
    end
  end

  local mx, my = ImGui.GetMousePos(ctx)
  local under
  for i, r in ipairs(rects) do
    if hovered and mx >= r[1] and mx <= r[3] and my >= r[2] and my <= r[4] then under = i end
  end

  local changed = false
  if under and ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) and under ~= cur then
    cur, value, changed = under, choices[under].norm, true
  end

  local base_col = opts.on_col or C.COL.toggle_on
  local on_cols = opts.on_cols or {}
  if W.FACED[opts.style or ""] then
    for _, r in ipairs(rects) do W.hw_shadow_rect(dl, r[1], r[2], r[3], r[4], 2.0) end
  end
  W.push_small(ctx)
  for i, r in ipairs(rects) do
    local lit = (i == cur) ~= (opts.rev and true or false)
    local on_col = on_cols[i] or base_col
    local on_ink = U.is_light(on_col) and 0x0d1116ff or 0xf4f4f2ff
    -- its own picture (Img<n>): each button drawn as the Off picture, the
    -- chosen one as the On (two frames of a strip or two files); its name
    -- is left to the faceplate, as on hardware
    local pic = false
    if opts.img then
      local im = opts.img
      local file = (lit and im.file2) or im.file
      local img, iw, ih = W.picture(ctx, im, file)
      if img and iw and iw > 0 and ih > 0 then
        local one = file ~= im.file
        -- (a strip of an Off and an On for each button, in order: each its own)
        local nf = im.frames or 1
        local k
        if not one and nf >= 2 * n then k = (i - 1) * 2 + (lit and 1 or 0)
        else k = (not one and lit) and math.min(1, nf - 1) or 0 end
        W.draw_frame(dl, img, iw, ih, one and { frames = 1 } or im, k, r[1], r[2], r[3], r[4],
          i == under and 0xffffffff or 0xf2f2f2ff)
        pic = true
      end
    end
    local ink, dy, gcol
    if not pic then
      ink, dy, gcol = W.button_face(dl, r[1], r[2], r[3], r[4], 2.0, lit, on_col,
        opts.style, i == under)
    end
    if pic then
      -- (drawn: no face, no name)
    elseif not ink then
      local bg = lit and on_col or C.COL.toggle_off
      if i == under and not lit then bg = U.with_alpha(bg, 0xdd) end
      ImGui.DrawList_AddRectFilled(dl, r[1], r[2], r[3], r[4], bg, 2.0)
      ImGui.DrawList_AddRect(dl, r[1], r[2], r[3], r[4], C.COL.knob_ring, 2.0, 0, 1.0)
      ink, dy = lit and on_ink or C.COL.toggle_text, 0
    end
    if not pic then
      local t = choices[i].text or ""
      local _, th = ImGui.CalcTextSize(ctx, t)
      glow_text(ctx, dl, (r[1] + r[3]) * 0.5, (r[2] + r[4]) * 0.5 - th * 0.5 + dy, t,
        ink, gcol, r[3] - r[1] - 2)
    end
  end
  W.pop_small(ctx)
  if opts.mod and #rects > 0 then
    -- on the top-right button of the group
    local best = 1
    for i, r in ipairs(rects) do
      if r[2] < rects[best][2] - 0.5 or (math.abs(r[2] - rects[best][2]) <= 0.5 and r[3] > rects[best][3]) then best = i end
    end
    local r = rects[best]
    W.mod_corner(dl, r[3], r[2], 5, (best == cur) ~= (opts.rev and true or false) and (on_cols[best] or base_col) or C.COL.toggle_off)
  end

  W.tip(ctx, id, under and ((opts.short and label and label ~= "") and (label .. ": " .. choices[under].text) or choices[under].text)
    or opts.tooltip, hovered, false)
  return changed, value, act, pressed
end

-- ---------------------------------------------------------------------
-- combo (stepped parameter)
-- ---------------------------------------------------------------------

-- A stepped parameter: a value box that opens a list of the plugin's own
-- choices. The list has to be discovered by sweeping the parameter (see
-- TS_CV_Panel.combo_steps), which the panel won't do while the transport is
-- rolling -- so when `opts.steps` isn't available this falls back to
-- clicking through the positions one at a time, which needs no sweep.
--
-- `step_norm` is one step in normalised units, from the panel's reading of
-- TrackFX_GetParameterStepSizes; nil falls back to a plain nudge.
-- opts.style "raised": the box drawn as a backlit button's cap (unlit),
-- standing off the plate; a button row's faced style (lens, window,
-- backlit) carried over to a dropdown counts as raised too. Else flat.
function W.combo_raised(style) return style == "raised" or W.FACED[style or ""] == true end

-- A dropdown. opts.w: its width (a wide one, two cells or more, has
-- arrows each side that step back and forward, and its name between them
-- opens the list). opts.list_step: the wheel and the arrows ask the caller
-- for the next or previous choice (act.step = -1 / 1) instead of moving
-- the value along its step grid -- for a list the caller reads when asked.
-- opts.current: the name it shows now, which picks the current one in the
-- list (for choices spread over runs of a knob, not single positions).
-- opts.ink: the colour its text shows in (the current choice's own, or the
-- control's); opts.ink_of(entry): a list entry's colour, or nil.
local combo_find = {}     -- a list's search box text, by its popup
local COMBO_ROWS = 48     -- rows shown before the list scrolls (as many as fit, below)
local COMBO_SEARCH = 12   -- more choices than this: a search box on top
function W.combo(ctx, id, label, value, formatted, step_norm, opts)
  opts = defaulted(plain(opts or {}), "combo")
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local cw, ch = opts.w or C.CELL_W, C.CELL_H
  -- short: half a cell tall, just the box (its name in the tooltip)
  if opts.short then ch = C.CELL_H * 0.5 end
  local wide = cw >= C.CELL_W * 2 - 1

  W.allow_overlap(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, cw, ch,
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local act = {
    right_click  = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right),
    -- The first click of the pair has already stepped the value by then;
    -- the caller overwrites it with the default, which is the answer
    -- either way.
    double_click = hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
  }

  local changed = false
  local st = (step_norm and step_norm > 0) and step_norm or nil
  local steps = opts.steps

  -- `wrap` on a click, clamp on the wheel. Clicking a stepped control is
  -- "give me the next one", and stopping dead at the last position makes
  -- the control look broken -- you can't get back without the wheel.
  -- Scrolling is a scrubbing gesture, where silently rolling over from the
  -- last position to the first is a nasty surprise.
  local function bump(dir, wrap)
    if st then
      -- snap to the step grid first, so repeated bumps can't drift
      local last = math.floor(1 / st + 0.5)
      local k = math.floor(value / st + 0.5) + dir
      if wrap then
        if k > last then k = 0 elseif k < 0 then k = last end
      end
      value = math.max(0, math.min(1, k * st))
    else
      value = math.max(0, math.min(1, value + dir * C.WHEEL_STEP))
    end
    changed = true
  end

  -- steps: a table is the list; nil means "scannable, not scanned yet";
  -- false means there will never be one, so clicking steps instead.
  local have = type(steps) == "table" and #steps > 1
  local pop  = id .. "_choices"

  if opts.open_now and have then ImGui.OpenPopup(ctx, pop) end

  local label_h = W.LABEL_H
  local bx1, by1 = x + 4, y + label_h + C.LABEL_GAP + C.S(1)
  local bx2, by2 = x + cw - 4, y + label_h + C.LABEL_GAP + C.S(1) + C.KNOB_D - C.S(8)
  if opts.short then by1, by2 = y + 2, y + ch - 2 end
  local cx = x + cw * 0.5
  -- a wide one's arrows: a box's height wide at each end
  local aw = wide and math.min(22, (by2 - by1) + 4) or 0
  local mx = ImGui.GetMousePos(ctx)
  local zone = (wide and hovered) and ((mx < bx1 + aw) and -1 or (mx > bx2 - aw) and 1 or 0) or 0

  local mods_now = ImGui.GetKeyMods(ctx)
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left)
     and ((mods_now & ImGui.Mod_Ctrl) ~= 0 or (mods_now & ImGui.Mod_Super) ~= 0) then
    -- Ctrl+click (Cmd on a Mac): a setting typed in, for the caller
    act.type_in, act.double_click = true, false
  elseif ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then
    if zone ~= 0 then
      -- an arrow: the previous or next choice, round from the end
      if opts.list_step then act.step, act.wrap = zone, true else bump(zone, true) end
    elseif have then
      ImGui.OpenPopup(ctx, pop)
    elseif steps == nil then
      act.want_steps = true          -- fetch it; the panel opens it next frame
    else
      local mods = ImGui.GetKeyMods(ctx)
      bump((mods & ImGui.Mod_Shift) ~= 0 and -1 or 1, true)
    end
  elseif hovered then
    local wheel = W.control_wheel(ctx)
    if wheel ~= 0 then
      if opts.list_step then act.step = wheel > 0 and 1 or -1 else bump(wheel > 0 and 1 or -1, false) end
      W.take_wheel()
    end
  end

  -- the list: as wide as the box at least, all of it where the screen
  -- has room (scrolling past COMBO_ROWS, or what fits), with a search box
  -- on top when it's long; the current one in view
  local list = steps or {}
  -- in folders (sv.folder): those at the top, then each folder as a
  -- submenu, in the order they're first met
  local folders, n_rows = nil, #list
  for _, sv in ipairs(list) do
    if sv.folder then
      folders = folders or { n = 0, at = {} }
      if not folders.at[sv.folder] then
        folders.n = folders.n + 1
        folders[folders.n], folders.at[sv.folder] = sv.folder, folders.n
      end
    end
  end
  if folders then
    n_rows = folders.n + 1
    for _, sv in ipairs(list) do if not sv.folder then n_rows = n_rows + 1 end end
  end
  local lh = ImGui.GetTextLineHeightWithSpacing(ctx)
  local pad_y = 8
  if ImGui.GetStyleVar then
    local ok, _, py = pcall(ImGui.GetStyleVar, ctx, ImGui.StyleVar_WindowPadding)
    if ok and py then pad_y = py end
  end
  local list_h = math.min(n_rows, COMBO_ROWS) * lh + 2 * pad_y + 2
    + ((#list > COMBO_SEARCH) and ImGui.GetFrameHeightWithSpacing(ctx) or 0)
  local vp = ImGui.GetMainViewport and ImGui.GetMainViewport(ctx)
  if vp then list_h = math.min(list_h, select(2, ImGui.Viewport_GetWorkSize(vp)) * 0.85) end
  ImGui.SetNextWindowSizeConstraints(ctx, bx2 - bx1, 0, math.max(bx2 - bx1, 520), list_h)
  if ImGui.BeginPopup(ctx, pop) then
    local appearing = ImGui.IsWindowAppearing(ctx)
    local q = ""
    if #list > COMBO_SEARCH then
      if appearing then combo_find[pop] = ""; ImGui.SetKeyboardFocusHere(ctx) end
      ImGui.SetNextItemWidth(ctx, -1)
      local fch, fv = ImGui.InputTextWithHint(ctx, "##find", "type to search\u{2026}", combo_find[pop] or "")
      if fch then combo_find[pop] = fv end
      q = U.trim(combo_find[pop] or ""):lower()
    end
    local first
    local function is_sel(sv)
      -- (a list read by name: the one with the name it shows now)
      if opts.current then return sv.text == opts.current end
      return (st and math.abs(sv.norm - value) < st * 0.5 or math.abs(sv.norm - value) < 1e-4) and true or false
    end
    local function item(i, sv)
      local sel = is_sel(sv)
      first = first or sv
      local ink = opts.ink_of and opts.ink_of(sv)
      if ink then ImGui.PushStyleColor(ctx, ImGui.Col_Text, ink) end
      if ImGui.Selectable(ctx, sv.text .. "##s" .. i, sel) then
        value, changed = sv.norm, true
      end
      if ink then ImGui.PopStyleColor(ctx) end
      if sel and appearing then ImGui.SetScrollHereY(ctx, 0.4) end
    end
    if folders and q == "" then
      local any_top = false
      for i, sv in ipairs(list) do
        if not sv.folder then item(i, sv); any_top = true end
      end
      if any_top then ImGui.Separator(ctx) end
      for fi = 1, folders.n do
        local f = folders[fi]
        -- the current choice's folder in the accent colour
        local here = false
        for _, sv in ipairs(list) do if sv.folder == f and is_sel(sv) then here = true break end end
        if here then ImGui.PushStyleColor(ctx, ImGui.Col_Text, C.COL.accent) end
        local open = ImGui.BeginMenu(ctx, f .. "##fold" .. fi)
        if here then ImGui.PopStyleColor(ctx) end
        if here and appearing then ImGui.SetScrollHereY(ctx, 0.4) end
        if open then
          for i, sv in ipairs(list) do
            if sv.folder == f then item(i, sv) end
          end
          ImGui.EndMenu(ctx)
        end
      end
    else
      for i, sv in ipairs(list) do
        if q == "" or sv.text:lower():find(q, 1, true) then item(i, sv) end
      end
    end
    -- Enter takes the first match
    if q ~= "" and first and not changed and (ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
                                             or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter)) then
      value, changed = first.norm, true
      ImGui.CloseCurrentPopup(ctx)
    end
    ImGui.EndPopup(ctx)
  end

  if not opts.short then centred_text(ctx, dl, cx, y, label or "", C.COL.label, cw - 2, true) end
  -- (opts.box: the box's own colour)
  local box = opts.box
  if W.combo_raised(opts.style) then
    -- raised: a backlit button's cap, unlit, standing off the plate
    local fill = box or C.COL.toggle_off
    W.hw_shadow_rect(dl, bx1, by1, bx2, by2, 3.0)
    ImGui.DrawList_AddRectFilled(dl, bx1, by1, bx2, by2,
      hovered and U.lighten(fill, 0.06) or fill, 3.0)
    vfill(dl, bx1 + 1, by1 + 1, bx2 - 1, by1 + (by2 - by1) * 0.5, 0xffffff12, 0xffffff00)
    ImGui.DrawList_AddRect(dl, bx1, by1, bx2, by2, 0x00000099, 3.0, 0, 1.0)
  else
    -- flat, so no shadow (Minimal: no outline either)
    local mini = opts.style == "minimal"
    ImGui.DrawList_AddRectFilled(dl, bx1, by1, bx2, by2,
      box and (hovered and U.lighten(box, 0.06) or box) or (hovered and C.COL.knob_body_hi or C.COL.knob_body),
      mini and 2.0 or 3.0)
    if not mini then
      ImGui.DrawList_AddRect(dl, bx1, by1, bx2, by2, C.COL.knob_ring, 3.0, 0, 1.0)
    end
  end

  local txt = formatted or ""
  -- (opts.small_text: its setting in the small type, Size<n>=small)
  if opts.small_text then W.push_small(ctx) end
  local tw, th = ImGui.CalcTextSize(ctx, txt)
  local inner = (bx2 - bx1) - 6 - aw * 2
  if tw > inner then
    local n = #txt
    while n > 1 do
      n = n - 1
      local t = txt:sub(1, n) .. "."
      tw = ImGui.CalcTextSize(ctx, t)
      if tw <= inner then txt = t break end
    end
  end
  -- The box is a knob-body fill on every faceplate, so its text and caret
  -- take the toggle's ink, which is made for that fill -- not the panel's
  -- value ink, which a light faceplate (aluminium, cream) turns dark.
  -- (on a box of its own colour: light or dark to read on it)
  local ink = opts.ink or (box and cap_ink(box)) or C.COL.toggle_text
  ImGui.DrawList_AddText(dl, cx - tw * 0.5, (by1 + by2) * 0.5 - th * 0.5, ink, txt)
  if opts.small_text then W.pop_small(ctx) end

  if wide then
    -- arrows each side: lit under the pointer
    local ay = (by1 + by2) * 0.5
    for _, d in ipairs({ -1, 1 }) do
      local ax = (d < 0) and (bx1 + aw * 0.5) or (bx2 - aw * 0.5)
      local c = (zone == d) and C.COL.icon_hot or U.with_alpha(ink, 0xa0)
      ImGui.DrawList_AddTriangleFilled(dl, ax - 2.5 * d, ay - 4, ax - 2.5 * d, ay + 4, ax + 2.5 * d, ay, c)
    end
  -- a caret on anything that opens a list, including one not yet fetched
  -- (not over a setting that fills a small box)
  elseif opts.small_text and tw > (bx2 - bx1) - 18 then
  elseif have or steps == nil then
    local ax, ay = bx2 - 5, (by1 + by2) * 0.5 + 1
    ImGui.DrawList_AddTriangleFilled(dl, ax - 3, ay - 2, ax + 1, ay - 2, ax - 1, ay + 2,
      hovered and C.COL.icon_hot or U.with_alpha(ink, 0xa0))
  end
  if opts.mod then W.mod_corner(dl, bx2, by1, 5, box or (W.combo_raised(opts.style) and C.COL.toggle_off or C.COL.knob_body)) end

  W.tip(ctx, id, opts.tooltip, hovered, ImGui.IsItemActive(ctx))
  return changed, value, act, pressed
end

-- A dropdown's box, small, for a Style menu: flat or raised.
function W.combo_swatch(dl, x1, y1, x2, y2, raised, minimal)
  if minimal then
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, C.COL.knob_body, 2.0)
  elseif raised then
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, C.COL.toggle_off, 2.5)
    vfill(dl, x1 + 1, y1 + 1, x2 - 1, y1 + (y2 - y1) * 0.5, 0xffffff12, 0xffffff00)
    ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, 0x00000099, 2.5, 0, 1.0)
    ImGui.DrawList_AddLine(dl, x1 + 2, y2 + 1, x2, y2 + 1, 0x00000060, 1.5)
  else
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, C.COL.knob_body, 2.5)
    ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, C.COL.knob_ring, 2.5, 0, 1.0)
  end
  local ax, ay = x2 - 5, (y1 + y2) * 0.5 + 1
  ImGui.DrawList_AddTriangleFilled(dl, ax - 3, ay - 2, ax + 1, ay - 2, ax - 1, ay + 2, U.with_alpha(C.COL.toggle_text, 0xa0))
end

-- ---------------------------------------------------------------------
-- blank cell (deliberate gap in a layout)
-- ---------------------------------------------------------------------

function W.blank(ctx, id, w, h)
  W.allow_overlap(ctx)
  ImGui.InvisibleButton(ctx, id, w or C.CELL_W, h or C.CELL_H,
    ImGui.ButtonFlags_MouseButtonRight)
  return false, 0, { right_click = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) }, false
end

-- ---------------------------------------------------------------------
-- fader and level meter
-- ---------------------------------------------------------------------

-- Faders that are mid-drag, keyed by id: false while the press has not
-- moved, true once it has. Only used to tell a click from a drag.
local fader_moved = {}

local FADER_CAP = { console = 28, rail = 34, slim = 9, dot = 12, ball = 12 }

-- The Ball fader's slot: sunk into the panel, lit from the top left (its
-- upper or left wall in shadow, the other catching the light).
function W.ball_groove(dl, x0, y0, x1, y1, across)
  local S = (C.SHADOW or 100) / 100
  local L = (C.LIGHT or 100) / 100
  ImGui.DrawList_AddRectFilled(dl, x0, y0, x1, y1, U.darken(C.COL.knob_track, 0.45), 2.0)
  local sh = U.with_alpha(0x000000ff, math.floor(math.min(255, 0x80 * S)))
  local hi = U.with_alpha(0xffffffff, math.floor(math.min(255, 0x1c * L)))
  if across then
    ImGui.DrawList_AddLine(dl, x0 + 1, y0 + 0.5, x1 - 1, y0 + 0.5, sh, 1.0)
    ImGui.DrawList_AddLine(dl, x0 + 1, y1 - 0.5, x1 - 1, y1 - 0.5, hi, 1.0)
  else
    ImGui.DrawList_AddLine(dl, x0 + 0.5, y0 + 1, x0 + 0.5, y1 - 1, sh, 1.0)
    ImGui.DrawList_AddLine(dl, x1 - 0.5, y0 + 1, x1 - 0.5, y1 - 1, hi, 1.0)
  end
end

-- The Ball fader's cap: shaded from a darker edge to a lighter top left,
-- a faint highlight, and a soft shadow down and to the right.
function W.ball_cap(dl, x, y, r, col, lit)
  local S = (C.SHADOW or 100) / 100
  local L = (C.LIGHT or 100) / 100
  if lit then col = U.lighten(col, 0.12) end
  ImGui.DrawList_AddCircleFilled(dl, x + 0.9, y + 1.4, r + 0.6,
    U.with_alpha(0x000000ff, math.floor(math.min(255, 0x38 * S))), 20)
  ImGui.DrawList_AddCircleFilled(dl, x + 0.5, y + 0.9, r,
    U.with_alpha(0x000000ff, math.floor(math.min(255, 0x48 * S))), 20)
  local n = 8
  for i = 0, n do
    local t = i / n
    local c = (t < 0.6) and U.darken(col, 0.3 * (1 - t / 0.6))
              or U.lighten(col, 0.14 * L * (t - 0.6) / 0.4)
    ImGui.DrawList_AddCircleFilled(dl, x - r * 0.3 * t, y - r * 0.36 * t, r * (1 - 0.62 * t), c, 20)
  end
  ImGui.DrawList_AddCircleFilled(dl, x - r * 0.36, y - r * 0.42, r * 0.17,
    U.with_alpha(0xffffffff, math.floor(math.min(255, 0x40 * L))), 12)
end
local grad_ok = true
local function vgrad(dl, x0, y0, x1, y1, top, bot)
  if y1 - y0 < 0.5 then return end
  if grad_ok and type(ImGui.DrawList_AddRectFilledMultiColor) == "function" then
    if pcall(ImGui.DrawList_AddRectFilledMultiColor, dl, x0, y0, x1, y1, top, top, bot, bot) then
      return
    end
    grad_ok = false
  end
  ImGui.DrawList_AddRectFilled(dl, x0, y0, x1, y1, bot)
end
local function hgrad(dl, x0, y0, x1, y1, left, right)
  if x1 - x0 < 0.5 then return end
  if grad_ok and type(ImGui.DrawList_AddRectFilledMultiColor) == "function" then
    if pcall(ImGui.DrawList_AddRectFilledMultiColor, dl, x0, y0, x1, y1, left, right, right, left) then
      return
    end
    grad_ok = false
  end
end
W.vgrad = vgrad
-- four corners' colours: top left, top right, bottom right, bottom left
function W.grad4(dl, x0, y0, x1, y1, tl, tr, br, bl)
  if x1 - x0 < 0.5 or y1 - y0 < 0.5 then return end
  if grad_ok and type(ImGui.DrawList_AddRectFilledMultiColor) == "function" then
    if pcall(ImGui.DrawList_AddRectFilledMultiColor, dl, x0, y0, x1, y1, tl, tr, br, bl) then return end
    grad_ok = false
  end
end
-- A rectangle with its own colour at each corner: upper-left, upper-right,
-- lower-right, lower-left. Nothing on an older ReaImGui.
function W.hgrad4(dl, x0, y0, x1, y1, ul, ur, br, bl)
  if x1 - x0 < 0.5 or not grad_ok or type(ImGui.DrawList_AddRectFilledMultiColor) ~= "function" then return end
  if not pcall(ImGui.DrawList_AddRectFilledMultiColor, dl, x0, y0, x1, y1, ul, ur, br, bl) then
    grad_ok = false
  end
end

-- A vertical fader. `value` is 0..1 in REAPER's own fader taper, which the
-- caller converts to and from a volume -- the taper is not linear in dB
-- and reproducing it here by hand would put this fader subtly out of step
-- with every other one in the program.
-- `unity` is the 0..1 position of the detent mark, or nil for none.
-- Returns changed, value, act -- act.double_click meaning "put it back
-- where it started", which for a fader is unity.
-- `look` (optional) is a panel fader's hardware style: { style, cap } --
-- "flat" (the default), "console" or "rail", and a cap colour or nil for
-- the style's usual one. The channel strip's own fader passes none.
function W.fader(ctx, id, x, y, w, h, value, label, unity, ghost, look)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, id, w, h,
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local active  = ImGui.IsItemActive(ctx)
  local act = {
    right_click  = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right),
    double_click = hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
  }
  if ImGui.IsItemActivated(ctx) then fader_moved[id] = false end
  local typing = type_press(ctx, id, act, active)

  local changed = false
  if active and not typing and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    local _, dy = ImGui.GetMouseDelta(ctx)
    if dy ~= 0 then
      local mods = ImGui.GetKeyMods(ctx)
      local sens = 1 / math.max(1, h)
      if (mods & ImGui.Mod_Shift) ~= 0 then sens = sens * C.FINE_MULT end
      value = math.max(0, math.min(1, value - dy * sens))
      changed = true
      fader_moved[id] = true
    end
    ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeNS)
  elseif hovered then
    local wheel = W.control_wheel(ctx)
    if wheel ~= 0 then
      local mods = ImGui.GetKeyMods(ctx)
      local stp = 0.01 * ((mods & ImGui.Mod_Shift) ~= 0 and C.FINE_MULT or 1)
      value = math.max(0, math.min(1, value + wheel * stp))
      changed = true
      W.take_wheel()
    end
  end

  -- A press that was let go without ever moving. Reported on RELEASE,
  -- which is the whole point: the ghost fader on a collapsed strip lies
  -- over the meter, where a plain click is meant to pick the track --
  -- and selecting on mouse-DOWN would throw a gang away the instant you
  -- reached for the fader. So the fader keeps the press, and only hands
  -- back a click once it knows the press was not a drag.
  if ImGui.IsItemDeactivated(ctx) then
    act.click = (fader_moved[id] == false)
    fader_moved[id] = nil
  end

  local cx = x + w * 0.5
  local style = look and C.FADER_STYLE[look.style or ""] and look.style or "flat"
  local cap_h = FADER_CAP[style] or C.FADER_CAP_H
  local trav  = h - 8 - cap_h
  -- where it is, for whoever draws beside it (a macro's range): the cap's
  -- centre at 0 (p0) and at 1 (p1)
  W.last_fader = { v = true, x0 = x, x1 = x + w, y0 = y, y1 = y + h,
                   p0 = y + 4 + cap_h * 0.5 + trav, p1 = y + 4 + cap_h * 0.5 }

  -- A GHOST fader is drawn over something else -- the meter on a
  -- collapsed strip -- so it gets no slot of its own and a cap you can
  -- see through: it has to be grabbable without hiding what it sits on.
  local slim = (style == "slim")
  if not ghost and style == "ball" then
    W.ball_groove(dl, cx - 2, y + 4, cx + 2, y + h - 4)
  elseif not ghost then
    local gw = (slim or style == "dot") and 1 or 2
    ImGui.DrawList_AddRectFilled(dl, cx - gw, y + 4, cx + gw, y + h - 4,
      C.COL.knob_track, 2.0)
  end

  -- Unity. Ticks either side of the slot rather than a line across it:
  -- the cap sits ON unity most of the time, and a mark it covers is no
  -- mark at all.
  if unity then
    local uy = y + 4 + cap_h * 0.5 + trav * (1 - math.max(0, math.min(1, unity)))
    ImGui.DrawList_AddLine(dl, x, uy, cx - 3, uy, C.COL.header_dim, 1.0)
    ImGui.DrawList_AddLine(dl, cx + 3, uy, x + w, uy, C.COL.header_dim, 1.0)
  end

  -- A styled fader gets a scale either side of its slot, like hardware
  -- (not a ghost one: it lies over a meter, which has its own).
  if look and not ghost and not slim and style ~= "dot" and style ~= "ball" then
    for i = 0, 10 do
      local ty = math.floor(y + 4 + cap_h * 0.5 + trav * i / 10) + 0.5
      ImGui.DrawList_AddLine(dl, x, ty, x + 4, ty, C.COL.knob_ring, 1.0)
      ImGui.DrawList_AddLine(dl, x + w - 4, ty, x + w, ty, C.COL.knob_ring, 1.0)
    end
  end

  -- cap
  local cy   = y + 4 + trav * (1 - math.max(0, math.min(1, value)))
  local lit  = (hovered or active)

  if style == "dot" or style == "ball" then
    -- a dot on the line (a ball in its slot), the line filled up to it
    -- (out from unity when it has one) in the cap's colour
    local col = (look and look.cap) or C.COL.accent
    local dy_ = cy + cap_h * 0.5
    local from = unity and (y + 4 + cap_h * 0.5 + trav * (1 - math.max(0, math.min(1, unity))))
                 or (y + h - 4)
    ImGui.DrawList_AddRectFilled(dl, cx - 1, math.min(from, dy_), cx + 1, math.max(from, dy_),
      ghost and U.with_alpha(col, 0x99) or col)
    if style == "ball" then
      W.ball_cap(dl, cx, dy_, math.min(w * 0.5 - 1, 5.5), col, lit)
    else
      local rd = math.min(w * 0.5 - 1, lit and 6 or 5)
      ImGui.DrawList_AddCircleFilled(dl, cx, dy_, rd, lit and U.lighten(col, 0.18) or col, 16)
    end
    W.tip(ctx, id, label, hovered, active)
    return changed, value, act
  end

  if slim then
    -- a thin groove filled up to the cap -- out from unity when it has
    -- one -- in the cap's colour, and a small cap with a line across
    local fill = (look and look.cap) or C.COL.accent
    local from = unity and (y + 4 + cap_h * 0.5 + trav * (1 - math.max(0, math.min(1, unity))))
                 or (y + h - 4)
    local to = cy + cap_h * 0.5
    ImGui.DrawList_AddRectFilled(dl, cx - 1.5, math.min(from, to), cx + 1.5, math.max(from, to), fill)
    local face = (look and look.cap) or C.COL.fader_cap
    if lit then face = U.lighten(face, 0.18) end
    if not ghost then W.hw_shadow_rect(dl, x, cy, x + w, cy + cap_h, 2.0) end
    ImGui.DrawList_AddRectFilled(dl, x, cy, x + w, cy + cap_h, face, 2.0)
    ImGui.DrawList_AddRect(dl, x, cy, x + w, cy + cap_h,
      lit and C.COL.knob_pointer or C.COL.knob_ring, 2.0, 0, 1.0)
    ImGui.DrawList_AddLine(dl, x + 2, cy + cap_h * 0.5, x + w - 2, cy + cap_h * 0.5,
      U.is_light(face) and 0x1d1e20ff or 0xf0f0eeff, 1.0)
    W.tip(ctx, id, label, hovered, active)
    return changed, value, act
  end

  if style == "console" then
    -- A dark moulded cap: lit from above, ridged for the fingers, with a
    -- coloured line across its middle.
    local ins = (look and look.cap) or C.CAP[C.FADER_STYLE.console.cap].col
    if not ghost then W.hw_shadow_rect(dl, x, cy, x + w, cy + cap_h, 3.0) end
    ImGui.DrawList_AddRectFilled(dl, x, cy, x + w, cy + cap_h, 0x2a2d31ff, 3.0)
    vgrad(dl, x + 1, cy + 1, x + w - 1, cy + cap_h * 0.5, 0x4c5056ff, 0x2a2d31ff)
    vgrad(dl, x + 1, cy + cap_h * 0.5, x + w - 1, cy + cap_h - 1, 0x2a2d31ff, 0x1a1c1fff)
    for _, f in ipairs({ -0.38, -0.26, 0.26, 0.38 }) do
      local ry = math.floor(cy + cap_h * (0.5 + f)) + 0.5
      ImGui.DrawList_AddLine(dl, x + 4, ry, x + w - 4, ry, 0x61656cff, 1.0)
    end
    ImGui.DrawList_AddRectFilled(dl, x, cy + cap_h * 0.5 - 1.5, x + w, cy + cap_h * 0.5 + 1.5, ins)
    ImGui.DrawList_AddRect(dl, x, cy, x + w, cy + cap_h,
      lit and C.COL.knob_pointer or 0x0b0c0dff, 3.0, 0, 1.0)
    W.tip(ctx, id, label, hovered, active)
    return changed, value, act
  elseif style == "rail" then
    -- A tall coloured cap, narrower than the slot's surround, rounded
    -- like a cylinder by a light left edge and a dark right one.
    local col = (look and look.cap) or C.CAP[C.FADER_STYLE.rail.cap].col
    local x0, x1 = x + 3, x + w - 3
    local mid = (x0 + x1) * 0.5
    if not ghost then W.hw_shadow_rect(dl, x0, cy, x1, cy + cap_h, 4.0) end
    ImGui.DrawList_AddRectFilled(dl, x0, cy, x1, cy + cap_h, col, 4.0)
    hgrad(dl, x0 + 1, cy + 2, mid, cy + cap_h - 2, 0xffffff4d, 0xffffff00)
    hgrad(dl, mid, cy + 2, x1 - 1, cy + cap_h - 2, 0x00000000, 0x0000004d)
    ImGui.DrawList_AddRectFilled(dl, x0, cy + cap_h * 0.5 - 1, x1, cy + cap_h * 0.5 + 1,
      U.is_light(col) and 0x1d1e20ff or 0xf0f0eeff)
    ImGui.DrawList_AddRect(dl, x0, cy, x1, cy + cap_h,
      lit and C.COL.knob_pointer or 0x0000008c, 4.0, 0, 1.0)
    W.tip(ctx, id, label, hovered, active)
    return changed, value, act
  end

  local face
  if look and look.cap then face = lit and U.lighten(look.cap, 0.18) or look.cap
  else face = lit and C.COL.knob_pointer or C.COL.fader_cap end
  -- A ghost cap is see-through enough to read the meter behind it, but
  -- plainly there at rest: a fader that only shows itself on hover reads
  -- as disabled.
  local a    = ghost and (lit and 0xf0 or 0xc8) or 0xff
  if not ghost then W.hw_shadow_rect(dl, x, cy, x + w, cy + cap_h, 2.5) end
  ImGui.DrawList_AddRectFilled(dl, x, cy, x + w, cy + cap_h,
    U.with_alpha(face, a), 2.5)
  ImGui.DrawList_AddRect(dl, x, cy, x + w, cy + cap_h,
    U.with_alpha(C.COL.knob_ring, ghost and 0xcc or 0xff), 2.5, 0, 1.0)
  ImGui.DrawList_AddLine(dl, x + 2, cy + cap_h * 0.5, x + w - 2, cy + cap_h * 0.5,
    U.with_alpha(C.COL.knob_body, a), 1.5)

  W.tip(ctx, id, label, hovered, active)
  return changed, value, act
end

-- A horizontal fader for a plugin parameter: the same caps and drag as
-- W.fader on its side, left the bottom. `look` = { style, cap } as there.
-- Returns changed, value, act.
function W.hfader(ctx, id, x, y, w, h, value, label, unity, look)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, id, math.max(1, w), math.max(1, h),
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local active  = ImGui.IsItemActive(ctx)
  local act = {
    right_click  = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right),
    double_click = hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
  }
  local style = look and C.FADER_STYLE[look.style or ""] and look.style or "flat"
  local slim = style == "slim"
  local cap_w = FADER_CAP[style] or C.FADER_CAP_H
  local trav = w - 8 - cap_w
  W.last_fader = { v = false, x0 = x, x1 = x + w, y0 = y, y1 = y + h,
                   p0 = x + 4 + cap_w * 0.5, p1 = x + 4 + cap_w * 0.5 + trav }

  local typing = type_press(ctx, id, act, active)
  local changed = false
  if active and not typing and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    local dx = ImGui.GetMouseDelta(ctx)
    if dx ~= 0 then
      local mods = ImGui.GetKeyMods(ctx)
      local sens = 1 / math.max(1, trav)
      if (mods & ImGui.Mod_Shift) ~= 0 then sens = sens * C.FINE_MULT end
      value = math.max(0, math.min(1, value + dx * sens))
      changed = true
    end
    ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeEW)
  elseif hovered then
    local wheel = W.control_wheel(ctx)
    if wheel ~= 0 then
      local mods = ImGui.GetKeyMods(ctx)
      local stp = 0.01 * ((mods & ImGui.Mod_Shift) ~= 0 and C.FINE_MULT or 1)
      value = math.max(0, math.min(1, value + wheel * stp))
      changed = true
      W.take_wheel()
    end
  end

  local cy = y + h * 0.5
  if style == "ball" then
    W.ball_groove(dl, x + 4, cy - 2, x + w - 4, cy + 2, true)
  else
    local gh = (slim or style == "dot") and 1 or 2
    ImGui.DrawList_AddRectFilled(dl, x + 4, cy - gh, x + w - 4, cy + gh, C.COL.knob_track, 2.0)
  end
  local function at(v) return x + 4 + cap_w * 0.5 + trav * math.max(0, math.min(1, v)) end
  if unity then
    local ux = at(unity)
    ImGui.DrawList_AddLine(dl, ux, y, ux, cy - 3, C.COL.header_dim, 1.0)
    ImGui.DrawList_AddLine(dl, ux, cy + 3, ux, y + h, C.COL.header_dim, 1.0)
  end
  local cx = x + 4 + trav * math.max(0, math.min(1, value))
  local lit = hovered or active
  if style == "dot" or style == "ball" then
    local col = (look and look.cap) or C.COL.accent
    local dx_ = cx + cap_w * 0.5
    local from = unity and at(unity) or (x + 4)
    ImGui.DrawList_AddRectFilled(dl, math.min(from, dx_), cy - 1, math.max(from, dx_), cy + 1, col)
    if style == "ball" then
      W.ball_cap(dl, dx_, cy, math.min(h * 0.5 - 1, 5.5), col, lit)
    else
      ImGui.DrawList_AddCircleFilled(dl, dx_, cy, math.min(h * 0.5 - 1, lit and 6 or 5),
        lit and U.lighten(col, 0.18) or col, 16)
    end
    W.tip(ctx, id, label, hovered, active)
    return changed, value, act
  end
  local ch = math.min(h - 2, slim and 16 or 26)
  local y0, y1 = cy - ch * 0.5, cy + ch * 0.5
  if slim then
    local fill = (look and look.cap) or C.COL.accent
    local from = unity and at(unity) or (x + 4)
    local to = cx + cap_w * 0.5
    ImGui.DrawList_AddRectFilled(dl, math.min(from, to), cy - 1.5, math.max(from, to), cy + 1.5, fill)
  end
  local face, line
  if style == "console" then
    face = 0x2a2d31ff
    line = (look and look.cap) or C.CAP[C.FADER_STYLE.console.cap].col
  elseif style == "rail" then
    face = (look and look.cap) or C.CAP[C.FADER_STYLE.rail.cap].col
    line = U.is_light(face) and 0x1d1e20ff or 0xf0f0eeff
  else
    face = (look and look.cap) or C.COL.fader_cap
    line = slim and (U.is_light(face) and 0x1d1e20ff or 0xf0f0eeff) or C.COL.knob_body
  end
  if lit and style ~= "console" then face = U.lighten(face, 0.18) end
  W.hw_shadow_rect(dl, cx, y0, cx + cap_w, y1, 2.5)
  ImGui.DrawList_AddRectFilled(dl, cx, y0, cx + cap_w, y1, face, 2.5)
  if style == "console" then
    hgrad(dl, cx + 1, y0 + 1, cx + cap_w * 0.5, y1 - 1, 0x4c5056ff, 0x2a2d31ff)
    hgrad(dl, cx + cap_w * 0.5, y0 + 1, cx + cap_w - 1, y1 - 1, 0x2a2d31ff, 0x1a1c1fff)
    ImGui.DrawList_AddRectFilled(dl, cx + cap_w * 0.5 - 1.5, y0, cx + cap_w * 0.5 + 1.5, y1, line)
  else
    ImGui.DrawList_AddLine(dl, cx + cap_w * 0.5, y0 + 2, cx + cap_w * 0.5, y1 - 2, line, slim and 1.0 or 1.5)
  end
  ImGui.DrawList_AddRect(dl, cx, y0, cx + cap_w, y1,
    lit and C.COL.knob_pointer or C.COL.knob_ring, 2.5, 0, 1.0)
  W.tip(ctx, id, label, hovered, active)
  return changed, value, act
end

-- A plugin parameter as a fader placed among the controls (TS_CV_Panel's
-- "block" and "band" faders): its name over it, its value under it, in
-- the cell (x, y, w, h) the layout gave it. `o` = { dir = "h" or nil,
-- thin, unity, look, tip, mod (the surface for the modulation mark, or
-- nil for none) }. Returns changed, value, act.
-- A fader of pictures (a control's Image, TS_CV_Mappings img_of): kind
-- "cap", its cap (im.file) travelling the place less its own length over
-- its slot (im.file2: stretched along the place, or with im.keep in its
-- own proportions, centred); else a filmstrip, one frame per position.
-- `dir` "h" runs across. The whole of x, y, w, h is its place; its name
-- and value are in `tip`. Returns changed, value, act as W.fader.
function W.picture_fader(ctx, id, x, y, w, h, value, im, dir, tip)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, id, math.max(1, w), math.max(1, h),
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hovered = ImGui.IsItemHovered(ctx)
  local active  = ImGui.IsItemActive(ctx)
  local act = {
    right_click  = ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right),
    double_click = hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
  }
  local typing = type_press(ctx, id, act, active)
  local across = dir == "h"
  local changed = false
  if active and not typing and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    local dx, dy = ImGui.GetMouseDelta(ctx)
    local d = across and dx or -dy
    if d ~= 0 then
      local sens = 1 / math.max(1, (across and w or h) * (im.travel or 1))
      if (ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0 then sens = sens * C.FINE_MULT end
      value = math.max(0, math.min(1, value + d * sens))
      changed = true
    end
    ImGui.SetMouseCursor(ctx, across and ImGui.MouseCursor_ResizeEW or ImGui.MouseCursor_ResizeNS)
  elseif hovered then
    local wheel = W.control_wheel(ctx)
    if wheel ~= 0 then
      local stp = 0.01 * (((ImGui.GetKeyMods(ctx) & ImGui.Mod_Shift) ~= 0) and C.FINE_MULT or 1)
      value = math.max(0, math.min(1, value + wheel * stp))
      changed = true
      W.take_wheel()
    end
  end
  local tint = hovered and 0xffffffff or 0xf2f2f2ff
  local v = math.max(0, math.min(1, value))
  if im.kind == "cap" then
    -- the slot
    local slot, sw, sh
    if im.file2 then slot, sw, sh = W.picture(ctx, im, im.file2) end
    if slot and sw and sh then
      if im.keep or type(slot) == "table" then
        W.draw_frame(dl, slot, sw, sh, { frames = 1 }, 0, x, y, x + w, y + h)
      else
        ImGui.DrawList_AddImage(dl, slot, x, y, x + w, y + h)
      end
    else
      local cx, cy = x + w * 0.5, y + h * 0.5
      if across then ImGui.DrawList_AddRectFilled(dl, x + 2, cy - 1.5, x + w - 2, cy + 1.5, C.COL.knob_ring, 1)
      else ImGui.DrawList_AddRectFilled(dl, cx - 1.5, y + 2, cx + 1.5, y + h - 2, C.COL.knob_ring, 1) end
    end
    -- the cap, its own proportions, across the place's width (height
    -- across), Size larger or smaller
    local img, iw, ih = W.picture(ctx, { frames = 1, dir = "down" }, im.file)
    if img and iw and ih and iw > 0 and ih > 0 then
      local grow = 1 + 0.18 * (im.size or 0)
      local cw, ch, cx0, cy0
      if across then
        ch = h * grow; cw = ch * iw / ih
        cx0 = x + (w - cw) * v; cy0 = y + (h - ch) * 0.5
      else
        cw = w * grow; ch = cw * ih / iw
        cx0 = x + (w - cw) * 0.5; cy0 = y + (h - ch) * (1 - v)
      end
      local one = { frames = 1, shadow = im.shadow }
      W.picture_shadow(one, math.min(cw, ch) * 0.5, function(ddx, ddy, g, col)
        W.draw_frame(dl, img, iw, ih, { frames = 1 }, 0, cx0 + ddx - g, cy0 + ddy - g, cx0 + cw + ddx + g, cy0 + ch + ddy + g, col)
      end)
      W.draw_frame(dl, img, iw, ih, { frames = 1 }, 0, cx0, cy0, cx0 + cw, cy0 + ch, tint)
    end
  else
    local img, iw, ih = W.picture(ctx, im)
    if img then
      local n = math.max(1, im.frames or 1)
      local k = math.floor(v * (n - 1) + 0.5)
      if im.hi then k = n - 1 - k end
      W.draw_frame(dl, img, iw, ih, im, k, x, y, x + w, y + h, tint)
    end
  end
  W.tip(ctx, id, tip, hovered, active)
  return changed, value, act
end

function W.param_fader(ctx, id, x, y, w, h, value, label, shown, o)
  o = plain(o)
  -- no style of its own: Options' default fader
  if C.DEF.fader and not (o.look and o.look.style) then
    local c = {}
    for k, v in pairs(o) do c[k] = v end
    c.look = { style = C.DEF.fader,
               cap = (o.look and o.look.cap) or (C.DEF.fader_cap and W.cap_col(C.DEF.fader_cap)) }
    o = c
  end
  local dl = ImGui.GetWindowDrawList(ctx)
  local changed, act
  if o.dir == "h" then
    if o.thin then
      -- half a row: the name left and the value right, over the track
      W.push_small(ctx)
      local vw = ImGui.CalcTextSize(ctx, shown or "")
      local nm = label or ""
      local room = w - vw - 10
      if ImGui.CalcTextSize(ctx, nm) > room then
        nm = U.abbreviate(nm, function(t) return ImGui.CalcTextSize(ctx, t) <= room end)
      end
      ImGui.DrawList_AddText(dl, x + 3, y + 1, C.COL.label, nm)
      if C.SHOW_VALUES then ImGui.DrawList_AddText(dl, x + w - 3 - vw, y + 1, C.COL.value, shown or "") end
      W.pop_small(ctx)
      changed, value, act = W.hfader(ctx, id, x, y + 12, w, h - 12, value, o.tip, o.unity, o.look)
    else
      centred_text(ctx, dl, x + w * 0.5, y, label or "", C.COL.label, w - 4, true)
      local bot = C.SHOW_VALUES and 14 or 2
      changed, value, act = W.hfader(ctx, id, x, y + W.LABEL_H + 2, w, h - W.LABEL_H - 2 - bot,
                                     value, o.tip, o.unity, o.look)
      if C.SHOW_VALUES then
        W.push_small(ctx)
        centred_text(ctx, dl, x + w * 0.5, y + h - 13, shown or "", C.COL.value, w - 2)
        W.pop_small(ctx)
      end
    end
  else
    -- vertical: a half-width one names itself in the small type
    if o.thin then W.push_small(ctx) end
    centred_text(ctx, dl, x + w * 0.5, y, label or "", C.COL.label, w - 1, true)
    if o.thin then W.pop_small(ctx) end
    local fw = o.thin and 14 or C.FADER_W
    local top, bot = y + W.LABEL_H + 3, y + h - (C.SHOW_VALUES and 14 or 2)
    changed, value, act = W.fader(ctx, id, x + (w - fw) * 0.5, top, fw, bot - top,
                                  value, o.tip, o.unity, false, o.look)
    if C.SHOW_VALUES then
      W.push_small(ctx)
      centred_text(ctx, dl, x + w * 0.5, y + h - 13, shown or "", C.COL.value, w - 1)
      W.pop_small(ctx)
    end
  end
  if o.mod then W.mod_corner(dl, x + w, y, 6, o.mod) end
  return changed, value, act
end

-- Peak hold for level meters, in dB. Separate store from the gain-reduction
-- one: these fall from a different direction and at a different rate.
local levels = {}
function W.clear_levels() levels = {} end

function W.level_peak(key, db, now)
  local p = levels[key]
  if not p then p = { v = -150, t = now }; levels[key] = p end
  if db >= p.v then
    p.v, p.t = db, now
  elseif now - p.t > C.LEVEL_HOLD then
    p.v = math.max(db, p.v - C.LEVEL_FALL * (now - p.t - C.LEVEL_HOLD))
    p.t = now - C.LEVEL_HOLD
  end
  return p.v
end

-- An RMS reading, kept beside the peak one.
--
-- REAPER exposes no sample-level RMS -- Track_GetPeakInfo is a peak and
-- nothing else -- so this is the RMS of the per-frame PEAK envelope,
-- integrated over RMS_WINDOW. That makes it a fast VU rather than a true
-- programme RMS: it sits a few dB under one on dense material and tracks
-- it closely on sparse. Worth knowing before you mix to it.
local rmss = {}
function W.clear_rms() rmss = {} end

function W.level_rms(key, db, now)
  local v = U.db2val(db)                     -- back to linear to square it
  local p = rmss[key]
  if not p then p = { sq = v * v, t = now }; rmss[key] = p end
  local dt = math.max(0, now - p.t)
  p.t = now
  -- One-pole towards the new square. At dt >= the window the old value is
  -- gone entirely, which is what makes a stalled transport settle rather
  -- than freeze mid-decay.
  local a = (C.RMS_WINDOW > 0) and math.min(1, dt / C.RMS_WINDOW) or 1
  p.sq = p.sq + (v * v - p.sq) * a
  return U.val2db(math.sqrt(p.sq))
end

-- dB to a 0..1 height on the meter scale.
function W.level_frac(db)
  if db <= C.METER_FLOOR then return 0 end
  if db >= 0 then return 1 end
  return 1 - (db / C.METER_FLOOR)
end

-- The ink for one mark of the dB ladder, given the level of the bar it
-- is about to be drawn on: dark over a lit bar, light over an unlit one.
-- A file local rather than a closure inside the meter -- thirty strips
-- at sixty frames a second is not the place to allocate one per frame.
local function scale_ink(db, mark)
  return (db >= mark) and C.COL.meter_ink_lit or C.COL.meter_ink
end

-- `chans` is a list of dB values, one per channel, drawn side by side.
-- `rms_db` draws a second, inset bar inside each channel; `opts_scale`
-- puts a labelled ladder down the RIGHT of the meter, which is where a
-- console puts it and where it doesn't sit between you and the bars.
function W.level_meter(ctx, dl, x, y, w, h, chans, peak_db, opts_scale, rms_db)
  -- (a thin one, under 7 px, has no frame: its slot, and the bar the
  -- whole width of it)
  local thin = w < 7
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, C.COL.meter_slot, thin and 1.0 or 2.0)
  if not thin then ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, C.COL.meter_frame, 2.0, 0, 1.0) end

  -- The ladder is printed OVER the bars, the way REAPER's own meters
  -- do it, so the bars get the whole width instead of giving a third
  -- of it to a gutter of numbers. One fixed ink would be unreadable
  -- the moment there is signal, but each figure knows whether the bar
  -- behind it is lit at that level, so it can take a dark ink over a
  -- lit bar and a light one over an unlit one, and be readable either
  -- way. See below.
  --
  -- C.METER_SCALE_OVER false puts the gutter back.
  local gut = 0
  if opts_scale and not C.METER_SCALE_OVER then
    for _, mark in ipairs(C.METER_MARKS) do
      -- Bound to a name, NOT splatted into math.max: ReaImGui hands
      -- optional parameters back as extra return values, so
      -- CalcTextSize(ctx, s) returns w, h, nil, nil -- and the last
      -- argument position passes all of them on.
      local lw = ImGui.CalcTextSize(ctx, tostring(mark))
      if lw > gut then gut = lw end
    end
    gut = math.min(gut + 5, w * 0.5)
  end

  local ins = thin and 0 or 1.5
  local bar_l, bar_r = x + ins, x + w - ins - gut
  local n  = math.max(1, #chans)
  local bw = (bar_r - bar_l - (n - 1)) / n
  -- The RMS hairline's width, worked out once: the bars draw it and the
  -- peak-hold lines stop short of it, and those two had better agree
  -- about how wide it is.
  -- Whole pixels, and never wider than the bar it sits on: a thin bar at
  -- a small Overall size has a strip of a pixel.
  local rms_w = math.max(1, math.min(C.RMS_STRIP_W, math.floor(bw * 0.4 + 0.5)))
  for i = 1, n do
    local db = chans[i] or -150
    local f  = W.level_frac(db)
    local bx = bar_l + (i - 1) * (bw + 1)
    local top = y + 2 + (h - 4) * (1 - f)
    if f > 0 then
      ImGui.DrawList_AddRectFilled(dl, bx, top, bx + bw, y + h - 2,
        W.level_bar_colour(db), 1.0)
    end
    -- RMS: a narrow strip down the OUTER edge of each channel's bar --
    -- left of the left bar, right of the right one. Peak stays the wide
    -- bar and the thing you read first; the RMS sits beside it without
    -- ever being mistaken for a channel of its own.
    --
    -- A FIXED few pixels, not a fraction of the bar width: a proportional
    -- strip widens along with the bar and stops reading as a hairline
    -- once the bar itself is wide, which defeats the point of it.
    local rdb = rms_db
    if type(rdb) == "table" then rdb = rdb[i] end
    if rdb then
      local rf = W.level_frac(rdb)
      if rf > 0 then
        local rw = rms_w
        local rl = (i == n and n > 1) and (bx + bw - rw) or bx
        local rtop = y + 2 + (h - 4) * (1 - rf)
        ImGui.DrawList_AddRectFilled(dl, rl, rtop, rl + rw, y + h - 2,
          C.COL.level_rms, 1.0)
      end
    end
  end

  if opts_scale and C.METER_SCALE_OVER then
    -- Over the bars: the figure in the middle, a dash reaching in from
    -- each edge. Centring it is what makes it read as a scale rather
    -- than as a column of numbers stuck down one side, and the dashes
    -- carry the eye out to the bars the figure belongs to.
    --
    -- Ink switching: every mark asks whether the bar behind it is lit at
    -- its own level and takes dark ink if it is, light ink if it isn't.
    -- No plate punched through the bars, no halo, no outlined text.
    --
    -- A centred figure straddles both channels, and the two are not
    -- always lit to the same height -- so it is drawn TWICE, each half
    -- clipped to its own channel and inked from that channel. Two draws
    -- and two clip rects per mark, which is cheap next to getting it
    -- wrong: with one ink taken from the louder channel, half the glyph
    -- would vanish into the quieter one's unlit bar every time the two
    -- sat either side of a mark.
    --
    -- The dashes sit squarely on one bar each, so they just ask it.
    local mid   = (bar_l + bar_r) * 0.5
    local first = chans[1] or -150
    local last  = chans[n] or -150
    -- (in the small face, which follows Overall size and the text size
    -- together; a mark too close to the one above it is left out. Kept
    -- inside the meter: a figure as wide as the bar has no dashes.)
    W.push_small(ctx)
    ImGui.DrawList_PushClipRect(dl, x, y, x + w, y + h, true)
    local prev_y = -math.huge
    for _, mark in ipairs(C.METER_MARKS) do
      local my = y + 2 + (h - 4) * (1 - W.level_frac(mark))
      local lbl = tostring(mark)
      local lw, lh = ImGui.CalcTextSize(ctx, lbl)
      if my > y + lh * 0.5 + 1 and my < y + h - lh * 0.5 and my - prev_y >= lh + 1 then
        prev_y = my
        local half = lw * 0.5 + C.S(2)
        if mid - half - 1 - bar_l >= 2 then
          ImGui.DrawList_AddLine(dl, bar_l, my, mid - half - 1, my,
            scale_ink(first, mark), 1.0)
          ImGui.DrawList_AddLine(dl, mid + half + 1, my, bar_r, my,
            scale_ink(last, mark), 1.0)
        end

        local tx, ty = mid - lw * 0.5, my - lh * 0.5
        if n > 1 then
          ImGui.DrawList_PushClipRect(dl, tx - 1, ty, mid, ty + lh, true)
          ImGui.DrawList_AddText(dl, tx, ty, scale_ink(first, mark), lbl)
          ImGui.DrawList_PopClipRect(dl)
          ImGui.DrawList_PushClipRect(dl, mid, ty, tx + lw + 1, ty + lh, true)
          ImGui.DrawList_AddText(dl, tx, ty, scale_ink(last, mark), lbl)
          ImGui.DrawList_PopClipRect(dl)
        else
          ImGui.DrawList_AddText(dl, tx, ty, scale_ink(first, mark), lbl)
        end
      end
    end
    ImGui.DrawList_PopClipRect(dl)
    W.pop_small(ctx)
  elseif opts_scale then
    W.push_small(ctx)
    local prev_y = -math.huge
    for _, mark in ipairs(C.METER_MARKS) do
      local my = y + 2 + (h - 4) * (1 - W.level_frac(mark))
      local lbl = tostring(mark)
      local lw, lh = ImGui.CalcTextSize(ctx, lbl)
      if my > y + lh * 0.5 + 1 and my < y + h - lh * 0.5 and my - prev_y >= lh + 1 then
        prev_y = my
        ImGui.DrawList_AddLine(dl, bar_l, my, bar_r, my,
          U.with_alpha(C.COL.meter_frame, 0x80), 1.0)
        ImGui.DrawList_AddText(dl, x + w - C.S(2) - lw, my - lh * 0.5,
          C.COL.header_dim, lbl)
      end
    end
    W.pop_small(ctx)
  else
    for _, mark in ipairs({ -6, -18 }) do
      local my = y + 2 + (h - 4) * (1 - W.level_frac(mark))
      ImGui.DrawList_AddLine(dl, x + w - 4, my, x + w - 1, my, C.COL.meter_frame, 1.0)
    end
  end

  -- Peak hold, ONE LINE PER CHANNEL, each only as wide as its own bar.
  -- A single line spanning the whole meter would claim both channels
  -- peaked at the same place, when in fact it would just be the louder
  -- channel's figure drawn across the quieter one's bar.
  -- `peak_db` takes a table of per-channel holds, or a single number for
  -- a meter that has only one to give.
  if peak_db then
    for i = 1, n do
      local pd = (type(peak_db) == "table") and peak_db[i] or peak_db
      if pd and pd > C.METER_FLOOR then
        local bx = bar_l + (i - 1) * (bw + 1)
        local py = y + 2 + (h - 4) * (1 - W.level_frac(pd))
        -- Stop at the RMS hairline rather than running over it. They are
        -- two different readings of the same channel, and a hold line
        -- laid across the RMS strip hides whichever of them you were
        -- looking at -- so each gets its own lane down the bar.
        local pl, pr = bx, bx + bw
        local rdb = rms_db
        if type(rdb) == "table" then rdb = rdb[i] end
        if rdb and W.level_frac(rdb) > 0 then
          if i == n and n > 1 then pr = pr - rms_w else pl = pl + rms_w end
        end
        -- The hold line takes the colour the BAR would be at that level,
        -- so the line and the bar under it never say different things.
        ImGui.DrawList_AddLine(dl, pl, py, pr, py,
          W.level_bar_colour(pd), 2.0)
      end
    end
  end
end

-- The same meter lying on its side, for the TCP: channels stacked top to
-- bottom, level growing left to right. Everything that decides what a
-- meter SAYS is shared with the upright one -- the scale (W.level_frac),
-- the bar colours (W.level_bar_colour), the RMS hairline on each bar's
-- outer edge, the per-channel hold line stopping short of that hairline,
-- and the scale ink that flips between lit and unlit -- so a track reads
-- the same here as in the mixer. Only the geometry differs.
--
-- No ladder at all: a TCP meter is a few pixels tall, and figures or
-- ticks squeezed into it only get in the way of the bars.
function W.level_meter_h(ctx, dl, x, y, w, h, chans, peak_db, rms_db)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, C.COL.meter_slot, 1.5)

  local n = math.max(1, #chans)
  local bar_l, bar_r = x + 1, x + w - 1
  local span = bar_r - bar_l
  local top, bot = y + 1, y + h - 1
  local bh = (bot - top - (n - 1)) / n
  -- The hairline is thinner here than upright: it is measured across a
  -- bar that may only be three or four pixels tall.
  local rms_h = math.min(C.RMS_STRIP_W - 1, math.max(1, bh * 0.35))
  if bh < 3 then rms_h = 0 end

  for i = 1, n do
    local db = chans[i] or -150
    local f  = W.level_frac(db)
    local by = top + (i - 1) * (bh + 1)
    if f > 0 then
      ImGui.DrawList_AddRectFilled(dl, bar_l, by, bar_l + span * f, by + bh,
        W.level_bar_colour(db), 0.5)
    end
    local rdb = rms_db
    if type(rdb) == "table" then rdb = rdb[i] end
    if rdb and rms_h > 0 then
      local rf = W.level_frac(rdb)
      if rf > 0 then
        -- Outer edge: the top of the first bar, the bottom of the last.
        local ry = (i == n and n > 1) and (by + bh - rms_h) or by
        ImGui.DrawList_AddRectFilled(dl, bar_l, ry, bar_l + span * rf, ry + rms_h,
          C.COL.level_rms, 0.5)
      end
    end
  end

  if peak_db then
    for i = 1, n do
      local pd = (type(peak_db) == "table") and peak_db[i] or peak_db
      if pd and pd > C.METER_FLOOR then
        local by = top + (i - 1) * (bh + 1)
        local px = bar_l + span * W.level_frac(pd)
        local pt, pb = by, by + bh
        local rdb = rms_db
        if type(rdb) == "table" then rdb = rdb[i] end
        if rdb and rms_h > 0 and W.level_frac(rdb) > 0 then
          if i == n and n > 1 then pb = pb - rms_h else pt = pt + rms_h end
        end
        ImGui.DrawList_AddLine(dl, px, pt, px, pb, W.level_bar_colour(pd), 2.0)
      end
    end
  end
end

-- What a dB figure should be printed in: the same steps the bars use, so
-- a red readout and a red bar always mean the same thing. `under` is what
-- to use below the hot band -- the bars want their own green there, a
-- readout wants the surrounding text colour.
function W.level_colour(db, under)
  if not db then return under end
  if db >= C.LEVEL_CLIP then return C.COL.level_over end
  if db >= C.LEVEL_HOT  then return C.COL.level_clip end
  return under
end

-- The bar's own colour at a given level.
--
-- Green, then red, then a harder red over zero. No amber band from -6
-- up: -6 dBFS is not a warning about anything, so a colour change there
-- would mean nothing, thirty times a second, on every strip at once.
-- The two reds are kept because they DO mean something different --
-- approaching full scale, and past it.
function W.level_bar_colour(db)
  return W.level_colour(db, C.COL.level_lo)
end

-- A small x in the bottom-left corner of a cell: "take this out".
--
-- Sends only. A parameter comes off a panel from the setup dialog or its
-- own right-click menu, so an x on every knob would be clutter buying
-- nothing; a send has nowhere else to be removed from.
--
-- Only submitted while the pointer is over the cell, so it costs nothing
-- and hides nothing the rest of the time -- but that means the cell's own
-- button has to allow being overlapped, or ImGui keeps the hover for
-- itself and the corner never responds. W.allow_overlap() is called by
-- every widget that fills a cell, just before its button.
W.BADGE = 12

-- A window of our own (Edit layout, Organise actions, ...) asked for again
-- while it's open. On macOS one closed with its own title bar's close
-- button can be left hidden while ImGui still has it open, so it would go
-- on being drawn where nobody sees it. Left out for a few frames, ImGui
-- lets that window go, and the next Begin makes a new one.
-- W.reopen(t) where it's asked for; `if W.held(t) then return end` before
-- its Begin.
function W.reopen(t) if t then t.reopen = 3 end end
function W.held(t)
  if t and t.reopen and t.reopen > 0 then
    t.reopen = t.reopen - 1
    return true
  end
  return false
end

function W.allow_overlap(ctx)
  if ImGui.SetNextItemAllowOverlap then ImGui.SetNextItemAllowOverlap(ctx) end
end

-- x, y are the cell's top-left; cw, ch its size (a send's cell is double
-- width, so neither can be assumed); `inset` moves the badge clear of
-- anything living down the left edge. Returns true when clicked.
function W.remove_badge(ctx, id, x, y, cw, ch, tooltip, inset)
  local sz = W.BADGE
  cw, ch = cw or C.CELL_W, ch or C.CELL_H
  local bx, by = x + 2 + (inset or 0), y + ch - sz - 2
  if not ImGui.IsMouseHoveringRect(ctx, x, y, x + cw, y + ch) then
    return false
  end

  local dl = ImGui.GetWindowDrawList(ctx)
  local keep_x, keep_y = ImGui.GetCursorScreenPos(ctx)
  ImGui.SetCursorScreenPos(ctx, bx, by)
  local pressed = ImGui.InvisibleButton(ctx, "rm##" .. id, sz, sz)
  local hot = ImGui.IsItemHovered(ctx)
  -- Put the cursor back, then submit something at it. A SetCursorScreenPos
  -- that leaves the cursor past the content the window knows about, with
  -- no item after it, is an assertion at EndChild -- ImGui has no way to
  -- tell "I moved the cursor and changed my mind" from "I drew something
  -- you should have grown for". The zero Dummy is that item.
  ImGui.SetCursorScreenPos(ctx, keep_x, keep_y)
  ImGui.Dummy(ctx, 0, 0)

  local col = hot and C.COL.warn or C.COL.header_dim
  ImGui.DrawList_AddRectFilled(dl, bx, by, bx + sz, by + sz,
    U.with_alpha(C.COL.knob_body, hot and 0xff or 0xaa), 2.5)
  local p = 3.5
  ImGui.DrawList_AddLine(dl, bx + p, by + p, bx + sz - p, by + sz - p, col, 1.4)
  ImGui.DrawList_AddLine(dl, bx + sz - p, by + p, bx + p, by + sz - p, col, 1.4)

  W.tip(ctx, "rm##" .. id, tooltip, hot, false)
  return pressed
end

-- Swiping a state across tracks.
--
-- Press on one track's mute and drag along the row: every mute you cross
-- goes the same way as the first, which is how a console with a row of
-- them works and how REAPER's own mixer behaves. The FIRST button decides
-- the direction -- pressing a lit one turns the whole swipe into an
-- unmute -- so a half-lit row resolves rather than inverting.
--
-- `seen` stops a button being set twice by the same gesture: the pointer
-- can leave and re-enter one while the button is still down, and without
-- this that would toggle it back.
local paint = nil

function W.end_paint() paint = nil end

-- Returns the value this button should take because of a swipe, or nil.
--
-- The hover test is by RECTANGLE, not by item, and that is the whole
-- trick. The moment you press a button it becomes ImGui's active item,
-- and from then until you let go ImGui reports every OTHER item as not
-- hovered -- correctly, since a click belongs to the thing you pressed.
-- A swipe is the one gesture where that is exactly wrong: the buttons
-- it is about are the ones you cross with the mouse still down. So this
-- asks the only question that still has a true answer: is the pointer
-- inside this button's rectangle? (Clipped, so a strip scrolled out of
-- view is not painted by a drag going past where it would have been.)
local function paint_value(ctx, id, kind, on, x, y, w, h)
  if not kind then return nil end
  if not ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    paint = nil
    return nil
  end
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then
    paint = { kind = kind, val = not on, seen = {} }
  end
  if not paint or paint.kind ~= kind or paint.seen[id] then return nil end
  if not ImGui.IsMouseHoveringRect(ctx, x, y, x + w, y + h) then return nil end
  paint.seen[id] = true
  if on == paint.val then return nil end
  return paint.val
end

-- A compact labelled button for channel states (M, S, rec, phase...).
-- `paint_kind` opts this button into swipe painting ("mute", "solo",
-- "rec"...). Returns pressed, double_clicked, want -- where `want` is the
-- value a click or a swipe asks for, or nil for neither.
function W.state_button(ctx, id, text, x, y, w, h, on, on_col, tooltip, paint_kind)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local hovered = ImGui.IsItemHovered(ctx)

  local bg = on and (on_col or C.COL.accent)
                or (hovered and C.COL.knob_body_hi or C.COL.toggle_off)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, bg, 2.5)
  ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, C.COL.knob_ring, 2.5, 0, 1.0)

  local tw, th = ImGui.CalcTextSize(ctx, text)
  ImGui.DrawList_AddText(dl, x + (w - tw) * 0.5, y + (h - th) * 0.5,
    on and C.COL.icon_on or C.COL.label, text)

  W.tip(ctx, id, tooltip, hovered, false)
  -- Second return: a double-click. On a two-state button that is the same
  -- as two clicks, but on a three-state one (monitoring) it is the only
  -- way back to off without cycling, and the caller decides what its
  -- default is.
  -- The guard is here rather than inside paint_value so that the
  -- argument reads as optional where it is used -- to anyone looking,
  -- and to the arity checker, which decides what is optional from how a
  -- function treats its own parameters.
  local want
  if paint_kind then want = paint_value(ctx, id, paint_kind, on, x, y, w, h) end

  return pressed,
         hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
         want
end

-- The same button drawn with an icon instead of a label, for states that
-- have a symbol everyone already knows (record).
function W.state_icon(ctx, id, icon, x, y, w, h, on, on_col, tooltip, paint_kind)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local hovered = ImGui.IsItemHovered(ctx)

  local bg = on and (on_col or C.COL.accent)
                or (hovered and C.COL.knob_body_hi or C.COL.toggle_off)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, bg, 2.5)
  ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, C.COL.knob_ring, 2.5, 0, 1.0)

  local draw = W.ICONS[icon]
  if draw then
    local sz = math.min(w, h)
    draw(dl, x + (w - sz) * 0.5, y + (h - sz) * 0.5, sz,
      on and C.COL.icon_on or (hovered and C.COL.icon_hot or C.COL.icon))
  end

  W.tip(ctx, id, tooltip, hovered, false)
  -- The guard is here rather than inside paint_value so that the
  -- argument reads as optional where it is used -- to anyone looking,
  -- and to the arity checker, which decides what is optional from how a
  -- function treats its own parameters.
  local want
  if paint_kind then want = paint_value(ctx, id, paint_kind, on, x, y, w, h) end

  return pressed,
         hovered and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left),
         want
end

-- ---------------------------------------------------------------------
-- gain reduction meter
-- ---------------------------------------------------------------------

-- A full-height strip, growing DOWNWARD from zero, which is the direction
-- gain reduction actually goes. Drawn in the contrast colour rather than
-- the accent: the accent means "a value you set", and this is neither
-- something you set nor something wrong, so it should read as neither.
--
-- The peak line is what makes it legible. At 30fps a transient reduction
-- is a single frame and effectively invisible, so the peak holds for a
-- moment and then falls at a fixed rate, the way a hardware meter's
-- needle does.
-- `col_w` is the width the meter may use in total; the bar is drawn
-- C.METER_W wide and centred in it, leaving the rest for the readout.
-- `est`: the reading is measured by a probe tap rather than reported by
-- the plugin, and the bar is drawn in its own colour (gr_measured) to say
-- so. `dim`: measured, but its zero hasn't been measured yet -- a lighter
-- wash of that colour.
function W.gr_fill_col(est, dim)
  -- (on a canvas with a meters colour of its own: that)
  local c = (not est and C.CANVAS.meter) or (est and C.COL.gr_measured or C.COL.knob_fill_bi)
  return dim and U.with_alpha(c, 0x8c) or c
end

-- Returns the bar's rectangle -- x, y, width, height -- so the panel's
-- gain-reduction trace can sit flush against it and end where it ends.
-- The figures on a gain-reduction meter of range `max_db`: a round step
-- giving three or four of them, the range's end among them.
function W.gr_marks(max_db)
  local step = 20
  for _, s in ipairs({ 1, 2, 3, 6, 10, 12, 15, 20 }) do
    if max_db / s <= 4 then step = s; break end
  end
  local out = {}
  for g = step, max_db + 0.001, step do out[#out + 1] = math.floor(g + 0.5) end
  return out
end

function W.gr_meter(ctx, dl, x, y, col_w, h, gr_db, peak_db, max_db, est, dim, side)
  max_db = (max_db and max_db > 0) and max_db or 12
  est = est or false

  local pushed = false
  if meter_font then
    ImGui.PushFont(ctx, meter_font, C.METER_FONT)
    pushed = true
  end

  -- The readout under it, one line, as the in/out meters' (dB is
  -- understood): the bar is the same length whatever it says.
  local v     = peak_db or 0
  local val   = (v >= 0.05) and string.format("%.1f", v) or "\u{2013}"
  local one_w = ImGui.CalcTextSize(ctx, val)
  local _, line_h = ImGui.CalcTextSize(ctx, "0")
  local text_h  = (C.METER_READOUT == false) and 0 or (line_h + 2)

  local bar_h = h - text_h
  local bw    = math.min(C.METER_SCALES and C.METER_W_SCALE or C.METER_W, col_w)
  -- (`side`: against that edge of its column, beside the output meter)
  local bx    = (side == "l") and (x + 1) or (side == "r") and (x + col_w - bw - 1) or (x + (col_w - bw) * 0.5)
  local w     = bw

  ImGui.DrawList_AddRectFilled(dl, bx, y, bx + w, y + bar_h, C.COL.meter_slot, (w < 7) and 1.0 or 2.0)
  -- (a thin one, under 7 px, has no frame)
  if w >= 7 then ImGui.DrawList_AddRect(dl, bx, y, bx + w, y + bar_h, C.COL.meter_frame, 2.0, 0, 1.0) end

  x = bx
  local inner_y, inner_h = y + 2, bar_h - 4

  -- the bar
  local frac = math.max(0, math.min(1, (gr_db or 0) / max_db))
  local ins = (w < 7) and 0 or 2     -- (a thin one: filled to its edge)
  if frac > 0.001 then
    ImGui.DrawList_AddRectFilled(dl, x + ins, inner_y,
      x + w - ins, inner_y + inner_h * frac, W.gr_fill_col(est, dim), 1.0)
  end

  -- scale marks: quarters of the range, so the ticks mean something
  -- whatever the range is set to
  for i = 1, 4 do
    local ty = inner_y + inner_h * (i / 4)
    local wide = (i == 4)
    ImGui.DrawList_AddLine(dl, x + (wide and 1 or math.max(1, w - 6)), ty,
      x + w - 1, ty, C.COL.meter_frame, 1.0)
  end

  -- its figures over the bar (Options' Meter scales), dark over
  -- the lit part, light over the rest
  if C.METER_SCALES then
    for _, g in ipairs(W.gr_marks(max_db)) do
      local ty = inner_y + inner_h * (g / max_db)
      if ty > y + 6 and ty < y + bar_h - 5 then
        local s = tostring(g)
        local tw, th = ImGui.CalcTextSize(ctx, s)
        if tw <= w - 2 then
          ImGui.DrawList_AddText(dl, x + (w - tw) * 0.5, ty - th * 0.5,
            ((gr_db or 0) >= g) and C.COL.meter_ink_lit or C.COL.meter_ink, s)
        end
      end
    end
  end

  -- peak hold
  if peak_db and peak_db > 0.05 then
    local py = inner_y + inner_h * math.max(0, math.min(1, peak_db / max_db))
    ImGui.DrawList_AddLine(dl, x + 1, py, x + w - 1, py, C.COL.knob_pointer, 1.5)
  end

  -- The held peak under the bar. More use than printing the scale: the
  -- scale is inferable from the ticks, whereas "how much did that just
  -- pull down" is the number you actually want.
  local col = (v >= 0.05) and C.COL.value or C.COL.header_dim
  local cx  = bx - (col_w - w) * 0.5 + col_w * 0.5   -- centre of the column
  if text_h > 0 then ImGui.DrawList_AddText(dl, cx - one_w * 0.5, y + bar_h + 1, col, val) end

  if pushed then ImGui.PopFont(ctx) end
  return bx, y, w, bar_h
end

-- The gain-reduction meter lying across (the rack's: along the top of a
-- panel): 0 dB at the right end, the bar growing left as it pulls down,
-- the held peak as a line, quarter ticks, the held peak's reading at the
-- left end. Returns the bar's rectangle -- x, y, width, height.
function W.gr_meter_h(ctx, dl, x, y, w, h, gr_db, peak_db, max_db, est, dim)
  max_db = (max_db and max_db > 0) and max_db or 12
  local pushed = false
  if meter_font then ImGui.PushFont(ctx, meter_font, C.METER_FONT); pushed = true end
  local v   = peak_db or 0
  local txt = ((v >= 0.05) and ("%.1f"):format(v) or "\u{2013}") .. " dB"
  local tw, th = ImGui.CalcTextSize(ctx, "-88.8 dB")
  local bx = x + tw + 6
  local bw = math.max(10, x + w - bx)
  ImGui.DrawList_AddRectFilled(dl, bx, y, bx + bw, y + h, C.COL.meter_slot, 2.0)
  ImGui.DrawList_AddRect(dl, bx, y, bx + bw, y + h, C.COL.meter_frame, 2.0, 0, 1.0)
  local ix0, ix1, iy0, iy1 = bx + 2, bx + bw - 2, y + 2, y + h - 2
  local iw = ix1 - ix0
  local frac = math.max(0, math.min(1, (gr_db or 0) / max_db))
  if frac > 0.001 then
    ImGui.DrawList_AddRectFilled(dl, ix1 - iw * frac, iy0, ix1, iy1, W.gr_fill_col(est, dim), 1.0)
  end
  for i = 1, 4 do
    local tx = ix1 - iw * (i / 4)
    local full = (i == 4)
    ImGui.DrawList_AddLine(dl, tx, full and (y + 1) or (y + h - 4), tx, y + h - 1, C.COL.meter_frame, 1.0)
  end
  if C.METER_SCALES and h >= 11 then
    for _, g in ipairs(W.gr_marks(max_db)) do
      local tx = ix1 - iw * (g / max_db)
      local s = tostring(g)
      local sw, sh = ImGui.CalcTextSize(ctx, s)
      if tx - sw * 0.5 > bx + 2 and tx + sw * 0.5 < bx + bw - 2 then
        ImGui.DrawList_AddText(dl, tx - sw * 0.5, y + (h - sh) * 0.5,
          ((gr_db or 0) >= g) and C.COL.meter_ink_lit or C.COL.meter_ink, s)
      end
    end
  end
  if peak_db and peak_db > 0.05 then
    local px = ix1 - iw * math.max(0, math.min(1, peak_db / max_db))
    ImGui.DrawList_AddLine(dl, px, y + 1, px, y + h - 1, C.COL.knob_pointer, 1.5)
  end
  local vw = ImGui.CalcTextSize(ctx, txt)
  ImGui.DrawList_AddText(dl, bx - 6 - vw, y + (h - th) * 0.5,
    (v >= 0.05) and C.COL.value or C.COL.header_dim, txt)
  if pushed then ImGui.PopFont(ctx) end
  return bx, y, bw, h
end

-- One of a plugin's level meters: its input (left of the panel) or its
-- output (right of it), so the panel reads in the direction the audio goes.
-- A slim bar with the held peak, and a readout under it: `readout` is the
-- text, `rcol` its colour. `pk`, `rms` in dBFS; `key` holds the peak.
-- `side`: "l" or "r", the bar against that edge of its column (the
-- panel's), else centred; its readout centred under the column.
function W.io_bar(ctx, dl, x, y, w, h, key, pk, rms, readout, rcol, side)
  local now = reaper.time_precise()
  local pushed = false
  if meter_font then ImGui.PushFont(ctx, meter_font, C.METER_FONT); pushed = true end
  local _, line_h = ImGui.CalcTextSize(ctx, "0")
  local said = C.METER_READOUT ~= false
  local bar_h = h - (said and (line_h + 2) or 0)
  -- (wider with its figures on it, Options' Meter scales: wide enough
  -- for them in the face they're drawn in, whatever the sizes)
  local bw = C.IO_BAR_W
  if C.METER_SCALES then
    local fw = ImGui.CalcTextSize(ctx, "-24")
    bw = math.max(C.IO_BAR_W_SCALE, math.ceil(fw) + 4)
  end
  bw = math.min(bw, w)
  local bx = (side == "l") and (x + 1) or (side == "r") and (x + w - bw - 1) or math.floor(x + (w - bw) * 0.5 + 0.5)
  W.level_meter(ctx, dl, bx, y, bw, bar_h, { pk },
    W.level_peak(key, pk, now), C.METER_SCALES or nil, rms)
  if said then
    local tw = ImGui.CalcTextSize(ctx, readout)
    ImGui.DrawList_AddText(dl, x + (w - tw) * 0.5, y + bar_h + 1, rcol or C.COL.header_dim, readout)
  end
  if pushed then ImGui.PopFont(ctx) end
end

-- What goes under the two bars. Input: its held peak. Output: the change
-- the plugin makes, output RMS minus input RMS -- "what is this doing to
-- my gain staging" -- or "byp" when bypassed, a dash with nothing coming in.
function W.io_readouts(lv, bypassed, in_hold)
  local itxt = (in_hold and in_hold > -149) and ("%.1f"):format(in_hold) or "\u{2013}"
  local otxt, ocol = "\u{2013}", C.COL.header_dim
  if bypassed then
    otxt = "byp"
  elseif lv.in_rms > -70 and lv.out_rms > -120 then
    otxt, ocol = ("%+.1f"):format(lv.out_rms - lv.in_rms), C.COL.value
  end
  return itxt, otxt, ocol
end

-- The slim total-reduction bar beside a strip's level meter: falls from
-- the top, same scale ladder and hold as a panel's meter. `est_db` is how
-- much of the total is MEASURED rather than reported (true means all of
-- it): the reported part is drawn first, in the reported colour, and the
-- measured part below it in gr_measured, so a mixed chain shows both.
function W.gr_bar(dl, x, y, w, h, gr_db, peak_db, max_db, est_db)
  max_db = (max_db and max_db > 0) and max_db or 12
  gr_db = gr_db or 0
  if est_db == true then est_db = gr_db
  elseif type(est_db) ~= "number" then est_db = 0 end
  est_db = math.max(0, math.min(gr_db, est_db))
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, C.COL.knob_body, 1.0)
  local frac = math.max(0, math.min(1, gr_db / max_db))
  if frac > 0.001 then
    local rep = math.max(0, math.min(1, (gr_db - est_db) / max_db))
    if rep > 0.001 then
      ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h * rep, W.gr_fill_col(false), 1.0)
    end
    if frac - rep > 0.001 then
      ImGui.DrawList_AddRectFilled(dl, x, y + h * rep, x + w, y + h * frac, W.gr_fill_col(true), 1.0)
    end
  end
  if peak_db and peak_db > 0.05 then
    local py = y + h * math.max(0, math.min(1, peak_db / max_db))
    ImGui.DrawList_AddLine(dl, x, py, x + w, py, C.COL.knob_pointer, 1.5)
  end
end

-- Per-FX peak state. Kept here rather than in the panel because it is
-- purely a property of the meter's behaviour over time.
local peaks = {}

function W.clear_peaks() peaks = {} end

-- The smallest rung of the ladder that covers both the configured minimum
-- and whatever the meter is actually seeing.
local function pick_range(min_range, peak)
  local need = math.max(min_range or 0, peak or 0)
  for _, r in ipairs(C.GR_LADDER) do
    if r >= need then return r end
  end
  return C.GR_LADDER[#C.GR_LADDER]
end
W.pick_range = pick_range

-- Feeds a new reading and returns the held peak.
function W.gr_peak(key, gr_db, now)
  local p = peaks[key]
  if not p then
    p = { v = 0, t = now }
    peaks[key] = p
  end
  if gr_db >= p.v then
    p.v, p.t = gr_db, now
  elseif now - p.t > C.GR_HOLD then
    p.v = math.max(gr_db, p.v - C.GR_FALL * (now - p.t - C.GR_HOLD))
    p.t = now - C.GR_HOLD
  end
  return p.v
end

-- Peak plus an auto-ranging scale. Expands the moment it's needed and
-- contracts only after the peak has sat below the smaller rung for
-- GR_RANGE_RELAX, so a scale change is a considered event, not a flicker.
function W.gr_state(key, gr_db, now, min_range)
  local peak = W.gr_peak(key, gr_db, now)
  local p = peaks[key]
  p.range  = p.range or pick_range(min_range, peak)
  p.rangeT = p.rangeT or now

  local want = pick_range(min_range, peak)
  if want > p.range then
    p.range, p.rangeT = want, now
  elseif want < p.range then
    if now - p.rangeT > C.GR_RANGE_RELAX then p.range, p.rangeT = want, now end
  else
    p.rangeT = now
  end
  return peak, p.range
end

-- ---------------------------------------------------------------------
-- header widgets
-- ---------------------------------------------------------------------

-- Icons are drawn as geometry, not set as text: no dependency on the
-- font carrying the glyph, and they stay sharp at any size.
-- Each takes the icon's bounding box and paints inside it.

local function icon_power(dl, x, y, sz, col)
  -- the standard power mark: a ring broken at the top, with a stem
  local cx, cy = x + sz * 0.5, y + sz * 0.55
  local r = sz * 0.36
  ImGui.DrawList_PathArcTo(dl, cx, cy, r, math.pi * -0.30, math.pi * 1.30, 20)
  ImGui.DrawList_PathStroke(dl, col, 0, 1.6)
  ImGui.DrawList_AddLine(dl, cx, y + sz * 0.10, cx, cy - r * 0.55, col, 1.6)
end

local function icon_float(dl, x, y, sz, col)
  -- a window with an arrow leaving its top-right corner
  local pad = sz * 0.18
  local x1, y1 = x + pad, y + pad * 1.9
  local x2, y2 = x + sz - pad * 1.9, y + sz - pad
  ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, col, 1.5, 0, 1.4)
  local ax, ay = x + sz - pad * 0.6, y + pad * 0.6
  ImGui.DrawList_AddLine(dl, x2 - sz * 0.10, y1 + sz * 0.10, ax, ay, col, 1.4)
  ImGui.DrawList_AddLine(dl, ax - sz * 0.26, ay, ax, ay, col, 1.4)
  ImGui.DrawList_AddLine(dl, ax, ay, ax, ay + sz * 0.26, col, 1.4)
end

-- A plugin's own window: a window with its title bar, a knob in it
local function icon_plugin_gui(dl, x, y, sz, col)
  local x1, y1, x2, y2 = x + sz * 0.14, y + sz * 0.2, x + sz * 0.86, y + sz * 0.8
  ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, col, 1.5, 0, 1.3)
  ImGui.DrawList_AddLine(dl, x1, y1 + sz * 0.15, x2, y1 + sz * 0.15, col, 1.3)
  ImGui.DrawList_AddCircle(dl, x + sz * 0.5, y + sz * 0.57, sz * 0.13, col, 12, 1.3)
end

-- The plugin's own window cropped: the window faint, crop marks round
-- the part of it shown
local function icon_plugin_crop(dl, x, y, sz, col)
  local x1, y1, x2, y2 = x + sz * 0.14, y + sz * 0.2, x + sz * 0.86, y + sz * 0.8
  ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, (col & 0xffffff00) | 0x66, 1.5, 0, 1.0)
  local a, b, c, d, o = x + sz * 0.32, y + sz * 0.36, x + sz * 0.68, y + sz * 0.66, sz * 0.12
  ImGui.DrawList_AddLine(dl, a, b - o, a, d, col, 1.5)
  ImGui.DrawList_AddLine(dl, a, d, c + o, d, col, 1.5)
  ImGui.DrawList_AddLine(dl, c, d + o, c, b, col, 1.5)
  ImGui.DrawList_AddLine(dl, c, b, a - o, b, col, 1.5)
end

local function icon_chevron(dl, x, y, sz, col, dir)
  -- dir: -1 draws the point on the right (>), 1 on the left (<) --
  -- expand and collapse use them for a panel's side, next and prev for
  -- stepping through a list.
  local cx, cy = x + sz * 0.5, y + sz * 0.5
  local w, h = sz * 0.20, sz * 0.26
  ImGui.DrawList_AddLine(dl, cx + w * dir, cy - h, cx - w * dir, cy, col, 1.7)
  ImGui.DrawList_AddLine(dl, cx - w * dir, cy, cx + w * dir, cy + h, col, 1.7)
end

-- Up (dir -1) or down (dir 1): the Rack view's fold and unfold, where
-- panels fold upwards.
local function icon_chevron_v(dl, x, y, sz, col, dir)
  local cx, cy = x + sz * 0.5, y + sz * 0.5
  local w, h = sz * 0.28, sz * 0.15
  ImGui.DrawList_AddLine(dl, cx - w, cy - h * dir, cx, cy + h * dir, col, 1.7)
  ImGui.DrawList_AddLine(dl, cx, cy + h * dir, cx + w, cy - h * dir, col, 1.7)
end

-- Two of the up or down chevron, one above the other: fold everything
-- (up, dir -1) or open it again (down, dir 1).
local function icon_chevron2(dl, x, y, sz, col, dir)
  local gap = sz * 0.13
  icon_chevron_v(dl, x, y - gap, sz, col, dir)
  icon_chevron_v(dl, x, y + gap, sz, col, dir)
end

-- Set by the Rack view: its panels fold upwards, so collapse points up
-- and expand down.
W.CHEVRONS_UPDOWN = false

-- A snowflake: three bars through the middle, each tipped with a small
-- V at both ends.
local function icon_freeze(dl, x, y, sz, col)
  local cx, cy = x + sz * 0.5, y + sz * 0.5
  local r, t = sz * 0.36, sz * 0.12
  for k = 0, 2 do
    local a = math.pi / 2 + k * math.pi / 3
    local dx, dy = math.cos(a), math.sin(a)
    ImGui.DrawList_AddLine(dl, cx - dx * r, cy - dy * r, cx + dx * r, cy + dy * r, col, 1.4)
    for _, sgn in ipairs({ 1, -1 }) do
      local ex, ey = cx + dx * r * 0.62 * sgn, cy + dy * r * 0.62 * sgn
      for _, side in ipairs({ 1, -1 }) do
        local b = a + side * math.pi / 4
        ImGui.DrawList_AddLine(dl, ex, ey, ex + math.cos(b) * t * sgn, ey + math.sin(b) * t * sgn, col, 1.2)
      end
    end
  end
end

local function icon_menu(dl, x, y, sz, col)
  local cx = x + sz * 0.5
  local r = math.max(1.0, sz * 0.075)
  for _, f in ipairs({ 0.28, 0.5, 0.72 }) do
    ImGui.DrawList_AddCircleFilled(dl, cx, y + sz * f, r, col, 8)
  end
end

local function icon_plus(dl, x, y, sz, col)
  local cx, cy = x + sz * 0.5, y + sz * 0.5
  local r = sz * 0.28
  ImGui.DrawList_AddLine(dl, cx - r, cy, cx + r, cy, col, 1.8)
  ImGui.DrawList_AddLine(dl, cx, cy - r, cx, cy + r, col, 1.8)
end

local function icon_record(dl, x, y, sz, col)
  ImGui.DrawList_AddCircleFilled(dl, x + sz * 0.5, y + sz * 0.5, sz * 0.30, col, 16)
end

-- Two views, two icons. The mixer is a row of faders; the channel is one
-- strip with its plugins beside it. Each icon shows the view you would
-- GET, not the one you are in -- a button says what it does.
local function icon_mixer(dl, x, y, sz, col)
  local n, gap = 4, sz / 4
  for i = 0, n - 1 do
    local bx = x + 1 + i * gap
    local h  = sz * (0.45 + 0.13 * ((i % 2 == 0) and 1 or 0))
    ImGui.DrawList_AddRectFilled(dl, bx, y + sz - h - 2, bx + gap - 2,
      y + sz - 2, col, 0.5)
  end
end

local function icon_channel(dl, x, y, sz, col)
  -- one tall strip, then the panels it opens onto
  ImGui.DrawList_AddRectFilled(dl, x + 1, y + 2, x + sz * 0.3, y + sz - 2, col, 0.5)
  local bx = x + sz * 0.42
  for i = 0, 1 do
    local by = y + 2 + i * (sz * 0.5)
    ImGui.DrawList_AddRectFilled(dl, bx, by, x + sz - 1, by + sz * 0.38, col, 0.5)
  end
end

-- A folder: tab on the top left, body below it, filled to show how much
-- of what's inside is out of sight -- an outline for "full" (everything
-- showing), half filled for "collapsed", solid for "hidden".
-- `fill` is 0, 0.5 or 1.
local function icon_folder(dl, x, y, sz, col, fill)
  local x0, x1 = x + sz * 0.10, x + sz * 0.90
  local ty, by0, by1 = y + sz * 0.20, y + sz * 0.32, y + sz * 0.82
  ImGui.DrawList_AddRectFilled(dl, x0, ty, x0 + sz * 0.36, by0 + 1, col, 1.0)
  if fill >= 1 then
    ImGui.DrawList_AddRectFilled(dl, x0, by0, x1, by1, col, 1.0)
    return
  end
  ImGui.DrawList_AddRect(dl, x0, by0, x1, by1, col, 1.0, 0, 1.3)
  if fill > 0 then
    local my = by1 - (by1 - by0) * fill
    ImGui.DrawList_AddRectFilled(dl, x0, my, x1, by1, col, 1.0)
  end
end

-- A play triangle: a lane's play button.
local function icon_play(dl, x, y, sz, col)
  ImGui.DrawList_AddTriangleFilled(dl, x + sz * 0.30, y + sz * 0.22,
    x + sz * 0.30, y + sz * 0.78, x + sz * 0.78, y + sz * 0.50, col)
end

-- Two chain links, overlapping: loading an FX chain.
local function icon_chain(dl, x, y, sz, col)
  local h  = sz * 0.34
  local cy = y + sz * 0.5
  local r  = h * 0.5
  ImGui.DrawList_AddRect(dl, x + sz * 0.08, cy - h * 0.5 - sz * 0.08,
    x + sz * 0.58, cy + h * 0.5 - sz * 0.08, col, r, 0, 1.5)
  ImGui.DrawList_AddRect(dl, x + sz * 0.42, cy - h * 0.5 + sz * 0.08,
    x + sz * 0.92, cy + h * 0.5 + sz * 0.08, col, r, 0, 1.5)
end

-- A MIDI socket: a 5-pin DIN seen face on -- the ring, the pins on the
-- upper arc, and the locating notch at the bottom.
local function icon_midi(dl, x, y, sz, col)
  local cx, cy = x + sz * 0.5, y + sz * 0.5
  local R = sz * 0.46
  ImGui.DrawList_AddCircle(dl, cx, cy, R, col, 0, 1.3)
  local pr, pd = math.max(1.0, sz * 0.075), sz * 0.25
  for _, deg in ipairs({ 180, 225, 270, 315, 0 }) do
    local a = math.rad(deg)
    ImGui.DrawList_AddCircleFilled(dl, cx + math.cos(a) * pd, cy + math.sin(a) * pd, pr, col)
  end
  ImGui.DrawList_AddRectFilled(dl, cx - sz * 0.07, cy + R - sz * 0.12,
    cx + sz * 0.07, cy + R + 0.6, col)
end

-- A probe pair: a plugin box with a pin at each end of the line through
-- it -- the TS_TrackProbe at the start of the chain and the one at the end.
local function icon_probe(dl, x, y, sz, col)
  local cy = y + sz * 0.5
  local r  = math.max(1.5, sz * 0.11)
  ImGui.DrawList_AddLine(dl, x + sz * 0.12, cy, x + sz * 0.34, cy, col, 1.3)
  ImGui.DrawList_AddLine(dl, x + sz * 0.66, cy, x + sz * 0.88, cy, col, 1.3)
  ImGui.DrawList_AddRect(dl, x + sz * 0.34, y + sz * 0.30,
    x + sz * 0.66, y + sz * 0.70, col, 1.0, 0, 1.3)
  ImGui.DrawList_AddCircleFilled(dl, x + sz * 0.12 + r * 0.5, cy, r, col)
  ImGui.DrawList_AddCircleFilled(dl, x + sz * 0.88 - r * 0.5, cy, r, col)
end

-- A meter's arc and its needle: the TS_CV Trimmer.
local function icon_trimmer(dl, x, y, sz, col)
  local cx, cy, r = x + sz * 0.5, y + sz * 0.78, sz * 0.40
  ImGui.DrawList_PathClear(dl)
  ImGui.DrawList_PathArcTo(dl, cx, cy, r, -math.pi * 0.85, -math.pi * 0.15, 12)
  ImGui.DrawList_PathStroke(dl, col, 0, 1.3)
  ImGui.DrawList_AddLine(dl, cx, cy, cx + r * 0.55, cy - r * 0.85, col, 1.3)
  ImGui.DrawList_AddCircleFilled(dl, cx, cy, math.max(1.2, sz * 0.07), col)
end

-- A tablet on its side, a dot for its button: the web companion.
local function icon_tablet(dl, x, y, sz, col)
  ImGui.DrawList_AddRect(dl, x + sz * 0.14, y + sz * 0.24,
    x + sz * 0.86, y + sz * 0.76, col, sz * 0.08, 0, 1.3)
  ImGui.DrawList_AddCircleFilled(dl, x + sz * 0.75, y + sz * 0.5, math.max(1.0, sz * 0.05), col)
end
-- The same, filled in -- a page is connected. The button shows through as
-- a dark dot.
local function icon_tablet_on(dl, x, y, sz, col)
  ImGui.DrawList_AddRectFilled(dl, x + sz * 0.14 - 0.65, y + sz * 0.24 - 0.65,
    x + sz * 0.86 + 0.65, y + sz * 0.76 + 0.65, col, sz * 0.08)
  ImGui.DrawList_AddCircleFilled(dl, x + sz * 0.75, y + sz * 0.5, math.max(1.0, sz * 0.06), C.COL.header_bg)
end

-- Mono and stereo, for the master's mono switch: one open circle, and two
-- linked ones.
local function icon_mono(dl, x, y, sz, col)
  ImGui.DrawList_AddCircle(dl, x + sz * 0.5, y + sz * 0.5, sz * 0.26, col, 20, 1.5)
end
-- A loudspeaker with one wave, for record monitoring.
local function icon_speaker(dl, x, y, sz, col)
  local cy = y + sz * 0.5
  local b0, b1, c1 = x + sz * 0.16, x + sz * 0.36, x + sz * 0.58
  local bh, ch = sz * 0.13, sz * 0.31
  ImGui.DrawList_AddRectFilled(dl, b0, cy - bh, b1, cy + bh, col)
  ImGui.DrawList_AddTriangleFilled(dl, b1 - 0.5, cy - bh, c1, cy - ch, c1, cy + ch, col)
  ImGui.DrawList_AddTriangleFilled(dl, b1 - 0.5, cy - bh, c1, cy + ch, b1 - 0.5, cy + bh, col)
  ImGui.DrawList_PathClear(dl)
  ImGui.DrawList_PathArcTo(dl, x + sz * 0.58, cy, sz * 0.26, -0.95, 0.95, 8)
  ImGui.DrawList_PathStroke(dl, col, 0, 1.2)
end
-- A bin: a lid with a handle, and a can narrowing to its foot.
local function icon_bin(dl, x, y, sz, col)
  local w = math.max(1.2, sz * 0.08)
  local l, r = x + sz * 0.22, x + sz * 0.78
  ImGui.DrawList_AddLine(dl, x + sz * 0.16, y + sz * 0.26, x + sz * 0.84, y + sz * 0.26, col, w)
  ImGui.DrawList_AddRect(dl, x + sz * 0.40, y + sz * 0.14, x + sz * 0.60, y + sz * 0.26, col, 1.0, 0, w)
  ImGui.DrawList_PathClear(dl)
  ImGui.DrawList_PathLineTo(dl, l + sz * 0.04, y + sz * 0.32)
  ImGui.DrawList_PathLineTo(dl, l + sz * 0.08, y + sz * 0.86)
  ImGui.DrawList_PathLineTo(dl, r - sz * 0.08, y + sz * 0.86)
  ImGui.DrawList_PathLineTo(dl, r - sz * 0.04, y + sz * 0.32)
  ImGui.DrawList_PathStroke(dl, col, 0, w)
  for _, f in ipairs({ 0.40, 0.50, 0.60 }) do
    ImGui.DrawList_AddLine(dl, x + sz * f, y + sz * 0.40, x + sz * f, y + sz * 0.76, col, w * 0.8)
  end
end

-- Headphones: a band over the top, a cup at each end. Listening to
-- something other than the output (a detector's filters, say).
local function icon_headphones(dl, x, y, sz, col)
  local cx, cy = x + sz * 0.5, y + sz * 0.56
  local r = sz * 0.34
  ImGui.DrawList_PathClear(dl)
  ImGui.DrawList_PathArcTo(dl, cx, cy, r, math.pi, math.pi * 2, 16)
  ImGui.DrawList_PathStroke(dl, col, 0, math.max(1.3, sz * 0.09))
  local cw, ch = sz * 0.16, sz * 0.30
  ImGui.DrawList_AddRectFilled(dl, cx - r - cw * 0.5, cy - sz * 0.02, cx - r + cw * 0.5, cy + ch, col, sz * 0.05)
  ImGui.DrawList_AddRectFilled(dl, cx + r - cw * 0.5, cy - sz * 0.02, cx + r + cw * 0.5, cy + ch, col, sz * 0.05)
end
local function icon_stereo(dl, x, y, sz, col)
  local r = sz * 0.22
  ImGui.DrawList_AddCircle(dl, x + sz * 0.5 - r * 0.6, y + sz * 0.5, r, col, 18, 1.4)
  ImGui.DrawList_AddCircle(dl, x + sz * 0.5 + r * 0.6, y + sz * 0.5, r, col, 18, 1.4)
end

-- A padlock, for a panel's layout lock: shut, or with its shackle lifted
-- and one leg out of the body.
local function icon_lock(dl, x, y, sz, col, open, hole)
  local cx, r = x + sz * 0.5, sz * 0.19
  local top = y + sz * 0.46
  local ay = top - sz * 0.08 - (open and sz * 0.12 or 0)
  ImGui.DrawList_PathClear(dl)
  ImGui.DrawList_PathLineTo(dl, cx - r, open and (ay + sz * 0.08) or top)
  ImGui.DrawList_PathArcTo(dl, cx, ay, r, math.pi, 2 * math.pi, 10)
  ImGui.DrawList_PathLineTo(dl, cx + r, top)
  ImGui.DrawList_PathStroke(dl, col, 0, 1.5)
  ImGui.DrawList_AddRectFilled(dl, x + sz * 0.22, top, x + sz * 0.78, y + sz * 0.86, col, 1.5)
  ImGui.DrawList_AddCircleFilled(dl, cx, top + (y + sz * 0.86 - top) * 0.45,
    math.max(1.0, sz * 0.06), hole or C.COL.header_bg)
end
W.draw_lock = icon_lock      -- for a lit padlock in its own colours

-- A push pin, leaning: its cap top right, the body, a wide collar, and
-- the point running down to bottom left.
local function icon_pin(dl, x, y, sz, col)
  local ax, ay, nx, ny = -0.7071, 0.7071, 0.7071, 0.7071
  local hx, hy = 0.70, 0.30
  local function at(t, s) return x + sz * (hx + ax * t + nx * s), y + sz * (hy + ay * t + ny * s) end
  local function pin_seg(t0, s0, t1, s1, w)
    local x1, y1 = at(t0, s0); local x2, y2 = at(t1, s1)
    ImGui.DrawList_AddLine(dl, x1, y1, x2, y2, col, math.max(1.0, sz * w))
  end
  pin_seg(0, -0.17, 0, 0.17, 0.12)        -- the cap
  pin_seg(0, 0, 0.28, 0, 0.16)            -- the body
  pin_seg(0.30, -0.24, 0.30, 0.24, 0.09)  -- the collar
  pin_seg(0.30, 0, 0.64, 0, 0.06)         -- the point
end

-- The patch bay: two jacks, a cable sagging between them.
local function icon_patchbay(dl, x, y, sz, col)
  local function P(u, v) return x + sz * u, y + sz * v end
  local r = sz * 0.13
  local ax, ay = P(0.24, 0.32); local bx, by = P(0.76, 0.32)
  ImGui.DrawList_AddCircle(dl, ax, ay, r, col, 12, math.max(1.0, sz * 0.08))
  ImGui.DrawList_AddCircle(dl, bx, by, r, col, 12, math.max(1.0, sz * 0.08))
  local c1x, c1y = P(0.24, 0.92); local c2x, c2y = P(0.76, 0.92)
  ImGui.DrawList_AddBezierCubic(dl, ax, ay + r, c1x, c1y, c2x, c2y, bx, by + r, col, math.max(1.2, sz * 0.09), 16)
end

-- An eyedropper: a squeeze bulb top right, a collar, and a glass tube
-- running down to its tip bottom left.
local function icon_dropper(dl, x, y, sz, col)
  local function P(u, v) return x + sz * u, y + sz * v end
  local bx, by = P(0.70, 0.30)
  ImGui.DrawList_AddCircleFilled(dl, bx, by, sz * 0.15, col, 12)
  local c1x, c1y = P(0.50, 0.38); local c2x, c2y = P(0.62, 0.50)
  ImGui.DrawList_AddLine(dl, c1x, c1y, c2x, c2y, col, math.max(1.5, sz * 0.11))
  local t1x, t1y = P(0.56, 0.44); local t2x, t2y = P(0.27, 0.73)
  ImGui.DrawList_AddLine(dl, t1x, t1y, t2x, t2y, col, math.max(1.2, sz * 0.09))
  local e1x, e1y = P(0.27, 0.73); local e2x, e2y = P(0.18, 0.82)
  ImGui.DrawList_AddLine(dl, e1x, e1y, e2x, e2y, col, math.max(1.0, sz * 0.05))
end

-- Action drawers: a window with one drawer along its top and one down
-- its left.
local function icon_drawers(dl, x, y, sz, col)
  local a, b = x + sz * 0.14, x + sz * 0.86
  local t, u = y + sz * 0.18, y + sz * 0.82
  ImGui.DrawList_AddRect(dl, a, t, b, u, col, 1.5, 0, 1.3)
  ImGui.DrawList_AddRectFilled(dl, a, t, b, t + sz * 0.17, col, 1.5)
  ImGui.DrawList_AddRectFilled(dl, a, t, a + sz * 0.2, u, col, 1.5)
end

W.ICONS = {
  drawers  = icon_drawers,
  dropper  = icon_dropper,
  lock     = function(dl, x, y, sz, col) icon_lock(dl, x, y, sz, col, false) end,
  unlock   = function(dl, x, y, sz, col) icon_lock(dl, x, y, sz, col, true) end,
  mono     = icon_mono,
  stereo   = icon_stereo,
  speaker  = icon_speaker,
  headphones = icon_headphones,
  bin      = icon_bin,
  tablet   = icon_tablet,
  tablet_on = icon_tablet_on,
  midi     = icon_midi,
  probe    = icon_probe,
  trimmer  = icon_trimmer,
  chain    = icon_chain,
  play_tri = icon_play,
  mixer    = icon_mixer,
  channel  = icon_channel,
  plus     = icon_plus,
  record   = icon_record,
  power    = icon_power,
  float    = icon_float,
  plugin_gui = icon_plugin_gui,
  plugin_crop = icon_plugin_crop,
  pin      = icon_pin,
  patchbay = icon_patchbay,
  menu     = icon_menu,
  -- A panel folds away to the left and opens out to the right: collapse
  -- points left, expand points right.
  collapse = function(dl, x, y, sz, col)
    if W.CHEVRONS_UPDOWN then icon_chevron_v(dl, x, y, sz, col, -1) else icon_chevron(dl, x, y, sz, col, 1) end
  end,
  expand   = function(dl, x, y, sz, col)
    if W.CHEVRONS_UPDOWN then icon_chevron_v(dl, x, y, sz, col, 1) else icon_chevron(dl, x, y, sz, col, -1) end
  end,
  collapse_all = function(dl, x, y, sz, col) icon_chevron2(dl, x, y, sz, col, -1) end,
  freeze       = icon_freeze,
  expand_all   = function(dl, x, y, sz, col) icon_chevron2(dl, x, y, sz, col,  1) end,
  prev     = function(dl, x, y, sz, col) icon_chevron(dl, x, y, sz, col,  1) end,
  next     = function(dl, x, y, sz, col) icon_chevron(dl, x, y, sz, col, -1) end,
  folder_full      = function(dl, x, y, sz, col) icon_folder(dl, x, y, sz, col, 0)   end,
  folder_collapsed = function(dl, x, y, sz, col) icon_folder(dl, x, y, sz, col, 0.5) end,
  folder_hidden    = function(dl, x, y, sz, col) icon_folder(dl, x, y, sz, col, 1)   end,
}

-- A compact dropdown field: the current choice, left-aligned, with a
-- caret at the right -- the same look as a panel's dropdown control,
-- sized to fit a strip. Returns true when clicked; the caller opens its
-- own popup.
function W.dropdown(ctx, id, text, x, y, w, h, tooltip)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local hovered = ImGui.IsItemHovered(ctx)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h,
    hovered and C.COL.knob_body_hi or C.COL.knob_body, 2.5)
  ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, C.COL.knob_ring, 2.5, 0, 1.0)

  local inner = w - 16
  local txt = text or ""
  local tw, th = ImGui.CalcTextSize(ctx, txt)
  local cut = tw > inner
  if cut then
    local n = #txt
    while n > 1 do
      n = n - 1
      local t = txt:sub(1, n) .. "."
      tw = ImGui.CalcTextSize(ctx, t)
      if tw <= inner then txt = t break end
    end
  end
  -- A knob-body fill on every faceplate, so the toggle's ink, made for that
  -- fill -- the panel's value ink goes dark on a light plate (aluminium).
  ImGui.DrawList_AddText(dl, x + 4, y + (h - th) * 0.5, C.COL.toggle_text, txt)
  local ax, ay = x + w - 6, y + h * 0.5 + 1
  ImGui.DrawList_AddTriangleFilled(dl, ax - 3, ay - 2, ax + 1, ay - 2, ax - 1, ay + 2,
    hovered and C.COL.icon_hot or U.with_alpha(C.COL.toggle_text, 0xa0))

  -- a name cut short shows in full on hover, when nothing else is said
  W.tip(ctx, id, tooltip or (cut and text) or nil, hovered, false)
  return pressed
end

-- A dashed "+" placeholder: the add-something tile at the end of a row.
-- Deliberately not styled as whatever it adds -- it isn't one yet.
-- Returns true when clicked.
function W.dashed_plus(ctx, id, w, h, tooltip)
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local hovered = ImGui.IsItemHovered(ctx)

  local col = hovered and C.COL.accent or C.COL.panel_border
  -- hand-drawn dashes: ImGui's rect has no dashed stroke
  local dash, gap = 5, 4
  local function dashed_h(yy)
    local px = x
    while px < x + w do
      ImGui.DrawList_AddLine(dl, px, yy, math.min(px + dash, x + w), yy, col, 1.0)
      px = px + dash + gap
    end
  end
  local function dashed_v(xx)
    local py = y
    while py < y + h do
      ImGui.DrawList_AddLine(dl, xx, py, xx, math.min(py + dash, y + h), col, 1.0)
      py = py + dash + gap
    end
  end
  dashed_h(y); dashed_h(y + h - 1); dashed_v(x); dashed_v(x + w - 1)

  local sz = math.max(8, math.min(18, h - 6, w - 6))
  icon_plus(dl, x + (w - sz) * 0.5, y + (h - sz) * 0.5, sz,
    hovered and C.COL.icon_hot or C.COL.icon)

  W.tip(ctx, id, tooltip, hovered, false)
  return pressed
end

-- A small icon button for the panel header. `on_col`, when the button is
-- lit, tints the background -- bypass goes amber, float goes blue -- so
-- the two states read differently at a glance without needing a label.
-- `ink`, when given, is the icon's colour regardless of state, for a
-- button sitting on a coloured background (a track-coloured header)
-- where the palette's icon colours can't be relied on to show up; its
-- hover highlight is then a translucent wash of the same ink.
function W.icon_button(ctx, id, icon, size, active, tooltip, on_col, ink)
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, size, size)
  local hovered = ImGui.IsItemHovered(ctx)

  local bg
  if ink and not active then
    bg = hovered and U.with_alpha(ink, 0x33) or nil
  else
    bg = active and (on_col or C.COL.accent)
                or (hovered and C.COL.knob_body_hi or nil)
  end
  if bg then
    ImGui.DrawList_AddRectFilled(dl, x, y, x + size, y + size, bg, 2.5)
  end

  local draw = W.ICONS[icon]
  if draw then
    local col = ink or (active and C.COL.icon_on
                               or (hovered and C.COL.icon_hot or C.COL.icon))
    draw(dl, x, y, size, col)
  end

  W.tip(ctx, id, tooltip, hovered, false)
  return pressed
end

-- The lamp power switch (Options), at the cursor: a square lamp, lit in
-- the accent while the plugin runs, a dark one while it's bypassed.
-- Returns pressed.
function W.power_lamp(ctx, id, size, on, tooltip)
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, size, size)
  local hovered = ImGui.IsItemHovered(ctx)
  local s = math.floor(size * 0.30 + 0.5)
  local cx, cy = x + size * 0.5, y + size * 0.5
  local col = on and C.COL.accent or C.COL.knob_ring
  if hovered then col = U.lighten(col, 0.15) end
  ImGui.DrawList_AddRectFilled(dl, cx - s, cy - s, cx + s, cy + s, col, 1.0)
  W.tip(ctx, id, tooltip, hovered, false)
  return pressed
end

-- The oversampling switch, at the cursor, `h` tall. Off, it's a quiet
-- "OS" in the icon colour. On, it's lit the way a locked padlock is: the
-- factor it runs at ("4x") in `bg` on a block of `fg` -- the foot's (or
-- header's) own text colour, which stands out on every faceplate -- so an
-- oversampled plugin can't be missed. `lit` is that factor (nil when it
-- isn't the one raising the rate); `faint` outlines "OS" in `fg` for
-- something oversampled from around it, or set to a rate REAPER already
-- runs at (see TS_CV_FXTree.os_state). Returns clicked, and the width.
local function os_text(lit) return lit and ("%dx"):format(lit) or "OS" end

function W.os_width(ctx, lit)
  W.push_small(ctx)
  local tw = ImGui.CalcTextSize(ctx, os_text(lit))
  W.pop_small(ctx)
  return math.floor(tw + 7)
end

function W.os_badge(ctx, id, lit, h, tooltip, fg, bg, faint)
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local txt = os_text(lit)
  local w = W.os_width(ctx, lit)
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local hovered = ImGui.IsItemHovered(ctx)
  W.push_small(ctx)
  local tw, th = ImGui.CalcTextSize(ctx, txt)
  local tx, ty = x + (w - tw) * 0.5, y + (h - th) * 0.5
  if lit then
    ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h,
      hovered and U.with_alpha(fg, 0xbb) or fg, 2.5)
    ImGui.DrawList_AddText(dl, tx, ty, bg, txt)
  else
    if hovered then ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, C.COL.knob_body_hi, 2.5) end
    if faint then ImGui.DrawList_AddRect(dl, x + 0.5, y + 0.5, x + w - 0.5, y + h - 0.5, fg, 2.5, 0, 1.0) end
    ImGui.DrawList_AddText(dl, tx, ty, faint and fg or (hovered and C.COL.icon_hot or C.COL.icon), txt)
  end
  W.pop_small(ctx)
  W.tip(ctx, id, tooltip, hovered, false)
  return pressed, w
end

-- The routing button.
--
-- Three lamps stacked in a column, the way REAPER's own routing button
-- carries them: parent/master send at the top, sends out in the middle,
-- receives in at the bottom. Drawn rather than iconified because each
-- line needs its own colour, which an icon glyph cannot give.
--
-- `leds` is { parent, sends, receives }. Returns true when clicked.
function W.route_button(ctx, id, w, h, leds, tooltip)
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local pressed = ImGui.InvisibleButton(ctx, id, w, h)
  local hovered = ImGui.IsItemHovered(ctx)

  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h,
    hovered and C.COL.knob_body_hi or C.COL.knob_body, 2.5)
  ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, C.COL.knob_ring, 2.5, 0, 1.0)

  local cols = { C.COL.route_parent, C.COL.route_send, C.COL.route_recv }
  local lw   = w - 7
  local lh   = 2
  local gap  = 2
  local top  = y + (h - (lh * 3 + gap * 2)) * 0.5
  for i = 1, 3 do
    local ly = top + (i - 1) * (lh + gap)
    -- An unlit lamp is drawn, not omitted: three slots that are always
    -- there say which one is missing, where two lines and a space only
    -- say "two of something".
    local col = leds[i] and cols[i] or C.COL.route_off
    ImGui.DrawList_AddRectFilled(dl, x + 3.5, ly, x + 3.5 + lw, ly + lh, col, 1.0)
  end

  W.tip(ctx, id, tooltip, hovered, false)
  return pressed
end

-- Rotated labels.
--
-- ImGui has no way to rotate text: the draw list takes glyphs at a
-- position and that is that. It CAN place an arbitrary image on an
-- arbitrary quad, though, so the label is rendered once into a LICE
-- bitmap, copied into an ImGui image, and drawn on a quad whose corners
-- are turned a quarter turn.
--
-- That needs js_ReaScriptAPI for the LICE and GDI calls. Without it, or
-- if any part of it raises, the stacked-letter version below still runs
-- and nothing here is tried again.
-- The images are drawn in white and tinted where they're drawn, so one
-- serves every colour. Each is attached to its context; dropped from
-- the cache it's detached too, or it would stay in memory for as long as
-- the window runs.
local rot_img, rot_n, rot_ok = {}, 0, nil
W.ROT_MAX = 400       -- images kept at most: past this the cache starts over

function W.clear_rot()
  for _, hit in pairs(rot_img) do
    if hit.img and hit.ctx and ImGui.Detach then pcall(ImGui.Detach, hit.ctx, hit.img) end
  end
  rot_img, rot_n = {}, 0
end

-- (for the tests: how many are kept; `retry` asks again whether it can)
function W._rot(retry) if retry then rot_ok = nil end return rot_n end

local function rot_usable()
  if rot_ok == nil then
    rot_ok = C.ROT_TEXT
      and reaper.JS_LICE_CreateBitmap  ~= nil
      and reaper.JS_LICE_CreateFont    ~= nil
      and reaper.JS_LICE_SetFontFromGDI ~= nil
      and reaper.JS_LICE_DrawText      ~= nil
      and reaper.JS_GDI_CreateFont     ~= nil
      and ImGui.CreateImageFromLICE    ~= nil
      and ImGui.DrawList_AddImageQuad  ~= nil
  end
  return rot_ok
end

-- One image per (window, text, size). Building one costs a bitmap, a
-- font and a texture upload, so doing it per frame would be absurd.
local function rot_build(ctx, text, px, w, h)
  local gdi = reaper.JS_GDI_CreateFont(px, 400, 0, 0, 0, 0, C.ROT_FONT)
  if not gdi then return nil end
  local font = reaper.JS_LICE_CreateFont()
  reaper.JS_LICE_SetFontFromGDI(font, gdi, "")
  reaper.JS_GDI_DeleteObject(gdi)

  -- (LICE's colours are 0xAARRGGBB: opaque white)
  reaper.JS_LICE_SetFontColor(font, 0xffffffff)

  local bm = reaper.JS_LICE_CreateBitmap(true, w, h)
  reaper.JS_LICE_Clear(bm, 0x00000000)
  reaper.JS_LICE_DrawText(bm, font, text, #text, 0, 0, w, h)

  -- CreateImageFromLICE copies the pixels, so the bitmap is ours to
  -- destroy immediately; the image is attached to the context so it
  -- survives until the cache drops it.
  local img = ImGui.CreateImageFromLICE(bm)
  reaper.JS_LICE_DestroyBitmap(bm)
  if reaper.JS_LICE_DestroyFont then reaper.JS_LICE_DestroyFont(font) end
  if img then ImGui.Attach(ctx, img) end
  return img
end

local function rot_get(ctx, text, px, w, h)
  local key = ("%s|%s|%d|%d"):format(tostring(ctx), text, px, w)
  local hit = rot_img[key]
  if hit ~= nil then return hit.img end
  if rot_n >= W.ROT_MAX then W.clear_rot() end

  local ok, img = pcall(rot_build, ctx, text, px, w, h)
  if not ok then
    -- One failure is enough: whatever is missing will still be missing
    -- next frame, and retrying sixty times a second to find that out
    -- would be its own bug.
    rot_ok = false
    return nil
  end
  rot_n = rot_n + 1
  rot_img[key] = { img = img, ctx = ctx }
  return img
end

-- Is vertical text turned (true), or stacked letters (false)?
function W.text_turns() return rot_usable() and true or false end

-- Text running down a narrow bar -- what a console does with a collapsed
-- strip. Returns the height used.
function W.vertical_text(ctx, dl, cx, y, text, col, max_h)
  text = (text or ""):upper():gsub("%s+", " ")
  if text == "" or max_h <= 4 then return 0 end

  if rot_usable() then
    -- Trimmed against the room down the bar, which for rotated text is
    -- measured along its WIDTH.
    local tw, th = ImGui.CalcTextSize(ctx, text)
    while tw > max_h and (utf8.len(text) or #text) > 1 do
      text = text:sub(1, (utf8.offset(text, -1) or #text) - 1)
      tw = ImGui.CalcTextSize(ctx, text .. "\u{2026}")
      if tw <= max_h then text = text .. "\u{2026}" break end
    end

    local px = math.max(6, math.floor(ImGui.GetFontSize(ctx) + 0.5))
    -- Generous: GDI's Arial is not ImGui's font, and a bitmap a little
    -- too wide costs transparent pixels while one too narrow clips.
    local bw = math.max(8, math.ceil(tw) + px)
    local bh = math.max(8, math.ceil(th) + 4)

    local img = rot_get(ctx, text, px, bw, bh)
    if img then
      -- A quarter turn. The image's top-left goes to the bottom-left of
      -- the destination and the rest follows round, which reads bottom
      -- to top; C.ROT_UP false sends it the other way.
      local x0, y0 = cx - bh * 0.5, y
      local x1, y1 = x0 + bh, y + bw
      -- (white, tinted to the colour asked for)
      if C.ROT_UP then
        ImGui.DrawList_AddImageQuad(dl, img,
          x0, y1,  x0, y0,  x1, y0,  x1, y1,  0, 0, 1, 0, 1, 1, 0, 1, col)
      else
        ImGui.DrawList_AddImageQuad(dl, img,
          x1, y0,  x1, y1,  x0, y1,  x0, y0,  0, 0, 1, 0, 1, 1, 0, 1, col)
      end
      return bw
    end
  end

  -- Stacked capitals, one per line: no rotation anywhere, and legible in
  -- a way a faked rotated bitmap font would not be.
  local _, line_h = ImGui.CalcTextSize(ctx, "X")
  line_h = line_h - 2
  local n = math.max(0, math.floor(max_h / line_h))
  local used = 0
  -- (a character at a time, not a byte: a dot or an accent is two)
  local chars = {}
  for _, c in utf8.codes(text) do chars[#chars + 1] = utf8.char(c) end
  for i = 1, math.min(#chars, n) do
    local ch = chars[i]
    if i == n and #chars > n then ch = "\u{2026}" end
    if ch ~= " " then
      local w = ImGui.CalcTextSize(ctx, ch)
      ImGui.DrawList_AddText(dl, cx - w * 0.5, y + used, col, ch)
    end
    used = used + line_h
  end
  return used
end

-- A child that BeginChild declined to draw.
--
-- ReaImGui keeps Dear ImGui's PRE-1.90 convention: EndChild is called
-- only when BeginChild returned true. The catch is that a culled child
-- then submits NO ITEM at all, so the parent's content bounds never grow
-- past it -- which breaks the SameLine after it, and, if the cursor was
-- moved by hand beforehand, ends the frame with
--
--   "Code uses SetCursorPos()/SetCursorScreenPos() to extend
--    window/parent boundaries. Please submit an item e.g. Dummy()"
--
-- ...raised from End, hundreds of lines from the child that caused it.
-- So a skipped child still occupies its space.
--
-- BUT: a BeginChild that returns false is not the no-op it looks like
-- either. It still runs ITS OWN item-placement bookkeeping before
-- bailing out -- cursor.x snaps back to the line start and cursor.y
-- advances by a full line (the child's own height plus item spacing),
-- exactly as if a normal item had just been placed and closed. That
-- happens BEFORE this is called, so by the time child_skipped runs,
-- the cursor is sitting one whole row below (and back at column 0 of)
-- where the caller explicitly parked it with SetCursorPos.
--
-- Dummy() has no position argument -- it always submits at the CURRENT
-- cursor. Call it there unmoved and it lands a second row's worth of
-- height below the first, and THAT doubled extent is what gets baked
-- into the window's content size (GetScrollMaxY), not just the single
-- row the caller asked for. On a horizontally-scrolled row where a
-- track's own strip only gets culled once it scrolls fully out of the
-- visible width, this is exactly what turns on a bogus vertical
-- scrollbar the moment a horizontal one appears: one stray culled child
-- is enough to double the row's registered height.
--
-- So the caller passes the (x, y) it set immediately before its
-- BeginChild call -- the position the child was actually meant to
-- occupy -- and this restores it before submitting the placeholder,
-- cancelling out BeginChild's own phantom advance.
function W.child_skipped(ctx, w, h, x, y)
  if x and y then ImGui.SetCursorPos(ctx, x, y) end
  ImGui.Dummy(ctx, math.max(0, w or 0), math.max(0, h or 0))
end

-- Before EndChild in a child whose drawing parks the cursor by hand
-- (SetCursorScreenPos) for its own buttons: the cursor back at the
-- start of what the child holds, so a last park past its items doesn't
-- end it on ImGui's "SetCursorPos ... to extend window/parent
-- boundaries" error. The start, not the window's corner: scrolled down
-- past content that has just got shorter, the corner is below the end of
-- it. Nothing is added to its size.
function W.park(ctx)
  local x, y = ImGui.GetWindowPos(ctx)
  local sx, sy = ImGui.GetCursorStartPos(ctx)
  if type(x) ~= "number" or type(sx) ~= "number" then return end
  ImGui.SetCursorScreenPos(ctx, x + sx, y + sy)
end

return W
