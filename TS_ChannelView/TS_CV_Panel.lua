-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_CV_Panel.lua -- one plugin's panel.

  Panels are a FIXED HEIGHT (they fill the window) and GROW IN COLUMNS:
  the number of rows falls out of the available height, controls flow down
  a column and wrap into a new one, and the panel gets wider. So a plugin
  with four assigned controls is a narrow strip and one with twenty is a
  wide block, and neither ever scrolls vertically -- the row of panels
  scrolls sideways instead.
--]]

local C   = require("TS_CV_Config")
local ED  = require("TS_CV_Edition")
local U   = require("TS_CV_Util")
local W   = require("TS_CV_Widgets")
local ST = require("TS_CV_Style")
local CT = require("TS_CV_Containers")
local T   = require("TS_CV_FXTree")
local M   = require("TS_CV_Mappings")
local TL  = ED.module("TS_CV_Tiles")
local FN  = ED.module("TS_CV_Finish")
local SC  = require("TS_CV_Steps")
local St  = require("TS_CV_State")
local RQ  = require("TS_CV_ReaEQ")
local EQP = ED.module("TS_CV_EQPanel")
local TR  = ED.module("TS_CV_Trimmer")
local AF  = require("TS_CV_AutoFloat")
local TRP = ED.module("TS_CV_TrimmerPanel")
local FB  = require("TS_CV_FXButtons")
local RC  = require("TS_CV_ReaComp")
local CP  = ED.module("TS_CV_CompPanel")
local RP  = ED.module("TS_CV_RolePanel")
local MP  = ED.module("TS_CV_MapPanel")
local VU  = ED.module("TS_CV_VU")
local CK  = require("TS_CV_ColourPick")
local TP  = require("TS_CV_Taps")
local ML  = require("TS_CV_MidiLearn")
local PU  = require("TS_CV_PresetUI")
local Tr  = require("TS_CV_Trace")
local MD  = require("TS_CV_Mod")
local MR  = require("TS_CV_ModRack")

local P   = {}
local ImGui
-- (Pro, with the TS_FXFrame extension: a plugin's own window in its panel)
P.PW = ED.module("TS_CV_PluginWindow")
-- (...and its links, in a strip under it: TS_CV_PluginLinks)
P.PL = ED.module("TS_CV_PluginLinks")
local panel_at = {}

-- (Pro's modules, the canvases, Trimmer and finishes, only when they're
-- there: TS_CV_Edition)
function P.attach(imgui)
  ImGui = imgui; PU.attach(imgui); require("TS_CV_GainCheck").attach(imgui)
  for _, m in ipairs({ EQP, CP, MP, RP, TRP, FN, VU, P.PW, P.PL }) do if m then m.attach(imgui) end end
end
-- Whether `key` is a plugin with a panel of its own (Pro): ReaEQ, ReaComp,
-- the Trimmer. Without Pro, each is an ordinary plugin's panel.
-- (their Standard layout; another of theirs is a normal one: TS_CV_ReaFX)
local function own_eq(key) return EQP ~= nil and require("TS_CV_ReaFX").own_eq(key) end
local function own_rc(key) return CP ~= nil and require("TS_CV_ReaFX").own_comp(key) end
-- (the Trimmer's Standard layout; another of its layouts is a normal one)
local function own_trim(key) return TR ~= nil and TR.is(key) and select(2, M.split_variant(key)) == nil end
P.own_eq, P.own_rc, P.own_trim = own_eq, own_rc, own_trim
-- the layout each own panel (ReaEQ, ReaComp, the Trimmer) was last drawn
-- with, for its size (P.own_w, P.width)
local own_layout = {}
-- a layout's canvas, when there's Pro to draw it
-- The canvas drawn beside a layout's controls: none when its EQ canvas is
-- drawn in its curve controls instead (M.has_curve).
local function canvas_of(layout)
  local cv = MP ~= nil and layout and layout.canvas or nil
  if cv and cv.kind == "eq" and M.has_curve(layout) then return nil end
  return cv
end
P.canvas_of = canvas_of

-- An expanded panel's foot: the layout lock at its left, and the preset
-- bar (TS_CV_PresetUI, View > Preset bar) when that's on. It's always
-- there, for the lock. Its height comes off the body, so everything that
-- sizes the body -- the row count, the grid, the meters, the EQ canvas --
-- asks here.
-- The header's and foot's height in a panel's layout: none while Visual
-- Options auto-hides them (they're drawn over the body then, while the
-- pointer is on the panel).
function P.footer_h() return C.HIDE_FOOT and 0 or C.FOOTER_H end
function P.head_h() return C.HIDE_HEAD and 0 or C.HEADER_H end
P.hover = {}    -- fx GUID -> { head, foot }: the pointer was over where they go, last frame
-- A tile (P.TILE, set while the TCP window's overview draws its short
-- rows): the name down a tab at the left instead of a header, and a
-- canvas layout's canvas the whole body, its controls over its left side
-- on a fade
P.TILE = nil
-- (P.NO_HEAD, a tile a row tall: no header even under the pointer; its
-- tab does what the header's name does)
P.NO_HEAD = nil
function P.tab_w() return C.S(14) end
P.TILE_GRAPH = 120   -- the least of a tile's canvas showing past its controls
P.type_half = {} -- a dual knob's or XY pad's id -> which half a value is being typed for
-- A draw-list splitter for a panel (`key`), split into n channels. Kept,
-- since a new one every frame trips ReaImGui's limit on short-lived
-- objects; made again when ReaImGui has let it go (unused for a frame).
-- One for each window the panel is drawn in (ChannelView's row; P.SITE a
-- pop-out window's own; P.PREVIEW the Edit layout window's): a splitter
-- keeps to the window it was made in, and ReaImGui stops the script on
-- one used in another, even inside a pcall.
P.SITE = nil
local splitters = {}
function P.split(dl, n, key)
  local k = key .. ":" .. (P.SITE or "") .. (P.PREVIEW and ":ed" or "")
  local sp = splitters[k]
  if not (sp and ImGui.ValidatePtr(sp, "ImGui_DrawListSplitter*")) then
    for old, o in pairs(splitters) do
      if not ImGui.ValidatePtr(o, "ImGui_DrawListSplitter*") then splitters[old] = nil end
    end
    sp = ImGui.CreateDrawListSplitter(dl)
    splitters[k] = sp
  end
  ImGui.DrawListSplitter_Split(sp, n)
  return sp
end

-- ---------------------------------------------------------------------
-- geometry
-- ---------------------------------------------------------------------
-- One layout pass, used by BOTH the width calculation and the draw. Computing
-- columns separately for each would risk the two disagreeing, which would put
-- controls outside their own panel border; dividers make that easy to get
-- wrong, so there is exactly one place that decides.

-- How many rows fit in a panel of `panel_h`.
function P.rows_for(panel_h)
  -- Top and bottom pads differ: the grid starts tight under the header
  -- so a cell's name line isn't pushed down, and keeps the full pad at
  -- the bottom.
  local body_h = panel_h - P.head_h() - P.footer_h() - C.GRID_TOP_PAD - C.PANEL_PAD
  return math.max(C.MIN_ROWS, math.floor(body_h / C.CELL_H))
end

-- Places every control, returning:
--   rows     how many rows the grid has
--   items    { ctl, x, y, w, h, sx, sw } -- x, y offsets from the grid
--            origin in pixels; w, h the control's size in half-cells (see
--            below); sx, sw the column it sits in, in pixels
--   rules    x offsets of vertical dividers, in the same space
--   width    total width of the grid, dividers included
--   height   how far down the grid actually reaches, for the rules
--   gaps     { x, w } for every divider's gap
--   spacers  { ctl, x, y, w, h, sx, sw } for every half_gap in column flow:
--            not controls, but they have a place, and can have a background
--   sections { x, w, by } for every section a divider gave a style to
--            (an inset, or its own faceplate, behind it) --
--            x and w in the grid's space, `by` the divider; the items
--            in it carry `sec`, the index into this list
--
-- THE HALF-CELL GRID. Everything is placed in half-cells, half a CELL_W
-- across and half a CELL_H down. A control is a block of them: an
-- ordinary one 2 x 2 (one whole cell), a half_gap 2 x 1, and the sizes
-- in C.SIZES whatever they say. A control too tall for the panel is
-- drawn at the ordinary size instead.
-- With every control 2 x 2 each one lands on a whole cell --
-- dev/TS_CV_LayoutFixture.lua holds reference positions for a set of
-- layouts, and TS_CV_Test.lua checks them all.
--
-- A DIVIDER SPLITS THE PANEL INTO SECTIONS. Each section is laid out
-- independently in its own block of columns, so whatever follows a divider
-- always begins a new column -- no matter how the previous section ended,
-- whether it filled its last column or left gaps in it. That's the whole
-- point of a divider: "this group is finished, a new one starts here."
--
-- A "fader" SPLITS THE PANEL THE SAME WAY, but claims the column between
-- the two sections for itself, at the panel's full height, rather than
-- leaving a rule-only gap.
--
-- COLUMN FLOW (down, then across) runs a cursor down a strip of columns.
-- A control goes where the cursor is if it fits in the half-rows left,
-- otherwise the strip is finished and a new one starts to its right. A
-- strip is as wide as its widest control, and narrower controls in it are
-- centred. A half_gap only moves the cursor down half a row -- the way
-- some hardware staggers its knobs -- and one that doesn't fit what's
-- left of a strip starts the next strip, spent for nothing there.
--
-- A GRID (Grid= in the layout) is placed where it says instead: see
-- "grids" below.

-- `n` half-cells across, or down, in pixels: a whole number whenever it
-- is one, so an ordinary layout's positions stay whole pixels.
local function hx(n) local v = n * C.CELL_W / 2; return math.tointeger(v) or v end
local function hy(n) local v = n * C.CELL_H / 2; return math.tointeger(v) or v end

-- How many half-cells a control takes, across and down, in a panel of
-- `half_rows` half-rows. Faders and dividers aren't placed in a section
-- and never ask. Knobs and stepped knobs come in every size, toggles in
-- small and ordinary. A dropdown shown as buttons (P.button_span) also
-- answers "buttons" third, so the panel knows to draw it that way; one
-- whose buttons won't fit the panel's height is an ordinary dropdown.
-- A step button's own lamps (Lit: Pattern), for W.button_row's
-- opts.pattern: their names, colours, and what each choice lights.
function P.step_pattern(ctl)
  if not (ctl.buttons == "step" and ctl.litp and ctl.pat and #ctl.pat.leds > 0) then return nil end
  local p = { names = {}, cols = {}, bits = ctl.pat.lit or {} }
  for i, e in ipairs(ctl.pat.leds) do p.names[i] = e.name or ""; p.cols[i] = W.lit_col(e.col) end
  return p
end
function P.button_span(ctl)
  if ctl.type ~= "combo" or not ctl.buttons or not ctl.nbtn then return nil end
  local n = ctl.nbtn
  if ctl.buttons == "step" then
    -- lamps 12 px apart: down its side (with their names, two cells
    -- wide), across its top, or in a column over it
    local m = P.step_pattern(ctl) and #ctl.pat.leds or n
    if ctl.leds == "none" then return 2, 2 end
    if ctl.leds == "over" then return math.max(2, math.ceil((m * 12 + 8) / (C.CELL_W / 2))), 2 end
    local wide = (ctl.ledn == false) and 2 or 4
    if ctl.leds == "column" then
      return wide, math.max(2, math.ceil((W.LABEL_H + C.LABEL_GAP + m * 12 + 26) / (C.CELL_H / 2)))
    end
    return wide, math.max(2, math.ceil((W.LABEL_H + C.LABEL_GAP + m * 12 + 4) / (C.CELL_H / 2)))
  end
  if ctl.buttons == "across" then return math.max(2, n), 2 end
  if ctl.buttons == "grid" then
    local cols, rows = C.button_grid(n)
    return math.max(2, cols), math.ceil((rows + 1) / 2)
  end
  return 2, math.ceil((n + 1) / 2)
end

-- Where a fader goes (its Shape<n>, TS_CV_Mappings.shape_of):
--   "column"  vertical and full height: it splits the sections, a column
--             wide or half of one
--   "band"    horizontal and full length: from where it lands to the
--             panel's right edge (place_flow)
--   "block"   any other: placed among the controls like a knob, its
--             length in rows (or columns) and its thickness
function P.fader_kind(ctl)
  if ctl.type ~= "fader" then return nil end
  if ctl.dir == "h" then return ctl.len and "block" or "band" end
  return ctl.len and "block" or "column"
end

-- A fader's thickness in half-cells.
local function fader_thick(ctl) return ctl.thin and 1 or 2 end
P.fader_thick = fader_thick

-- A knob's height at 100%, from what it shows (W.knob in a frame): its
-- name unless hidden, its dial, and under it its value line unless the
-- value's inside (a medium one with numbers round it has none) or the
-- end numbers when it has them. A small one: its dial alone. nil for
-- what isn't a knob.
local function is_knob(ctl) return ctl.type == nil or ctl.type == "knob" or ctl.type == "stepped" end
P.is_knob = is_knob
function P.knob_px(ctl)
  if not is_knob(ctl) then return nil end
  local sz = C.SIZES[ctl.size or "medium"] or C.SIZES.medium
  local ui = C.UI or 1
  local r = math.floor(sz.d / ui + 0.5) * 0.5
  if ctl.size == "small" then return r * 2 end
  local lh, gap, th = 11, 5, math.floor(C.METER_FONT / ui + 0.5)
  local nb = ctl.noname and 0 or (lh + gap)
  local large = ctl.size == "large" or ctl.size == "xl"
  -- (a layout control has no numbers round it)
  local sc = M.scale_kind(ctl) ~= nil and not ctl.virtual and not (ctl.img and not ctl.img.nums)
  local value = not ctl.vin and (large or not sc) and ctl.scale ~= "blank"
  local cy = nb + r
  if sc then
    local r1 = W.mark_reach(r)
    if ctl.size == "xl" then cy = math.max(cy, (ctl.noname and 0 or lh) - 1 + r1 + 1 + th) end
    return cy + r1 * 0.7072 + 1 + th + (value and 13 or 0)
  end
  return cy + r + (value and 14 or 0)
end

-- How many units of `unit` px (at 100%) a knob's height takes, a couple
-- of px short allowed for
function P.knob_units(ctl, unit)
  if ctl.type == "dual" then return P.dual_units(ctl, unit) end
  local px = P.knob_px(ctl)
  return px and math.max(1, math.ceil((px - 2) / unit)) or nil
end

-- A concentric knob's: its name, the knob, its values, but never taller
-- than its size's cell (shorter with its name hidden or Nothing under it)
function P.dual_units(ctl, unit)
  local sz = (ctl.size == "large" or ctl.size == "xl") and C.SIZES[ctl.size] or C.SIZES.medium
  local ui = C.UI or 1
  local nb = ctl.noname and 0 or (11 + 5)
  local px = nb + math.floor(sz.d / ui + 0.5) + 4 + ((ctl.scale ~= "blank") and 14 or 0)
  local full = math.ceil((C.CELL_H / ui) * sz.h * 0.5 / unit - 0.01)
  return math.max(1, math.min(full, math.ceil((px - 2) / unit)))
end

-- After a change to what a knob on a grid shows (`old`: a copy of it
-- before): its place shorter or taller by as much as that takes
function P.knob_reframe(c, old)
  -- a button, button row or dropdown on a grid: a quarter cell shorter
  -- with its name hidden, taller again shown (Edit layout's refit too)
  if c.at and (c.type == "toggle" or c.type == "combo") and c.type == old.type
     and (c.noname or false) ~= (old.noname or false) then
    local at = c.at
    c.at = { c = at.c, r = at.r, w = at.w, h = math.max(2, at.h + (c.noname and -1 or 1)) }
    return
  end
  local function k(o) return is_knob(o) or o.type == "dual" end
  if not (c.at and k(c) and k(old)) then return end
  local u = C.CELL_H / (C.UI or 1) / 4
  local a, b = P.knob_units(old, u), P.knob_units(c, u)
  if a and b and a ~= b then
    local at = c.at
    c.at = { c = at.c, r = at.r, w = at.w, h = math.max(2, b, at.h + b - a) }
  end
end

function P.cell_size(ctl, half_rows)
  if ctl.type == "fader" then
    local t = fader_thick(ctl)
    if ctl.dir == "h" then return (ctl.len or 2) * 2, t, "hfader" end
    return t, math.min(half_rows, (ctl.len or 2) * 2), "vfader"
  end
  -- an XY pad: 2 or 3 columns by 2 or 3 rows, no taller than the panel
  if ctl.type == "xy" then
    local pw, ph = M.pad_dims(ctl)
    return pw * 2, math.min(half_rows, ph * 2), "xy"
  end
  -- a visualiser: the room a grid gave it, or else four cells by two (a
  -- filter strip by one)
  if ctl.type == "vis" then
    local a = ctl.at
    local w, h = 8, (ctl.vis and ctl.vis.kind == "fstrip") and 2 or 4
    if a then w, h = math.max(2, math.ceil(a.w / 2)), math.max(1, math.ceil(a.h / 2)) end
    return w, math.min(half_rows, h), "vis"
  end
  -- an act button (a Trimmer's Auto, Listen): the room a grid gave it, or
  -- else a cell by half a cell
  if ctl.type == "act" then
    local a = ctl.at
    local w, h = 2, 1
    if a then w, h = math.max(1, math.ceil(a.w / 2)), math.max(1, math.ceil(a.h / 2)) end
    return w, math.min(half_rows, h), "act"
  end
  -- a VU meter: the room a grid gave it, or else two cells by one and a half
  if ctl.type == "vu" then
    local a = ctl.at
    local w, h = 4, 3
    if a then w, h = math.max(2, math.ceil(a.w / 2)), math.max(2, math.ceil(a.h / 2)) end
    return w, math.min(half_rows, h), "vu"
  end
  -- words and an EQ curve: the room a grid gave them, or else a curve
  -- four cells by two, words as wide as they are
  if ctl.type == "curve" or ctl.type == "text" or ctl.type == "image" then
    local a, w, h = ctl.at
    if a then
      w, h = math.max(2, math.ceil(a.w / 2)), math.max(1, math.ceil(a.h / 2))
    elseif ctl.type == "curve" or ctl.type == "image" then
      w, h = (ctl.type == "image") and 4 or 8, (ctl.type == "image") and 2 or 4
    else
      w, h = math.max(2, math.ceil((#(ctl.label or "") * 7 + 8) / hx(1))), (ctl.size == "large") and 2 or 1
    end
    return w, math.min(half_rows, h), ctl.type
  end
  local bw, bh = P.button_span(ctl)
  if bw and bh <= half_rows then return bw, bh, "buttons" end
  -- a dropdown: one to four cells wide (Size<n>)
  if ctl.type == "combo" then return M.combo_cells(ctl) * 2, 2 end
  if ctl.type == "half_gap" then return 2, 1 end
  local sizable = ctl.type == nil or ctl.type == "knob" or ctl.type == "stepped"
    or (ctl.type == "dual" and ctl.size ~= "small")
    or (ctl.type == "toggle" and ctl.size == "small")
  local sz = sizable and ctl.size and C.SIZES[ctl.size]
  -- a knob: as tall as what it shows takes
  local kh = (is_knob(ctl) or ctl.type == "dual") and P.knob_units(ctl, C.CELL_H / (C.UI or 1) / 2)
  if sz and sz.h <= half_rows then return sz.w, kh or sz.h end
  if kh and kh <= half_rows then return 2, kh end
  return 2, 2
end

-- The size a placed item is drawn at, from the half-cells it was given:
-- "small", "large", or nil for the ordinary one (which is also what a
-- size too tall for the panel was given instead).
function P.item_size(item)
  -- a knob: its own size, unless it was given a medium's width instead
  local c = item.ctl
  if c and (is_knob(c) or c.type == "dual") and c.size and C.SIZES[c.size] and item.w == C.SIZES[c.size].w then
    return (c.size ~= "medium") and c.size or nil
  end
  -- (a medium knob stays one in a short place: one with nothing under it
  -- and no name over it is a small one's height)
  if c and is_knob(c) and not c.size then return nil end
  for _, k in ipairs(C.SIZE_LIST) do
    local sz = C.SIZES[k]
    if k ~= "medium" and item.w == sz.w and item.h == sz.h then return k end
  end
  return nil
end

-- A divider's section style: "inset" for a recessed panel
-- behind the section after it, "plate" for that section on a faceplate of
-- its own (the plate's key in its colour field), or nil.
function P.section_style(div)
  if div.style == "inset" then return "inset" end
  if div.style == "plate" and C.plate_of(div.cap) then return "plate", C.plate_of(div.cap) end
  return nil
end

-- What makes two sections look the same: the style, the faceplate, its
-- finish and flake. Neighbouring sections that match join into one.
function P.section_key(div)
  local kind, pl = P.section_style(div)
  if not kind then return nil end
  return kind .. "|" .. (kind == "plate" and div.cap or "") .. "|"
         .. (P.fin_k(M.part_finish(kind, pl, div.finish, div.brush), div.fink) or "")
         .. (M.part_metal(kind, div.metal) and "|m" or "")
         .. (M.corners_of(div.corners) and ("|" .. div.corners) or "")
end

-- A control's own background (Back<n>): "inset", or a faceplate key.
function P.back_style(back)
  if back == "inset" then return "inset" end
  local pl = back and C.plate_of(back)
  if pl then return "plate", pl end
  return nil
end

local function place_column(sec, x0, half_rows, items, spacers)
  local cx, cy, sw, deepest = 0, 0, 0, 0
  local strip = {}
  local function close_strip()
    for _, it in ipairs(strip) do
      if it.w < sw then it.x = it.x + hx(sw - it.w) / 2 end
      -- the whole column it sits in, for its background (full width)
      it.sx, it.sw = x0 + hx(cx), hx(sw)
    end
    strip = {}
    cx, cy, sw = cx + sw, 0, 0
  end
  for _, ctl in ipairs(sec) do
    local w, h, kind = P.cell_size(ctl, half_rows)
    if cy + h > half_rows then close_strip() end
    if ctl.type ~= "half_gap" then
      local it = { ctl = ctl, x = x0 + hx(cx), y = hy(cy), w = w, h = h, kind = kind }
      items[#items + 1] = it
      strip[#strip + 1] = it
      if cy + h > deepest then deepest = cy + h end
    elseif spacers then
      -- not a control, but it has a place (and maybe a background): kept
      -- aside so the panel can give it one and a right-click
      local sp = { ctl = ctl, x = x0 + hx(cx), y = hy(cy), w = w, h = h }
      spacers[#spacers + 1] = sp
      strip[#strip + 1] = sp
    end
    cy = cy + h
    if w > sw then sw = w end
  end
  local width = cx + sw
  close_strip()
  return hx(width), deepest
end

-- A panel with faders placed among its controls (any but a
-- full-height column fader), or an XY pad: MERGED-CELL FLOW. The same down-then-across
-- strips as place_column, always in list order -- a control never goes
-- back into an earlier gap -- but a fader takes every cell it covers when
-- it's placed, like merged cells in a spreadsheet, and whatever comes
-- after skips those cells: below it in its own column, then above, below
-- or between in the columns it runs into. An across fader runs over
-- dividers (the rule stops at its edges), and so does an XY pad wider
-- than a column; everything else still starts a
-- new column at one. A half-width control goes beside a half-width one
-- before it if it's the same height (a row of them, a graphic EQ); any
-- other control after one starts below it. A full-length across fader
-- runs from where it lands to the panel's right edge, at least two
-- columns. Everything is worked in half-cells first and turned into
-- pixels at the end, once every divider's place is known.
local function place_flow(controls, half_rows, rows)
  local DW = C.DIVIDER_W
  local occ, fulls, bounds, cuts = {}, {}, {}, {}
  local placed, secs = {}, {}
  local function free(c, r, w, h)
    if r < 0 or r + h > half_rows then return false end
    for i = c, c + w - 1 do
      local col = occ[i]
      if col then for j = r, r + h - 1 do if col[j] then return false end end end
    end
    for _, f in ipairs(fulls) do
      if c + w > f.c and r < f.r + f.h and f.r < r + h then return false end
    end
    return true
  end
  local function take(c, r, w, h)
    for i = c, c + w - 1 do
      occ[i] = occ[i] or {}
      for j = r, r + h - 1 do occ[i][j] = true end
    end
  end
  local cs, sw, cy, strip, prev = 0, 0, 0, {}, nil
  local function close()
    for _, it in ipairs(strip) do it.sc, it.ssw = cs, sw end
    cs, sw, cy, strip, prev = cs + sw, 0, 0, {}, nil
  end
  local sec = { c0 = 0, first = 1 }
  for li, ctl in ipairs(controls) do
    if ctl.type == "divider" then
      if #strip > 0 then close() end
      sec.c1, sec.last = cs, #placed
      secs[#secs + 1] = sec
      bounds[#bounds + 1] = { b = cs, no_rule = ctl.no_rule }
      sec = { c0 = cs, first = #placed + 1, by = ctl }
    else
      local w, h, kind = P.cell_size(ctl, half_rows)
      local k = P.fader_kind(ctl)
      if k == "column" then h = half_rows end
      local full = k == "band"
      if full then w = 4; kind = "hfader" end
      h = math.min(h, half_rows)
      local pc, pr, pair
      -- half-width beside the half-width one before it
      if w == 1 and prev and prev.w == 1 and prev.h == h and prev.c == cs and not prev.pair
         and free(cs + 1, prev.r, 1, h) then
        pc, pr, pair = cs + 1, prev.r, true
        prev.pair = true
      end
      local guard = 0
      while not pc do
        for r = cy, half_rows - h do
          if free(cs, r, w, h) then pc, pr = cs, r break end
        end
        if not pc then
          guard = guard + 1
          if guard > 400 then pc, pr = cs, 0 break end
          -- an empty strip that can't take it (spans in the way): skip a column
          if #strip == 0 then cs, cy = cs + 2, 0 else close() end
        end
      end
      -- across faders and XY pads take cells to their right: merged cells
      local span = (kind == "hfader" or kind == "xy") or nil
      if full then fulls[#fulls + 1] = { c = pc, r = pr, h = h } else take(pc, pr, w, h) end
      local it = { ctl = ctl, c = pc, r = pr, w = w, h = h, kind = kind, span = span, full = full or nil,
                   pair = pair or nil, spacer = ctl.type == "half_gap" or nil }
      placed[#placed + 1] = it
      strip[#strip + 1] = it
      local used = span and 2 or (pc - cs + w)
      if used > sw then sw = used end
      if pr + h > cy then cy = pr + h end
      prev = it
    end
  end
  if #strip > 0 then close() end
  sec.c1, sec.last = cs, #placed
  secs[#secs + 1] = sec

  -- how many half-columns across, and the full-length faders' lengths
  local total, deepest = cs, 0
  for _, it in ipairs(placed) do
    if it.full then total = math.max(total, it.c + 4)
    else total = math.max(total, it.c + it.w) end
    -- a half-gap is room, not a control: it never makes the panel deeper
    if not it.spacer and it.r + it.h > deepest then deepest = it.r + it.h end
  end
  for _, it in ipairs(placed) do if it.full then it.w = total - it.c end end

  -- pixels: a half-column's left edge, past every divider gap at or before
  -- it; a span's right edge, past the gaps inside it
  local function left(c)
    local n = 0
    for _, g in ipairs(bounds) do if g.b <= c then n = n + 1 end end
    return hx(c) + DW * n
  end
  local function right(c)
    local n = 0
    for _, g in ipairs(bounds) do if g.b < c then n = n + 1 end end
    return hx(c) + DW * n
  end
  local items, spacers, rules, gaps, styled = {}, {}, {}, {}, {}
  for _, it in ipairs(placed) do
    local x = left(it.c)
    local out = { ctl = it.ctl, x = x, y = hy(it.r), w = it.w, h = it.h, kind = it.kind }
    if it.span then
      out.pw = right(it.c + it.w) - x
      out.sx, out.sw = x, out.pw
    else
      local ssw = it.ssw or it.w
      if not it.pair and it.w < ssw and it.c == it.sc then out.x = x + hx(ssw - it.w) / 2 end
      out.sx, out.sw = left(it.sc or it.c), hx(ssw)
    end
    it.out = out
    if it.spacer then spacers[#spacers + 1] = out else items[#items + 1] = out end
  end
  -- the dividers: their gaps, their rules, where an across fader crosses
  local per = {}
  for _, g in ipairs(bounds) do
    per[g.b] = (per[g.b] or 0) + 1
    local n = 0
    for _, o in ipairs(bounds) do if o.b < g.b then n = n + 1 end end
    local gx = hx(g.b) + DW * (n + per[g.b] - 1)
    gaps[#gaps + 1] = { x = gx, w = DW }
    if not g.no_rule then
      local rx = gx + DW * 0.5
      rules[#rules + 1] = rx
      local cut = {}
      for _, it in ipairs(placed) do
        if it.span and it.c < g.b and g.b < it.c + it.w then
          cut[#cut + 1] = { hy(it.r) - 3, hy(it.r + it.h) + 3 }
        end
      end
      if #cut > 0 then cuts[#rules] = cut end
    end
  end
  -- sections a divider styled, joined to the one before when they match
  -- and only a divider apart
  for _, s in ipairs(secs) do
    if s.by and P.section_style(s.by) and s.c1 > s.c0 then
      local x = left(s.c0)
      local w = right(s.c1) - x
      local prev = styled[#styled]
      if prev and math.abs(prev.x + prev.w + DW - x) < 0.5
         and P.section_key(prev.by) == P.section_key(s.by) then
        prev.w = x + w - prev.x
      else
        styled[#styled + 1] = { x = x, w = w, by = s.by }
      end
      for k = s.first, s.last do placed[k].out.sec = #styled end
    end
  end
  return { rows = rows, items = items, rules = rules, rule_cuts = cuts, width = left(total),
           sections = styled, gaps = gaps, spacers = spacers,
           height = math.max(1, math.min(half_rows, deepest)) * (C.CELL_H * 0.5) }
end

P.place_flow = place_flow   -- for the tests: it must agree with the strips

-- A layout without a grid, down then across in `rows` rows.
local function layout_flow(controls, rows)
  -- a page break has no place in it (a list that still has them, from a
  -- caller that didn't go through P.pages, lays out as if they weren't
  -- there), and nor has a grid's section
  for _, ctl in ipairs(controls) do
    if ctl.type == "page" or ctl.type == "section" then
      local rest = {}
      for _, c in ipairs(controls) do
        if c.type ~= "page" and c.type ~= "section" then rest[#rest + 1] = c end
      end
      controls = rest
      break
    end
  end
  local half_rows = rows * 2
  -- faders placed among the controls: merged-cell flow (place_flow);
  -- anything else is laid out in sections and strips
  for _, ctl in ipairs(controls) do
    local k = P.fader_kind(ctl)
    if k == "block" or k == "band" or ctl.type == "xy" then return place_flow(controls, half_rows, rows) end
  end
  local items, rules = {}, {}

  -- split the control list at dividers and faders; a leading, trailing
  -- or doubled one simply yields an empty section in between, which
  -- costs that splitter's own space and no columns of section content.
  -- `splitters[n]` is the control that opened sections[n+1].
  local sections, splitters, cur = {}, {}, {}
  for _, ctl in ipairs(controls) do
    if ctl.type == "divider" or P.fader_kind(ctl) == "column" then
      sections[#sections + 1] = cur
      splitters[#splitters + 1] = ctl
      cur = {}
    else
      cur[#cur + 1] = ctl
    end
  end
  sections[#sections + 1] = cur

  local x, deepest = 0, 0
  local styled, gaps, spacers = {}, {}, {}
  for si, sec in ipairs(sections) do
    if si > 1 then
      local sp = splitters[si - 1]
      if sp.type == "fader" then
        -- full height always: a fader isn't capped by `deepest`, it sets it
        local t = fader_thick(sp)
        items[#items + 1] = { ctl = sp, x = x, y = 0, w = t, h = half_rows, sx = x, sw = hx(t) }
        if half_rows > deepest then deepest = half_rows end
        x = x + hx(t)
      else
        -- The gap is unconditional -- a no-rule divider still ends the
        -- column and opens the same C.DIVIDER_W space, it just adds no
        -- entry to `rules`, so the draw side has nothing to draw for it.
        if not sp.no_rule then
          rules[#rules + 1] = x + C.DIVIDER_W * 0.5
        end
        gaps[#gaps + 1] = { x = x, w = C.DIVIDER_W }
        x = x + C.DIVIDER_W
      end
    end
    local first = #items + 1
    local w, d = place_column(sec, x, half_rows, items, spacers)
    -- a section styled by the divider in front of it
    local sp = splitters[si - 1]
    if sp and sp.type == "divider" and P.section_style(sp) and w > 0 then
      -- the same style as the section just before, only a divider apart:
      -- one section, across the divider
      local prev = styled[#styled]
      if prev and math.abs(prev.x + prev.w + C.DIVIDER_W - x) < 0.5
         and P.section_key(prev.by) == P.section_key(sp) then
        prev.w = x + w - prev.x
      else
        styled[#styled + 1] = { x = x, w = w, by = sp }
      end
      for k = first, #items do items[k].sec = #styled end
    end
    x = x + w
    if d > deepest then deepest = d end
  end

  return { rows = rows, items = items, rules = rules, width = x, sections = styled, gaps = gaps,
           spacers = spacers,
           height = math.max(1, math.min(half_rows, deepest)) * (C.CELL_H * 0.5) }
end

-- ---------------------------------------------------------------------
-- grids
-- ---------------------------------------------------------------------
-- A GRID is a layout that says where everything goes (Grid= and At<n>,
-- TS_CV_Mappings), in quarter cells: an ordinary knob is 4 x 4, a small
-- one 4 x 2, a large one 6 x 6. A line runs from one corner of the grid
-- to another, any way, and is only that; a section is a group, a rectangle round what's
-- on it, with a background or none; empty space is a gap. A control
-- smaller than its place sits in the middle of it.
--
-- It's drawn as it is wherever it fits. Where it doesn't (ChannelView
-- shorter than it, a rack column narrower) it FLOWS, unless the layout is
-- locked, when it scrolls instead. It flows in UNITS: each section (with
-- what's on it), and the controls on no section, taken a run at a time in
-- reading order. A unit that fits keeps its own arrangement and only
-- moves; one that doesn't is laid out afresh, its section's background
-- stretched round it. In ChannelView they go down then across, a unit too
-- tall laid out down then across in the rows there are, as a layout
-- without a grid is; in the rack across then down, a unit too wide laid
-- out across then down. A line on no section, between two units, is
-- drawn between them still; any other line on no section isn't.

-- where each panel's grid was last drawn, on screen (TS_CV_GridEditor)
P.grid_at = {}

local function qx(n) local v = n * C.CELL_W / 4; return math.tointeger(v) or v end
local function qy(n) local v = n * C.CELL_H / 4; return math.tointeger(v) or v end
local function half(n) local v = n / 2; return math.tointeger(v) or v end
P.qx, P.qy = qx, qy

-- Whether a list of controls is a grid's: any of them has a place on one.
function P.is_grid(controls)
  for _, c in ipairs(controls or {}) do if c.at then return true end end
  return false
end

-- A grid's size in quarter cells: its Grid line (carried on the list as
-- `grid`), or as far as anything on it reaches.
function P.grid_size(controls)
  local g = controls.grid
  local cols, rows = g and g.cols or 0, g and g.rows or 0
  for _, c in ipairs(controls) do
    local a = c.at
    if a then
      local _, _, c1, r1 = M.at_box(a)
      cols, rows = math.max(cols, c1), math.max(rows, r1)
    end
  end
  return math.ceil(cols), math.ceil(rows)
end

-- The height a panel's grid has, inside its header, foot and padding.
local function grid_room(panel_h)
  return panel_h - P.head_h() - P.footer_h() - C.GRID_TOP_PAD - C.PANEL_PAD
end

local function new_out()
  return { items = {}, rules = {}, segs = {}, sections = {}, gaps = {}, spacers = {}, texts = {}, curves = {}, images = {} }
end

-- Puts control `ctl` at c, r, w by h quarter cells (dx, dy pixels on):
-- a control as an item, a divider as a line, a section as a rectangle.
-- Faders, XY pads and dropdowns shown as buttons fill their place; any
-- other control is its own size in the middle of it (a dropdown takes
-- the place's width).
local STRETCH = { vfader = true, hfader = true, xy = true, buttons = true, vu = true, vis = true }
local function put(out, ctl, c, r, w, h, dx, dy)
  local x, y = dx + qx(c), dy + qy(r)
  x, y = math.tointeger(x) or x, math.tointeger(y) or y
  local t = ctl.type
  if t == "divider" then
    if not ctl.no_rule then
      -- from one end to the other, any way
      out.segs[#out.segs + 1] = { x1 = x, y1 = y, x2 = x + qx(w), y2 = y + qy(h), col = C.edge_rgba(ctl.edge) }
    end
    return
  end
  if t == "text" then
    out.texts[#out.texts + 1] = { x = x, y = y, w = qx(w), h = qy(h), by = ctl }
    return
  end
  if t == "image" then
    out.images[#out.images + 1] = { x = x, y = y, w = qx(w), h = qy(h), by = ctl }
    return
  end
  if t == "curve" then
    out.curves[#out.curves + 1] = { x = x, y = y, w = qx(w), h = qy(h), by = ctl }
    return
  end
  if t == "section" then
    if P.section_style(ctl) or C.edge_rgba(ctl.edge) then
      out.sections[#out.sections + 1] = { x = x, y = y, w = qx(w), h = qy(h), by = ctl }
    end
    return
  end
  if t == "page" or t == "blank" or t == "half_gap" then return end
  local nw, nh, kind = P.cell_size(ctl, 80)
  if t == "fader" then kind = (w > h) and "hfader" or "vfader" end
  local it = { ctl = ctl, x = x, y = y, w = half(w), h = half(h), kind = kind,
               sx = x, sw = qx(w), sy = y, sh = qy(h) }
  if kind == "hfader" or kind == "xy" then
    it.pw = qx(w)
  elseif kind == "buttons" then
    -- half a cell tall: just the buttons, their name in the tooltip (as a
    -- dropdown's box; a step button decides for itself)
    if h <= 2 and ctl.buttons ~= "step" then it.short = true end
  elseif not STRETCH[kind] then
    -- (a dropdown or a button as wide as its place)
    if t == "toggle" and not ctl.img then it.w = half(w)
    elseif t ~= "combo" then it.x = x + half(qx(w) - hx(nw)); it.w = nw end
    -- a dropdown in a place half a cell tall: short, its box without its name
    if t == "combo" and h <= 2 then nh, it.short = 1, true end
    -- a button in a place half a cell tall: the button alone, filling it
    -- (its name on it, as a small one has)
    if t == "toggle" and h <= 2 then nh = 1 end
    -- three quarters of a cell: a dropdown or a button, its name and its
    -- box, nothing kept under it
    if (t == "combo" or (t == "toggle" and ctl.size ~= "small")) and h == 3 and not ctl.buttons then nh = 1.5 end
    -- in its place: at the top unless it says otherwise (Place<n>)
    local spare = qy(h) - hy(nh)
    if spare < 0 or ctl.place == "centre" then it.y = y + half(spare)
    elseif ctl.place == "bottom" then it.y = y + spare
    else it.y = y end
    it.h = nh
    -- a knob: its whole place is its frame (W.knob places what it shows)
    if is_knob(ctl) then it.y, it.fh = y, qy(h) end
  end
  out.items[#out.items + 1] = it
end

-- The finished layout: each item on a faceplate section takes its inks
-- (the topmost one its middle is in), and the items go in the list's
-- order, which is how the panel finds each one's control.
local function finish(out, controls, width, height)
  for _, it in ipairs(out.items) do
    local mx, my = it.sx + it.sw / 2, (it.sy or it.y) + (it.sh or hy(it.h)) / 2
    for si = #out.sections, 1, -1 do
      local sc = out.sections[si]
      -- (an outline alone gives what's on it no inks of its own)
      if P.section_style(sc.by) and mx >= sc.x and mx <= sc.x + sc.w and my >= sc.y and my <= sc.y + sc.h then
        it.sec = si break
      end
    end
  end
  local idx = {}
  for i, c in ipairs(controls) do idx[c] = i end
  table.sort(out.items, function(a, b) return (idx[a.ctl] or 0) < (idx[b.ctl] or 0) end)
  out.width, out.height = width, math.max(height, 1)
  out.rows = math.max(1, math.ceil(height / C.CELL_H - 0.01))
  out.grid = true
  return out
end

-- `adj`: places anchoring moved or stretched (P.anchored), by control,
-- and the rows they come to
local function place_grid(controls, adj, adj_rows, adj_cols)
  local out = new_out()
  for _, c in ipairs(controls) do
    local a = (adj and adj[c]) or c.at
    if a then put(out, c, a.c, a.r, a.w, a.h, 0, 0) end
  end
  local cols, rows = P.grid_size(controls)
  return finish(out, controls, qx(adj_cols or cols), qy(adj_rows or rows))
end

-- ANCHORS: a grid in a panel taller or shorter (Anchor<n>, c.anchor),
-- wider or narrower (AnchorX<n>, c.anchor_x) than it. "b" / "r", the
-- bottom / right: the item keeps its distance from that edge, moving out
-- as the panel grows and back in as it shrinks -- past its place, as far
-- as what's before it allows. "tb" / "lr", both edges: a canvas-like item
-- (a visualiser, an EQ curve, a VU meter, a picture or a section)
-- stretches with the panel, growing and shrinking down to its least;
-- anything else takes it as "b" / "r". Everything anchored on an axis
-- moves by the same amount, so a group at the edge keeps its shape.
-- Returns the changed places by control and the rows and columns they
-- come to, or nil when nothing is anchored. `room`, `room_w`: the panel's
-- room for the grid in quarter cells (nil: that axis as it is).
P.ANCHOR_STRETCH = { vis = true, curve = true, vu = true, image = true, section = true }
function P.anchor_min_h(c)
  if c.type == "vis" then return (c.vis and c.vis.kind == "fstrip") and 3 or 4 end
  if c.type == "curve" then return 4 end
  if c.type == "vu" then return 5 end
  if c.type == "section" then return 2 end
  return 1
end
-- each axis: the item's start and size in `at`, its anchor's field, the
-- values that move it and stretch it, the least that stretches
local AXES = {
  y = { pos = "r", size = "h", key = "anchor", move = { b = true, tb = true }, both = "tb", least = function(c) return P.anchor_min_h(c) end },
  x = { pos = "c", size = "w", key = "anchor_x", move = { r = true, lr = true }, both = "lr", least = function(c) return P.anchor_min_w(c) end },
}
function P.anchor_min_w(c)
  if c.type == "vis" or c.type == "curve" then return 8 end
  if c.type == "vu" then return 2 end
  if c.type == "section" or c.type == "image" then return 4 end
  return 1
end
-- how far the axis's anchored items go: `room` less the grid's own size,
-- held back (shrinking) by the stretched items' least and by what's before
-- each moving item (across the axis from it, overlapping it)
local function anchor_shift(controls, ax, room, size)
  local A = AXES[ax]
  local function stretches(c) return c[A.key] == A.both and P.ANCHOR_STRETCH[c.type] end
  local function moves(c) return A.move[c[A.key] or ""] and not stretches(c) end
  local d = room - size
  if d >= 0 then return d, stretches, moves end
  for _, c in ipairs(controls) do
    local a = c.at
    if a and stretches(c) then d = math.max(d, math.min(0, A.least(c) - a[A.size])) end
  end
  local function box(o)
    local c0, r0, c1, r1 = M.at_box(o.at)
    if ax == "y" then return r0, r1, c0, c1 end
    return c0, c1, r0, r1
  end
  for _, c in ipairs(controls) do
    if c.at and moves(c) then
      local p0, _, q0, q1 = box(c)
      local top = 0
      for _, o in ipairs(controls) do
        if o ~= c and o.at and not moves(o) then
          local op0, op1, oq0, oq1 = box(o)
          if stretches(o) then op1 = op0 + math.min(A.least(o), op1 - op0) end
          if oq0 < q1 - 1e-6 and oq1 > q0 + 1e-6 and op1 <= p0 + 1e-6 then top = math.max(top, op1) end
        end
      end
      d = math.max(d, top - p0)
    end
  end
  return math.min(d, 0), stretches, moves
end
function P.anchored(controls, room, room_w)
  local any = false
  for _, c in ipairs(controls) do
    if c.at and ((room and (c.anchor == "b" or c.anchor == "tb"))
                 or (room_w and (c.anchor_x == "r" or c.anchor_x == "lr"))) then any = true; break end
  end
  if not any then return nil end
  local cols, rows = P.grid_size(controls)
  local shift = {}
  if room then shift.y = { anchor_shift(controls, "y", room, rows) } end
  if room_w then shift.x = { anchor_shift(controls, "x", room_w, cols) } end
  local adj, ext_r, ext_c = {}, 0, 0
  for _, c in ipairs(controls) do
    local a = c.at
    if a then
      local na
      for ax, sh in pairs(shift) do
        local d, stretches, moves = sh[1], sh[2], sh[3]
        local A = AXES[ax]
        if d ~= 0 and (stretches(c) or moves(c)) then
          na = na or { c = a.c, r = a.r, w = a.w, h = a.h }
          if stretches(c) then na[A.size] = a[A.size] + d else na[A.pos] = a[A.pos] + d end
        end
      end
      if na then adj[c] = na end
      local _, _, c1, r1 = M.at_box(na or a)
      ext_r, ext_c = math.max(ext_r, r1), math.max(ext_c, c1)
    end
  end
  -- (the grid's own size when growing, its far edge when shrinking; not
  -- rounded up: a grid filling the room exactly mustn't scroll)
  local g = controls.grid or {}
  if not room or room >= rows then ext_r = math.max(ext_r, g.rows or 0) end
  if not room_w or room_w >= cols then ext_c = math.max(ext_c, g.cols or 0) end
  if not room then ext_r = math.max(ext_r, rows) end
  if not room_w then ext_c = math.max(ext_c, cols) end
  return adj, ext_r, ext_c
end

-- What a grid flows in (see "grids" above): its units, and its lines on
-- no section. A unit is a section not inside another, with what's on it
-- -- the sections inside it, and the controls and lines whose middle is
-- -- or a control on no section. Each: { sec, list, c0, r0, c1, r1 (what
-- it reaches), ic0 .. ir1 (what its controls reach), ctls (its controls) }
-- in quarter cells.
local function within(o, s)
  return o.c >= s.c and o.r >= s.r and o.c + o.w <= s.c + s.w and o.r + o.h <= s.r + s.h
end
local function units_of(controls)
  local secs, order = {}, {}
  for i, c in ipairs(controls) do
    order[c] = i
    if c.at and c.type == "section" then secs[#secs + 1] = c end
  end
  -- a section inside another (the earlier of two the same) is on it
  local function host(c)
    local best
    for _, s in ipairs(secs) do
      if s ~= c then
        local a, sa = c.at, s.at
        local on
        if c.type == "section" then
          on = within(a, sa) and not (within(sa, a) and order[s] > order[c])
        else
          local mx, my = a.c + a.w / 2, a.r + a.h / 2
          on = mx >= sa.c and mx <= sa.c + sa.w and my >= sa.r and my <= sa.r + sa.h
        end
        if on and (not best or within(best.at, sa)) then best = s end
      end
    end
    return best
  end
  local function outermost(s)
    local h = host(s)
    while h do s = h; h = host(s) end
    return s
  end
  local units, by_sec, loose = {}, {}, {}
  for _, c in ipairs(controls) do
    if c.at and c.type ~= "page" then
      local top = (c.type == "section") and outermost(c) or (host(c) and outermost(host(c)))
      if top then
        local u = by_sec[top]
        if not u then u = { sec = top, list = {} }; by_sec[top] = u; units[#units + 1] = u end
        u.list[#u.list + 1] = c
      elseif c.type == "divider" then
        loose[#loose + 1] = c
      else
        units[#units + 1] = { list = { c } }
      end
    end
  end
  local huge = math.huge
  for _, u in ipairs(units) do
    u.c0, u.r0, u.c1, u.r1 = huge, huge, -huge, -huge
    u.ic0, u.ir0, u.ic1, u.ir1 = huge, huge, -huge, -huge
    u.ctls = {}
    for _, c in ipairs(u.list) do
      local a = c.at
      local b0, b1, b2, b3 = M.at_box(a)
      u.c0, u.r0 = math.min(u.c0, b0), math.min(u.r0, b1)
      u.c1, u.r1 = math.max(u.c1, b2), math.max(u.r1, b3)
      if c.type ~= "divider" and c.type ~= "section" then
        u.ctls[#u.ctls + 1] = c
        u.ic0, u.ir0 = math.min(u.ic0, a.c), math.min(u.ir0, a.r)
        u.ic1, u.ir1 = math.max(u.ic1, a.c + a.w), math.max(u.ir1, a.r + a.h)
      end
    end
  end
  return units, loose
end
P.units_of = units_of   -- for the tests

-- The units in `order` (by column, or by row), the controls on no section
-- that come one after another made one: { c0 .. r1, list, ctls, sec }.
local function runs(units, by_row)
  table.sort(units, function(p, q)
    if by_row then return p.r0 < q.r0 or (p.r0 == q.r0 and p.c0 < q.c0) end
    return p.c0 < q.c0 or (p.c0 == q.c0 and p.r0 < q.r0)
  end)
  local out, run = {}, nil
  for _, u in ipairs(units) do
    if u.sec then out[#out + 1] = u; run = nil
    else
      if not run then
        run = { list = {}, ctls = {}, c0 = u.c0, r0 = u.r0, c1 = u.c1, r1 = u.r1,
                ic0 = u.c0, ir0 = u.r0, ic1 = u.c1, ir1 = u.r1 }
        out[#out + 1] = run
      end
      local c = u.list[1]
      run.list[#run.list + 1] = c; run.ctls[#run.ctls + 1] = c
      run.c0, run.r0 = math.min(run.c0, u.c0), math.min(run.r0, u.r0)
      run.c1, run.r1 = math.max(run.c1, u.c1), math.max(run.r1, u.r1)
      run.ic0, run.ir0, run.ic1, run.ir1 = run.c0, run.r0, run.c1, run.r1
    end
  end
  return out
end

-- A line on no section between units p and q, p's right edge to q's left
-- (or, `down`, p's foot to q's top), and a line to draw: whether there is.
local function line_between(loose, p, q, down)
  for _, d in ipairs(loose) do
    local a = d.at
    if not d.no_rule then
      if not down and a.w == 0 and a.c >= p.c1 - 0.5 and a.c <= q.c0 + 0.5 then return true end
      if down and a.h == 0 and a.r >= p.r1 - 0.5 and a.r <= q.r0 + 0.5 then return true end
    end
  end
  return false
end

-- A unit as it is, its top left corner at x, y.
local function put_unit(out, u, x, y)
  for _, c in ipairs(u.list) do
    local a = c.at
    put(out, c, a.c, a.r, a.w, a.h, x - qx(u.c0), y - qy(u.r0))
  end
end

-- A unit's background, round what its controls came to (l, r, t, b: the
-- section's margins round them on the grid).
local function unit_back(out, u, x, y, w, h)
  if u.sec and (P.section_style(u.sec) or C.edge_rgba(u.sec.edge)) then
    out.sections[#out.sections + 1] = { x = x, y = y, w = w, h = h, by = u.sec }
  end
end

-- A control a grid has no place for yet (one added in Edit Parameters)
-- goes on a new row under it, left to right; the place is kept.
local SKIP_NEW = { divider = true, section = true, page = true, blank = true, half_gap = true }
local function place_new(controls)
  local cols, rows = P.grid_size(controls)
  local x, y, lh = 0, rows, 0
  for _, c in ipairs(controls) do
    if not c.at and not SKIP_NEW[c.type] then
      local w, h = P.cell_size(c, 80)
      w, h = w * 2, h * 2
      if x > 0 and x + w > math.max(cols, 16) then x, y, lh = 0, y + lh, 0 end
      c.at = { c = x, r = y, w = w, h = h }
      x, lh = x + w, math.max(lh, h)
    end
  end
end

-- Too tall for ChannelView: see "grids" above.
local function flow_tall(controls, panel_h)
  local avail, fit_rows = grid_room(panel_h), P.rows_for(panel_h)
  local units, loose = units_of(controls)
  local out, GX, GY = new_out(), qx(1), qy(1)
  local x, y, colw, width, deepest = 0, 0, 0, 0, 0
  local seps, prev = {}, nil
  local function place(u, w, h)
    if y > 0 and y + h > avail + 0.5 then
      x, y, colw = x + colw + GX, 0, 0
      if prev and line_between(loose, prev, u) then seps[#seps + 1] = x - GX / 2 end
    elseif y > 0 and prev and line_between(loose, prev, u, true) then
      out.segs[#out.segs + 1] = { x1 = x, y1 = y - GY / 2, x2 = x + math.max(colw, w), y2 = y - GY / 2 }
    end
    local px, py = x, y
    y, colw = y + h + GY, math.max(colw, w)
    width, deepest = math.max(width, x + w), math.max(deepest, py + h)
    prev = u
    return px, py
  end
  for _, u in ipairs(runs(units)) do
    local h = qy(u.r1 - u.r0)
    if h <= avail + 0.5 then
      local px, py = place(u, qx(u.c1 - u.c0), h)
      put_unit(out, u, px, py)
    elseif #u.ctls > 0 then
      -- too tall: down then across, in the rows there are
      table.sort(u.ctls, function(p, q) return p.at.c < q.at.c or (p.at.c == q.at.c and p.at.r < q.at.r) end)
      local lay = layout_flow(u.ctls, fit_rows)
      local sa = u.sec and u.sec.at
      local l = sa and math.max(0, qx(u.ic0 - sa.c)) or 0
      local r = sa and math.max(0, qx(sa.c + sa.w - u.ic1)) or 0
      local px, py = place(u, l + lay.width + r, lay.height)
      for _, it in ipairs(lay.items) do
        it.sx = (it.sx or it.x) + px + l
        it.x = it.x + px + l
        it.y = it.y + py
        if it.sy then it.sy = it.sy + py end
        it.sec = nil
        out.items[#out.items + 1] = it
      end
      unit_back(out, u, px, py, l + lay.width + r, lay.height)
    end
  end
  for _, sx in ipairs(seps) do out.segs[#out.segs + 1] = { x1 = sx, y1 = 0, x2 = sx, y2 = deepest } end
  return finish(out, controls, width, deepest)
end

-- Places a grid in a column `avail_w` wide, as the rack does (see "grids"
-- above), or nil for a list that isn't a grid. Locked, or narrow enough,
-- it's the grid as it is.
function P.layout_w(controls, avail_w, lock, panel_h)
  if not P.is_grid(controls) then return nil end
  place_new(controls)
  local cols = P.grid_size(controls)
  -- (items anchored moved or stretched to the column's width, and to the
  -- panel's height when it's given)
  local room
  if panel_h then room = grid_room(panel_h) / qy(1) end
  local adj, arows, acols = P.anchored(controls, room, avail_w / qx(1))
  if adj and (lock or qx(acols) <= avail_w + 0.5) then return place_grid(controls, adj, arows, acols) end
  if lock or qx(cols) <= avail_w + 0.5 then return place_grid(controls) end
  local units, loose = units_of(controls)
  local out, GX, GY = new_out(), qx(1), qy(1)
  local x, y, band_h, width, height = 0, 0, 0, 0, 0
  local prev = nil
  local function new_band()
    if x > 0 then y, x, band_h = y + band_h + GY, 0, 0 end
  end
  for _, u in ipairs(runs(units, true)) do
    local w, h = qx(u.c1 - u.c0), qy(u.r1 - u.r0)
    if w <= avail_w + 0.5 then
      if x > 0 and x + GX + w > avail_w + 0.5 then new_band() end
      if x > 0 then
        if prev and line_between(loose, prev, u) then
          out.segs[#out.segs + 1] = { x1 = x + GX / 2, y1 = y, x2 = x + GX / 2, y2 = y + h }
        end
        x = x + GX
      end
      put_unit(out, u, x, y)
      x, band_h = x + w, math.max(band_h, h)
      width, height = math.max(width, x), math.max(height, y + h)
    elseif #u.ctls > 0 then
      -- too wide: across then down
      new_band()
      local per = math.max(1, math.floor((avail_w + 0.5) / qx(1)))
      local cx, cy, lh, used = 0, 0, 0, 0
      table.sort(u.ctls, function(p, q) return p.at.r < q.at.r or (p.at.r == q.at.r and p.at.c < q.at.c) end)
      for _, c in ipairs(u.ctls) do
        local a = c.at
        if cx > 0 and cx + a.w > per then cy, cx, lh = cy + lh, 0, 0 end
        put(out, c, cx, cy, a.w, a.h, 0, y)
        cx, lh = cx + a.w, math.max(lh, a.h)
        used = math.max(used, cx)
      end
      local bh = qy(cy + lh)
      unit_back(out, u, 0, y, qx(used), bh)
      width, height = math.max(width, qx(used)), math.max(height, y + bh)
      y, x, band_h = y + bh + GY, 0, 0
    end
    prev = u
  end
  return finish(out, controls, width, height)
end

-- A tile's canvas without free words (they're for the full panel; its
-- buttons and controls keep theirs): C.CANVAS_QUIET while it's drawn,
-- which the canvases' free text heeds (TS_CV_CompPanel small_text and the
-- rest); what a handle reads is in its tip
local function hush(on)
  C.CANVAS_QUIET = on or nil
  if not on then C.CANVAS_LOUD = nil end
end
P.hush = hush

-- A grid too tall for a panel `panel_h` tall, with short forms (TS_CV_
-- Mappings FORMS, each a layout of its own): form k only once the panel
-- is down to k rows of controls (under k + 1; the whole grid, scrolling
-- or flowing, until then), its tallest such form that fits, else under 2
-- rows its shortest, reading the rest through to the layout; the layout
-- itself when the whole grid fits, it has no forms, or in the rack. The
-- same table while the form is.
local form_views = setmetatable({}, { __mode = "k" })
-- (a form's height: its k rows, or what's on it when that's more; rows
-- left empty under that don't count)
local function form_rows(f, k)
  local _, ext = P.grid_size({ grid = { cols = 0, rows = 0 }, table.unpack(f.controls) })
  return math.min(f.grid and f.grid.rows or ext, math.max(ext, 4 * k))
end
function P.form_layout(layout, panel_h)
  if P.RACK or not (layout and layout.forms and layout.grid) or M.is_form(layout) then return layout end
  local room = grid_room(panel_h)
  local _, rows = P.grid_size(layout.controls or {})
  if qy(rows) <= room + 0.5 then return layout end
  local pick, least
  for j = #M.FORMS, 1, -1 do
    local k = M.FORMS[j]
    local f = layout.forms[k]
    if f and f.controls then
      least = k
      if not pick and room + 0.5 < qy(4 * (k + 1)) and qy(form_rows(f, k)) <= room + 0.5 then pick = k end
    end
  end
  pick = pick or (room + 0.5 < qy(8) and least) or nil
  if not pick then return layout end
  local per = form_views[layout]
  if not per then per = {}; form_views[layout] = per end
  local v, f = per[pick], layout.forms[pick]
  if not v or v._c ~= f.controls or v._g ~= f.grid then
    v = M.form_of(layout, pick)
    v._c, v._g = f.controls, f.grid
    -- (drawn without its empty rows at the foot: the same controls, in
    -- the same order, on a grid that much shorter)
    local fr = form_rows(f, pick)
    if f.grid and fr < f.grid.rows then
      local g = { cols = f.grid.cols, rows = fr }
      local fc = { table.unpack(f.controls) }
      fc.grid = g
      rawset(v, "grid", g)
      rawset(v, "controls", fc)
    end
    per[pick] = v
  end
  return v
end

-- Places a list of controls in a panel `panel_h` tall: a grid where it
-- says, flowing when it doesn't fit (or as it is, scrolling, when locked:
-- `lock`); anything else down then across in the rows the panel has, or
-- in a locked layout's own (`lock` is its Lock=<rows>).
-- (`avail_w`, optional: the width the grid has, for its items anchored
-- across)
function P.layout(controls, panel_h, lock, avail_w)
  if P.is_grid(controls) then
    place_new(controls)
    local _, rows = P.grid_size(controls)
    local room = grid_room(panel_h)
    -- (anchored items moved or stretched to the panel's size first)
    local room_w
    if avail_w then room_w = avail_w / qx(1) end
    local adj, arows, acols = P.anchored(controls, room / qy(1), room_w)
    if adj then
      if lock or qy(arows) <= room + 0.5 then return place_grid(controls, adj, arows, acols) end
    elseif lock or qy(rows) <= room + 0.5 then return place_grid(controls) end
    return flow_tall(controls, panel_h)
  end
  return layout_flow(controls, lock or P.rows_for(panel_h))
end

-- Makes a layout without a grid into one, as it's arranged now in `rows`
-- rows: every control where it is (whatever its Show rule says now), each
-- divider a line down the middle of its gap (a quarter cell), the section
-- a divider styled a rectangle of its own, and a gap with a background
-- a section; gaps themselves go. Each page is a grid of its own. Returns
-- true when it made one.
local function section_from(src, style, cap, at)
  return { param = -1, type = "section", label = "", style = style, cap = cap, brush = src.brush,
           finish = src.finish, fink = src.fink, metal = src.metal, corners = src.corners, at = at }
end
function P.to_grid(layout, rows)
  if not layout or layout.grid then return false end
  local all = layout.controls or {}
  local pages = P.pages(all)
  local lists = { all }
  if pages then
    lists = {}
    for i, pg in ipairs(pages) do lists[i] = pg.controls end
  end
  local after, instead, cols, deep = {}, {}, 0, 0
  for _, list in ipairs(lists) do
    local lay = layout_flow(list, rows)
    local gaps = lay.gaps or {}
    local function u(x)
      local n = 0
      for _, g in ipairs(gaps) do if g.x + g.w <= x + 0.5 then n = n + 1 end end
      return math.floor((x - n * C.DIVIDER_W) / qx(1) + 0.5) + n
    end
    local function v(y) return math.floor(y / qy(1) + 0.5) end
    local hu = math.max(1, v(lay.height))
    local function gap_back(it)
      local c = it.ctl
      local kind = P.back_style(c.back)
      local sec = kind and section_from(c, kind, kind == "plate" and c.back or nil,
        { c = u(it.sx or it.x), r = v(it.y), w = u((it.sx or it.x) + (it.sw or hx(it.w))) - u(it.sx or it.x), h = it.h * 2 })
      instead[c] = sec or false
    end
    for _, it in ipairs(lay.items) do
      local c = it.ctl
      if c.type == "blank" or c.type == "half_gap" then
        gap_back(it)
      else
        local w = it.pw and (u(it.x + it.pw) - u(it.x)) or it.w * 2
        c.at = { c = u(it.x), r = v(it.y), w = w, h = it.h * 2 }
        if c.type == "knob" or c.type == "stepped" or c.type == "toggle" or c.type == "dual" then
          c.size = P.item_size(it)
        end
      end
    end
    for _, sp in ipairs(lay.spacers or {}) do gap_back(sp) end
    local k = 0
    for _, c in ipairs(list) do
      if c.type == "divider" then
        k = k + 1
        local g = gaps[k]
        if g then c.at = { c = u(g.x) + 0.5, r = 0, w = 0, h = hu } end
      end
    end
    for _, sc in ipairs(lay.sections or {}) do
      local d = sc.by
      local sec = section_from(d, d.style, d.cap, { c = u(sc.x), r = 0, w = u(sc.x + sc.w) - u(sc.x), h = hu })
      after[d] = after[d] or {}
      table.insert(after[d], sec)
    end
    cols, deep = math.max(cols, u(lay.width)), math.max(deep, hu)
  end
  local out = {}
  for _, c in ipairs(all) do
    if instead[c] ~= nil then
      if instead[c] then out[#out + 1] = instead[c] end
    else
      if c.type == "divider" then
        c.style, c.cap, c.brush, c.finish, c.metal, c.corners = nil, nil, nil, nil, nil, nil
        c.fink = nil
      end
      out[#out + 1] = c
      for _, sec in ipairs(after[c] or {}) do out[#out + 1] = sec end
    end
  end
  -- what the dividers kept together (each column of controls between
  -- them) a section, with no background unless it had one: it flows as
  -- one, as it did
  local grouped, page = {}, {}
  local function close_page()
    local cuts, seen = {}, {}
    for _, c in ipairs(page) do
      if c.type == "divider" and c.at and not seen[c.at.c] then seen[c.at.c] = true; cuts[#cuts + 1] = c.at.c end
    end
    table.sort(cuts)
    if #cuts > 0 then
      local blocks = {}
      for i = 1, #cuts + 1 do blocks[i] = { c0 = math.huge, r0 = math.huge, c1 = -math.huge, r1 = -math.huge } end
      for _, c in ipairs(page) do
        local a = c.at
        if a and c.type ~= "divider" and c.type ~= "section" then
          local k = 1
          while k <= #cuts and a.c + a.w / 2 > cuts[k] do k = k + 1 end
          local b = blocks[k]
          b.c0, b.r0 = math.min(b.c0, a.c), math.min(b.r0, a.r)
          b.c1, b.r1 = math.max(b.c1, a.c + a.w), math.max(b.r1, a.r + a.h)
        end
      end
      for _, b in ipairs(blocks) do
        local has = b.c0 < math.huge
        for _, c in ipairs(page) do
          local a = c.at
          if has and c.type == "section" and a and a.c <= b.c0 and a.r <= b.r0
             and a.c + a.w >= b.c1 and a.r + a.h >= b.r1 then has = false end
        end
        if has then
          grouped[#grouped + 1] = { param = -1, type = "section", label = "",
            at = { c = b.c0, r = b.r0, w = b.c1 - b.c0, h = b.r1 - b.r0 } }
        end
      end
    end
    page = {}
  end
  local final = {}
  for _, c in ipairs(out) do
    if c.type == "page" then
      close_page()
      for _, g in ipairs(grouped) do final[#final + 1] = g end
      grouped = {}
    else
      page[#page + 1] = c
    end
    final[#final + 1] = c
  end
  close_page()
  for _, g in ipairs(grouped) do final[#final + 1] = g end
  out = final
  layout.grid = { cols = math.max(1, cols), rows = deep }
  -- locked to start with: shown as it is, scrolling where it doesn't fit
  -- (unlocked, from the padlock or the grid editor, it flows)
  if not layout.lock then layout.lock = math.max(1, math.ceil(deep / 4)) end
  out.grid = layout.grid
  layout.controls = out
  return true
end

-- ---------------------------------------------------------------------
-- pages
-- ---------------------------------------------------------------------
-- A "page" control is a page break: what follows it, up to the next
-- break, is a page of its own, and the panel shows one page at a time
-- with a tab strip under its header. Controls before the first break are
-- page 1. Dividers inside a page split its columns as usual.
-- Returns a list of { label, cap, controls, ctl }, or nil when the layout
-- has no break (an ordinary, unpaged panel); a leading break's empty
-- first page is dropped.
function P.pages(controls)
  local pages, cur, any = {}, { controls = {} }, false
  for i, ctl in ipairs(controls or {}) do
    if ctl.type == "page" then
      any = true
      pages[#pages + 1] = cur
      cur = { label = ctl.label, cap = ctl.cap, controls = {}, ctl = ctl, idx = i }
    else
      cur.controls[#cur.controls + 1] = ctl
    end
  end
  pages[#pages + 1] = cur
  if not any then return nil end
  if #pages[1].controls == 0 and not pages[1].ctl then table.remove(pages, 1) end
  for i, pg in ipairs(pages) do pg.n = i; pg.controls.grid = controls and controls.grid end
  return pages
end

-- A page's tab text: its name, else its number.
function P.page_label(pg)
  return (pg.label and pg.label ~= "") and pg.label or tostring(pg.n)
end

-- About how wide the tab strip needs to be: the panel is never narrower
-- than its strip. P.width has no context to measure text with, so this
-- is a guess by character count until the strip has been drawn once,
-- after which its measured width (per set of tab names) is used instead.
local TAB_PAD_X, TAB_GAP = 8, 2
local strip_measured = {}   -- joined tab names -> width the strip needed
local function tab_strip_key(pages)
  local t = {}
  for i, pg in ipairs(pages) do t[i] = P.page_label(pg) end
  return table.concat(t, "\n")
end
local function tab_strip_est(pages)
  local m = strip_measured[tab_strip_key(pages)]
  if m then return m end
  local w = C.PANEL_PAD
  for _, pg in ipairs(pages) do
    w = w + #P.page_label(pg) * 6.2 + TAB_PAD_X * 2 + TAB_GAP
  end
  return w + C.PANEL_PAD
end

-- The controls a panel shows right now: those whose Show rule (if any)
-- the plugin's current values satisfy (TS_CV_Mappings M.visible). The
-- full list is what the context menu indexes into; this is what gets
-- laid out.
function P.visible(controls, track, fx)
  if not (track and fx) then return controls or {} end
  local any = false
  for _, c in ipairs(controls or {}) do if c.show then any = true break end end
  -- (Softube's Flow and SSL's 360 Link follow what's loaded in them, with
  -- or without rules of the layout's own)
  local sl = P.SLOTS and P.SLOTS.is(fx)
  if not any and (not sl or sl == "c1") then return controls or {} end
  local base = U.plugin_key(fx.name or "")
  local shown = M.visible(controls, function(p, vname)
    if vname then return St.vvalue(fx.guid, vname, base, controls) end
    return reaper.TrackFX_GetParamNormalized(track, fx.addr, p) or 0
  end, function(p, n) return require("TS_CV_Units").reads_as(track, fx.addr, fx.guid, p, n) end)
  shown.grid = controls.grid
  -- (Console 1: the controls its modules have, where they suit them)
  if sl then return P.SLOTS.arrange(shown, track, fx, controls) end
  return shown
end

P.reader = function(track, fx, controls) return M.reader(track, fx, controls) end

-- A virtual control's colour (TS_CV_Mappings Virt<n>) when it's given
-- none of its own: violet, the canvases' second colour, so it reads as
-- the layout's and not the plugin's
P.VIRT_COL = 0x8a63e6ff

-- A virtual control: a button, a selector (chips or a dropdown) or a
-- knob with no parameter behind it; its setting is the instance's own
-- (TS_CV_State St.vget). Returns its act (for the right-click).
local function draw_virtual(ctx, dl, id, ctl, item, fx, controls, key, track)
  local name = M.vname_of(ctl)
  -- Console 1: which module a slot holds (TS_CV_Slots)
  local slot = P.SLOTS and track and P.SLOTS.is(fx) and P.SLOTS.chooser(ctl, controls)
  if slot then return P.draw_chooser(ctx, id, ctl, item, fx, track, slot) end
  -- ... and the order they run in
  if P.SLOTS and track and P.SLOTS.is(fx) and P.SLOTS.is_order(ctl, controls) then
    return P.SLOTS.draw_order(ctx, dl, ImGui, W, track, fx, id, hx(item.w), hy(item.h))
  end
  local base = M.split_variant(key)
  local v = St.vvalue(fx.guid, name, base, controls)
  local shown = M.vtext(ctl, v)
  local changed, nv, act
  local size = P.item_size(item)
  -- its name hidden: no room for it, and the name in the tooltip (the
  -- name it's stored under stays as it is)
  local shown_name = name
  local keep_lh, keep_gap = W.LABEL_H, C.LABEL_GAP
  if ctl.noname and name ~= "" then
    W.tip_name, shown_name = name, ""
    W.LABEL_H, C.LABEL_GAP = 0, 0
  end
  if ctl.type == "toggle" then
    changed, nv, act = W.toggle(ctx, id, shown_name, v, shown,
      { tooltip = name .. ": " .. shown .. "\n(layout control)", text = shown,
        on_col = W.lit_col(ctl.cap) or P.VIRT_COL, size = size, style = ctl.style, img = ctl.img })
  elseif ctl.type == "combo" and item.kind == "buttons" then
    local list = {}
    for i, t in ipairs(M.vchoices(ctl)) do list[i] = { norm = M.vnorm(ctl, i), text = t } end
    changed, nv, act = W.button_row(ctx, id, shown_name, v, list,
      { dir = ctl.buttons, n = #list, w = hx(item.w), h = hy(item.h),
        leds = ctl.leds, ledn = ctl.ledn, upto = ctl.upto, pattern = P.step_pattern(ctl), img = ctl.img,
        nobtn = ctl.nobtn, gap = ctl.bgap, place = ctl.place, rev = ctl.invert, tooltip = name .. ": " .. shown, on_col = W.lit_col(ctl.cap) or P.VIRT_COL, style = ctl.style })
  elseif ctl.type == "combo" then
    local list = {}
    for i, t in ipairs(M.vchoices(ctl)) do list[i] = { norm = M.vnorm(ctl, i), text = t } end
    local n = #list
    changed, nv, act = W.combo(ctx, id, shown_name, v, shown, (n >= 2) and (1 / (n - 1)) or nil,
      { tooltip = name .. ": " .. shown, steps = list, style = ctl.style, box = P.box_col(ctl), ink = W.lit_col(ctl.cap) })
  else
    changed, nv, act = W.knob(ctx, id, shown_name, v, shown,
      { tooltip = name .. ": " .. shown .. "\n(layout control)", cap = W.cap_col(ctl.cap) or P.VIRT_COL,
        style = ctl.style, size = size, look = ctl.look, arc = ctl.arc, arc_col = ctl.arcc and W.cap_col(ctl.arcc),
        img = ctl.img, vin = ctl.vin, blank = ctl.scale == "blank", h = item.fh or hy(item.h), place = ctl.place })
  end
  if ctl.noname then W.LABEL_H, C.LABEL_GAP, W.tip_name = keep_lh, keep_gap, nil end
  if act and act.double_click then nv, changed = (ctl.virtual and ctl.virtual.start) or 0, true end
  if changed and nv then
    if ctl.type ~= "knob" then nv = M.vnorm(ctl, M.vindex(ctl, nv)) end
    St.vset(fx.guid, name, nv)
    -- a REAPER action for the setting picked, when it has one (VAct<n>)
    M.run_vaction(ctl, nv)
  end
  return act
end

-- Console 1's module slots (TS_CV_Slots, Pro): the list a slot's module is
-- picked from. The arrows step through it; the wheel doesn't, since each
-- module it passed would be loaded.
P.SLOTS = ED.module("TS_CV_Slots")
function P.draw_chooser(ctx, id, ctl, item, fx, track, slot)
  local list, shown, value, full = P.SLOTS.choices(track, fx, slot)
  local keep_lh, keep_gap = W.LABEL_H, C.LABEL_GAP
  W.LABEL_H, C.LABEL_GAP = 0, 0
  local changed, nv, act = W.combo(ctx, id, "", value or 0, shown, nil,
    { tooltip = M.vname_of(ctl) .. ": " .. (full or shown), steps = list or false, current = full or shown, list_step = true, w = hx(item.w),
      style = ctl.style, box = P.box_col(ctl), ink = W.lit_col(ctl.cap), small_text = ctl.size == "small" or nil })
  W.LABEL_H, C.LABEL_GAP = keep_lh, keep_gap
  if not list then return act end
  if act.step then
    changed, nv = false, nil
    if act.wrap and #list > 1 then nv = P.step_choice(list, full or shown, value or 0, act.step, true); changed = nv ~= nil end
  end
  if changed and nv then
    local best
    for _, e in ipairs(list) do if not best or math.abs(e.norm - nv) < math.abs(best.norm - nv) then best = e end end
    if best then P.SLOTS.pick(track, fx, slot, best.entry) end
  end
  return act
end

-- The page a panel is open at, clamped to what it has.
function P.page_of(guid, pages)
  return math.max(1, math.min(#pages, St.page(guid)))
end

-- Whether a locked panel's grid is taller than its body, and scrolls.
function P.scrolls(lay, panel_h, lock)
  if not lock then return false end
  local body = panel_h - P.head_h() - P.footer_h()
  return C.GRID_TOP_PAD + lay.height + C.PANEL_PAD > body + 0.5
end

-- `key` is optional -- a caller drawing a plain grid needn't pass one --
-- and only matters for one thing: a ReaEQ panel isn't a grid at all, so
-- none of the layout applies to it -- it gets a fixed canvas width
-- instead. See TS_CV_EQPanel.lua.
-- Which of a panel's input and output meters it draws: true for both,
-- or { l = , r = } when it shares one with the panel beside it (the
-- meter is then in the gap between them: P.draw_gap_io)
local function io_l(io) return io == true or (type(io) == "table" and io.l) end
local function io_r(io) return io == true or (type(io) == "table" and io.r) end
-- the space either side the input and output meters take
local function io_w(io)
  if not io then return 0 end
  return ((io_l(io) and 1 or 0) + (io_r(io) and 1 or 0)) * (C.IO_COL_W + C.PANEL_PAD)
end

-- A grid's own width, its padding round it (a panel's least width not
-- counted): its widest page and the scrollbar a locked one needs
function P.grid_w(n_or_controls, avail_h, lock)
  local controls = n_or_controls
  if type(controls) == "number" then
    -- callers that only know the count get a plain grid, no dividers
    local n = controls
    controls = {}
    for i = 1, n do controls[i] = { type = "knob" } end
  end
  -- paged: as wide as its widest page, never narrower than its tab strip
  local pages = type(controls) == "table" and P.pages(controls) or nil
  local inner = 0
  if pages then
    local body_h = avail_h - C.TAB_STRIP_H
    for _, pg in ipairs(pages) do
      inner = math.max(inner, P.layout(pg.controls, body_h, lock).width)
    end
    inner = math.max(inner, tab_strip_est(pages) - C.PANEL_PAD * 2)
  else
    -- (a locked grid too tall for the panel scrolls, its scrollbar in the
    -- panel's edge: no wider for it)
    inner = P.layout(controls, avail_h, lock).width
  end
  return inner + C.PANEL_PAD * 2
end

-- (Pro, TS_FXFrame) a panel showing the plugin's own window: as wide as
-- the plugin, its meters either side (TS_CV_PluginWindow)
function P.plugin_panel_w(fx, avail_h, has_io)
  local sh = P.PL and P.PL.reserve(fx) or 0
  return math.max(C.PANEL_MIN_W, P.PW.body_w(fx, avail_h - P.head_h() - P.footer_h() - sh) + io_w(has_io))
end

-- (Stacks, TS_CV_Stacks) a panel showing the plugin's own window: the
-- plugin at its own size (w, h), what the panel adds round it (across,
-- down), and whether it keeps that size; nil before it's open
function P.plugin_panel_natural(fx, has_io)
  local bw, bh, padw, padh, fixed = P.PW.natural(fx)
  if not bw then return nil end
  local sh = P.PL and P.PL.reserve(fx) or 0
  return bw, bh, padw + io_w(has_io), padh + P.head_h() + P.footer_h() + sh, fixed
end

function P.width(n_or_controls, avail_h, collapsed, has_meter, key, has_io, has_trace, lock, canvas)
  if collapsed then return C.COLLAPSED_W end
  -- the TS_CV Trimmer: its own panel, as wide as the strip's height needs
  if key and own_trim(key) then
    local l = own_layout[key] or M.get(key)
    return (l and l.own_w) or TRP.width(avail_h)
  end
  -- an EQ or compressor canvas (any plugin): the canvas, and its layout's
  -- controls in columns beside it
  if canvas and MP then
    local side = 0
    local n = type(n_or_controls) == "table" and #n_or_controls or (n_or_controls or 0)
    -- folded away, its controls pop out from the edge instead (fold_pop)
    -- (as wide as they are, the canvas giving the panel its width: no
    -- panel's least width round them)
    if n > 0 and not P.canvas_folded(canvas, key, false) then
      side = P.grid_w(n_or_controls, avail_h, lock) - C.PANEL_PAD
    end
    -- with input/output meters: on the panel's two outside edges (a
    -- tile's controls over the canvas: as wide as the canvas, or them and
    -- some of it)
    if P.TILE and side > 0 then
      return math.max(MP.width(canvas.kind, canvas), side + C.PANEL_PAD + C.S(P.TILE_GRAPH)) + io_w(has_io)
    end
    return MP.width(canvas.kind, canvas) + side + io_w(has_io)
  end
  if key and own_eq(key) then
    return P.own_w(key) + io_w(has_io)
  end
  -- ReaComp: its own canvas, meters included (TS_CV_CompPanel.lua)
  if key and own_rc(key) then return P.own_w(key) + io_w(has_io) end
  local w = math.max(C.PANEL_MIN_W, P.grid_w(n_or_controls, avail_h, lock))
  -- a grid panel widened by its edge (size_grip): never narrower than its grid
  if key and not P.RACK then
    local l = M.get(key)
    if l and l.grid and l.own_w then w = math.max(w, l.own_w) end
  end
  -- The meter is a strip, not a column: it adds its own narrow width
  -- rather than pushing the panel out by a whole CELL_W.
  if has_meter then w = w + C.METER_COL_W + C.PANEL_PAD end
  -- ...and opened out into its trace, the trace beside it.
  if has_meter and has_trace then w = w + C.GRV_W + C.PANEL_PAD end
  w = w + io_w(has_io)
  return w
end

-- Whether a panel shows input/output meters: the plugin is set to
-- (Levels=1), and the probes are measuring this instance.
-- An instrument (its input is MIDI): its output meter only,
-- { l = false, r = true }.
function P.has_io(track, fx, layout)
  local on = layout ~= nil and layout.levels == true and TP.is_metered(track, fx.guid)
  if on and TP.lead_out(track, fx.guid) then return { l = false, r = true } end
  return on
end

-- ---------------------------------------------------------------------
-- per-parameter step size, cached: TrackFX_GetParameterStepSizes is cheap
-- but not free, and it never changes for a given plugin instance. A
-- parameter that reports none can have a count of its own in the layout
-- (Steps<p>, Values > Steps).
-- ---------------------------------------------------------------------

local step_cache  = {}
local steps_cache = {}

function P.clear_caches() step_cache = {}; steps_cache = {} end

local function own_step(track, addr, param, key)
  local ck = key .. ":" .. param
  local v = step_cache[ck]
  if v ~= nil then return v end
  local ok, step = reaper.TrackFX_GetParameterStepSizes(track, addr, param)
  -- GetParamEx returns the VALUE first, then min/max/mid -- mixing up the
  -- argument order silently breaks step detection for every parameter.
  local _, minv, maxv = reaper.TrackFX_GetParamEx(track, addr, param)
  local out = false
  if ok and step and step > 0 and minv and maxv and maxv > minv then
    out = step / (maxv - minv)
    if out <= 0 or out >= 1 then out = false end
  end
  step_cache[ck] = out
  return out
end
P.own_step = own_step
local function step_norm(track, addr, param, key)
  local out = own_step(track, addr, param, key)
  if out then return out end
  local n = M.get_steps(key, param)
  return n and 1 / (n - 1) or false
end
P.step_norm = step_norm      -- exposed for TS_CV_Test.lua

-- A parameter that reports no steps but reads as a short list (Stepic's
-- pattern, 1 to 16): how many settings, when the plugin's text along its
-- range changes that many times and each of as many even positions reads
-- as its own. Asks what each point would read as; moves nothing.
local detect_cache = {}
function P.detect_steps(track, addr, param, key)
  if not reaper.TrackFX_FormatParamValueNormalized then return nil end
  local ck = key .. ":" .. param
  local now = reaper.time_precise()
  local hit = detect_cache[ck]
  if hit and now < hit.t then return hit.n end
  local function read(v)
    local ok, s = U.format_norm(track, addr, param, v, "")
    s = ok and s and s:match("^%s*(.-)%s*$") or ""
    return s ~= "" and s or nil
  end
  local N, runs, seen, last = 256, {}, {}, nil
  for i = 0, N do
    local s = read(i / N)
    if not s then runs = nil break end
    if s ~= last then
      -- back to a reading seen before: not a list of settings
      if seen[s] or #runs >= 64 then runs = nil break end
      seen[s], last = true, s
      runs[#runs + 1] = s
    end
  end
  local n = runs and #runs >= 2 and #runs or nil
  if n then
    for k = 0, n - 1 do
      if read(k / (n - 1)) ~= runs[k + 1] then n = nil break end
    end
  elseif runs and #runs == 1 then
    -- the same name wherever it's asked (it answers with where it is now:
    -- Valhalla's): read moved through its range instead (TS_CV_Units)
    -- (its settings needn't be evenly spread: DelaySync's Msec takes half
    -- its range, Triplet only the top; the list is read where they are,
    -- combo_steps)
    local UN = require("TS_CV_Units")
    local list = UN.choice_runs(UN.formatter(track, addr, param), 64)
    if list and #list >= 2 then n = #list end
  end
  detect_cache[ck] = { t = now + 5, n = n }
  return n
end

-- A knob's numbered scale (Scale<n>): where its numbers go and what they
-- say, for W.knob's opts.scale. The plugin is asked what each mark's value
-- reads as (U.scale_labels), which is a round trip per number, so the
-- answer is kept a few seconds -- long enough not to ask every frame,
-- short enough to follow a plugin whose readout depends on another
-- control (a range switch). A reversed control's marks are read from the
-- other end. A small knob has no room for one.
-- Values are every knob's scale unless it says otherwise (M.scale_kind),
-- so each answer is kept on its own clock, staggered, rather than the
-- whole lot being asked for again in one frame.
local scale_cache = {}
-- A dropdown's box colour of its own (BoxCol<n>), or nil
function P.box_col(ctl)
  local pl = ctl.boxc and C.plate_of(ctl.boxc)
  return pl and pl.bg or nil
end

function P.knob_scale(track, fx, p, key, ctl, size, rev, st)
  local kind = M.scale_kind(ctl)
  if not kind or size == "small" then return nil end
  local now = reaper.time_precise()
  local rg = U.range_of(p)
  local ck = table.concat({ fx.guid or key or "", p, kind, size or "medium",
                            rev and "r" or "", st and "s" or "", rg and M.range_line(rg) or "" }, "|")
  local sc = scale_cache[ck]
  if not sc or now > sc.until_t then
    local n = st and (math.floor(1 / st + 0.5) + 1) or nil
    local marks = U.scale_marks(kind, size, n)
    local at = {}
    for i, m in ipairs(marks) do at[i] = rev and (1 - m) or m end
    sc = { marks = marks, labels = U.scale_labels(track, fx.addr, p, kind, at),
           until_t = now + 2.5 + math.random() }
    scale_cache[ck] = sc
  end
  local ink
  if ctl.scale_ink == "cap" then
    local style = C.KNOB_STYLE_ALIAS[ctl.style] or ctl.style
    local def = C.KNOB_STYLE[style or "arc"] or C.KNOB_STYLE.arc
    ink = W.cap_col(ctl.cap) or W.cap_col(def.cap)
  end
  return { marks = sc.marks, labels = sc.labels, ink = ink }
end

-- ---------------------------------------------------------------------
-- stepped-parameter choices
-- ---------------------------------------------------------------------

-- The only way to learn a plugin's step LABELS through the ReaScript API
-- is to write each value into it and read back the formatted result. There
-- is no read-only enumeration. So this sweeps the parameter once, restores
-- it, and caches the answer (on disk too: TS_CV_Steps).
--
-- By default it won't sweep in the background while the transport is
-- rolling (C.SCAN_WHILE_PLAYING); a click on the control still does, and
-- nothing sweeps while automation is being written. Each write is queued
-- to the audio thread, and a frame is comparable to a buffer, so a sweep
-- during playback can genuinely be heard. Stopped, it is inaudible and
-- instant; playing, the control falls back to stepping up and down, which
-- needs no sweep.
local MAX_STEPS = 64

-- Sweeps allowed this frame; reset by P.begin_frame.
local scan_budget = 0

-- Controls whose list was just fetched on demand and should open next
-- frame, keyed by the control's ImGui id.
local pending_open = {}
-- A dropdown's list read for its opening (P.read_choices), by its ImGui id;
-- and whether a parameter can be read that way at all (false: swept instead).
local live_lists, readable = {}, {}

-- (the gain-reduction trace reads the probe once a frame, too)
function P.begin_frame()
  scan_budget = C.SCAN_BUDGET; Tr.begin_frame()
  if P.PW then P.PW.begin_frame() end
end

-- Returns a list of choices, or:
--   nil    not scanned yet, but scannable -- ask again, or force it
--   false  never scannable (continuous, or too many positions to sweep)
--
-- `force` means the user just clicked the control asking for the list.
-- That is a deliberate action, no different from them turning the knob,
-- so it scans whatever the transport is doing. Only the automation guard
-- still applies, because that one is about not writing a lane full of
-- garbage rather than about audibility.
local function combo_steps(track, addr, param, key, force)
  local st = step_norm(track, addr, param, key)
  -- (by its step: a count of your own changes the list)
  local ck = key .. ":" .. param .. ":" .. tostring(st)
  local c = steps_cache[ck]
  if c ~= nil then return c end
  if not st then steps_cache[ck] = false; return false end

  local n = math.floor(1 / st + 0.5) + 1
  if n < 2 or n > MAX_STEPS then steps_cache[ck] = false; return false end

  -- Scanned on a previous run? Then there is nothing to sweep at all.
  local saved_list = SC.get(key, param, st)
  if saved_list then
    steps_cache[ck] = saved_list
    return saved_list
  end

  -- Nothing is cached when a scan is refused, so it's retried every frame
  -- and the list appears by itself the moment it becomes safe.
  local rolling = (reaper.GetPlayState() & 1) == 1
  if rolling then
    -- (the layout says what they are: nothing to sweep)
    local given = M.get_list(key, param)
    if given then return given end
    -- Never while automation is being written, whatever anyone asked for.
    -- A sweep under write/touch/latch doesn't just move the parameter, it
    -- records the entire sweep into the lane -- damage to the project
    -- rather than a click.
    local mode = reaper.GetMediaTrackInfo_Value(track, "I_AUTOMODE") or 0
    if mode >= 2 then return nil end
    -- Otherwise the transport only holds back BACKGROUND scanning. An
    -- explicit click goes ahead.
    if not force and not C.SCAN_WHILE_PLAYING then return nil end
  end

  -- Spread background sweeping over frames; returning nil here just means
  -- "not yet", and this is retried until the budget comes round. A click
  -- isn't rationed -- the user is waiting for it.
  if not force then
    if scan_budget <= 0 then return nil end
    scan_budget = scan_budget - 1
  end

  -- playing, a plugin that only names the setting it is on follows a move
  -- with the next block: its names would be one behind, or all the same
  if rolling then
    local _, later = require("TS_CV_Units").read_choices(track, addr, param, nil)
    if later then return nil end
  end

  local saved = reaper.TrackFX_GetParamNormalized(track, addr, param)
  local out, seen = {}, {}
  for i = 0, n - 1 do
    local v = math.min(1, i * st)
    reaper.TrackFX_SetParamNormalized(track, addr, param, v)
    local ok, txt = reaper.TrackFX_GetFormattedParamValue(track, addr, param, "")
    txt = (ok and txt ~= "") and txt or string.format("%d", i)
    -- Some plugins format several positions identically; keeping the
    -- duplicates would make the list longer than it is meaningful.
    if not seen[txt] then
      seen[txt] = true
      out[#out + 1] = { norm = v, text = txt }
    end
  end
  reaper.TrackFX_SetParamNormalized(track, addr, param, saved)
  -- fewer names than steps: its settings aren't evenly spread (Valhalla's
  -- DelaySync); read where each one is instead
  if #out < n then
    local rc = require("TS_CV_Units").read_choices(track, addr, param, nil)
    if type(rc) == "table" and #rc == n then out = rc end
  end

  steps_cache[ck] = (#out >= 2) and out or false
  if steps_cache[ck] then SC.set(key, param, out) end
  return steps_cache[ck]
end
P.combo_steps = combo_steps  -- exposed for TS_CV_Test.lua

-- A dropdown's choices for its buttons. The scanned list when there is one;
-- until then -- the transport is rolling, say, when nothing is swept in the
-- background, and buttons never ask for a sweep the way an opened list
-- does -- the plugin is asked what each position would read as, which
-- moves nothing. Numbers only when it can't say (it answers every position
-- the same, or not at all). `n`: how many there are, when the plugin
-- reports no step size of its own (the layout's Buttons count).
local fmt_cache = {}
local function button_choices(track, addr, param, key, n)
  local list = combo_steps(track, addr, param, key)
  if type(list) == "table" then return list end
  local st = step_norm(track, addr, param, key)
  local count = st and (math.floor(1 / st + 0.5) + 1) or n
  if not count or count < 2 then return {} end
  local ck = key .. ":" .. param .. ":" .. count
  local now = reaper.time_precise()
  local hit = fmt_cache[ck]
  if hit and now < hit.until_t then return hit.list end
  local out, named, first, differ = {}, 0, nil, false
  for k = 0, count - 1 do
    local v = st and math.min(1, k * st) or (k / (count - 1))
    local txt
    if reaper.TrackFX_FormatParamValueNormalized then
      local ok, sv = U.format_norm(track, addr, param, v, "")
      if ok and sv and U.trim(sv) ~= "" then txt = U.trim(sv); named = named + 1 end
    end
    if txt then
      if first == nil then first = txt elseif txt ~= first then differ = true end
    end
    out[k + 1] = { norm = v, text = txt }
  end
  local use = named == count and differ
  for k, e in ipairs(out) do if not use then e.text = tostring(k) end end
  fmt_cache[ck] = { list = out, until_t = now + 4 }
  return out
end
P.button_choices = button_choices

-- A dropdown's whole list, read without moving the plugin: what it would
-- call each setting (TrackFX_FormatParamValueNormalized) at each of its
-- steps, or at READ_POINTS points along one that reports no steps (a
-- program or mode list behind a plain knob). A run of one name is one
-- choice, at the middle of its run. A plugin that can't name a setting it
-- isn't on (every point reads the same) is moved through its range once
-- instead; nil when that can't be done yet either. Read again whenever
-- it's asked for, not kept: a plugin's list can follow another of its
-- controls (Seventh Heaven's programs, its category). One that can't be read
-- gives the layout's own list (List<p>), if it has one. The second answer is
-- true when there's nothing now but may be later.
function P.read_choices(track, addr, param, key)
  local list, later = require("TS_CV_Units").read_choices(track, addr, param, step_norm(track, addr, param, key))
  if not list then list = M.get_list(key, param) end
  return list, not list and later or nil
end

-- The choice `step` along from the one shown now (its name, or nearest
-- its value), round from the end when `wrap`; its norm, or nil.
function P.step_choice(list, shown, raw, step, wrap)
  if type(list) ~= "table" or #list == 0 then return nil end
  local at
  for i, e in ipairs(list) do if e.text == shown then at = i break end end
  if not at then
    local best = math.huge
    for i, e in ipairs(list) do
      local d = math.abs(e.norm - raw)
      if d < best then at, best = i, d end
    end
  end
  local to = at + step
  if wrap then to = (to - 1) % #list + 1 else to = math.max(1, math.min(#list, to)) end
  return list[to].norm
end
do
  local clear = P.clear_caches
  function P.clear_caches() clear(); fmt_cache = {} end
end

-- Drops both caches for one parameter so it is swept again -- the fix for
-- a plugin that has been updated and renamed its positions.
function P.rescan_choices(key, param)
  local pre = key .. ":" .. param .. ":"
  for k in pairs(steps_cache) do
    if k:sub(1, #pre) == pre then steps_cache[k] = nil end
  end
  step_cache[key .. ":" .. param]  = nil
  SC.forget(key, param)
  SC.save()
end

-- ---------------------------------------------------------------------
-- the gain-reduction trace
-- ---------------------------------------------------------------------
-- Click a gain-reduction meter and it opens out into a trace beside it.
-- The columns come from TS_CV_Trace (shared with the web companion); this
-- part only draws them.
-- The panel's background colour at a height, for fading the trace into it:
-- set up by the faceplate code further down (see bg_at there).
local bg_at
local push_plate, pop_plate, mix   -- the faceplate swap and colour mix, defined with the faceplates below
local draw_backs                   -- controls' own backgrounds, defined above draw_controls
local draw_footer                  -- the panel's foot: lock and preset bar, defined above P.draw

function P.grv_label(win) return Tr.label(win) end

local function trace_msg(ctx, dl, x, y, w, h, text, text2)
  W.push_small(ctx)
  local tw_, th = ImGui.CalcTextSize(ctx, text)
  local ty = y + (h - th * (text2 and 2 or 1)) * 0.5
  ImGui.DrawList_AddText(dl, x + (w - tw_) * 0.5, ty, C.COL.header_dim, text)
  if text2 then
    local tw2 = ImGui.CalcTextSize(ctx, text2)
    ImGui.DrawList_AddText(dl, x + (w - tw2) * 0.5, ty + th, C.COL.header_dim, text2)
  end
  W.pop_small(ctx)
end

-- The far edge -- the one away from the meter -- fades into the panel,
-- so the trace reads as coming out of the bar rather than as a box beside
-- it. `fade` is that edge's side: "left" or "right".
-- Two stages, so it eases out rather than stopping at a hard line: the
-- outer part goes from solid panel to half, the inner from half to clear.
local FADE_W = 110
local function trace_fade(dl, x, y, w, h, side)
  local fw = math.min(FADE_W, w * 0.5)
  local f1 = fw * 0.4                       -- the solid-to-half stage
  local top, bot = bg_at(y), bg_at(y + h)
  local t0, b0 = U.with_alpha(top, 0), U.with_alpha(bot, 0)
  local th, bh = U.with_alpha(top, 0x80), U.with_alpha(bot, 0x80)
  if side == "right" then
    W.hgrad4(dl, x + w - fw, y - 1, x + w - f1, y + h + 1, t0, th, bh, b0)
    W.hgrad4(dl, x + w - f1, y - 1, x + w + 1, y + h + 1, th, top, bot, bh)
  else
    W.hgrad4(dl, x - 1, y - 1, x + f1, y + h + 1, top, th, bh, bot)
    W.hgrad4(dl, x + f1, y - 1, x + fw, y + h + 1, th, t0, b0, bh)
  end
end

local function draw_trace(ctx, dl, x, y, w, h, track, fx, meter, range, est, gr, req, fade)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, 0x00000038, 2.0)
  ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, U.with_alpha(C.COL.knob_ring, 0x90), 2.0, 0, 1.0)
  local function done() trace_fade(dl, x, y, w, h, fade) end

  -- the window menu, and a way to close the trace that isn't the meter
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, "grv##" .. fx.guid, w, h, ImGui.ButtonFlags_MouseButtonRight)
  local pop = "grvwin##" .. fx.guid
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then ImGui.OpenPopup(ctx, pop) end
  W.tip(ctx, "grv##" .. fx.guid, "Right-click: window", ImGui.IsItemHovered(ctx), false)
  if ImGui.BeginPopup(ctx, pop) then
    ImGui.TextDisabled(ctx, "Window")
    local cur = meter.win or C.GRV_DEFAULT
    for _, wv in ipairs(C.GRV_WINDOWS) do
      if ImGui.MenuItem(ctx, P.grv_label(wv), nil, wv == cur) then req.grv_window = wv end
    end
    ImGui.Separator(ctx)
    if ImGui.MenuItem(ctx, "Close the trace") then
      St.set_gr_open(fx.guid, false); TP.invalidate()
    end
    ImGui.EndPopup(ctx)
  end

  Tr.want(track)
  local pw = math.max(1, math.floor(w - 4))
  local d, m1, m2 = Tr.columns(track, fx, meter, est, gr, pw)
  if not d then
    trace_msg(ctx, dl, x, y, w, h, m1, m2)
    return done()
  end
  local sc, n, beat = d.sc, d.beats, d.beats ~= nil

  local ix0, ix1 = x + 2, x + w - 2
  local mid, hh = y + h * 0.5, (h - 6) * 0.5
  local top, gh = y + 2, h - 4

  -- beat lines
  if beat then
    for b = 1, n - 1 do
      local bx = math.floor(ix0 + pw * b / n) + 0.5
      ImGui.DrawList_AddLine(dl, bx, y + 1, bx, y + h - 1, U.with_alpha(C.COL.knob_ring, 0x60), 1.0)
    end
  end
  ImGui.DrawList_AddLine(dl, ix0, mid, ix1, mid, U.with_alpha(C.COL.knob_ring, 0x50), 1.0)

  local in_col  = U.with_alpha(C.COL.header_dim, 0x45)
  local out_col = U.with_alpha(C.COL.value, 0xa8)
  local gr_col  = W.gr_fill_col(est)
  local fill    = U.with_alpha(gr_col, 0x24)
  local gx, gy, gn = {}, {}, 0
  for px = 0, pw - 1 do
    local mn, mx, ip, g = d.mn[px + 1], d.mx[px + 1], d.ip[px + 1], d.g[px + 1]
    local xx = ix0 + px + 0.5
    if ip > 0 then
      local e = math.min(1, ip / sc) * hh
      ImGui.DrawList_AddLine(dl, xx, mid - e, xx, mid + e, in_col, 1.0)
    end
    local y0 = mid - math.min(1, mx / sc) * hh
    local y1 = mid - math.max(-1, mn / sc) * hh
    if y1 - y0 < 1 then y0, y1 = mid - 0.5, mid + 0.5 end
    ImGui.DrawList_AddLine(dl, xx, y0, xx, y1, out_col, 1.0)
    if g then
      local gyy = top + math.min(1, math.max(0, g) / range) * gh
      if gyy > top + 0.5 then ImGui.DrawList_AddLine(dl, xx, top, xx, gyy, fill, 1.0) end
      gn = gn + 1; gx[gn], gy[gn] = xx, gyy
    end
  end

  for i = 1, gn - 1 do
    ImGui.DrawList_AddLine(dl, gx[i], gy[i], gx[i + 1], gy[i + 1], gr_col, 1.6)
  end

  done()
  -- the window, in the corner by the meter, clear of the fade
  W.push_small(ctx)
  local lbl = P.grv_label(meter.win)
  local lw = ImGui.CalcTextSize(ctx, lbl)
  local lx = (fade == "right") and (x + 4) or (x + w - lw - 4)
  ImGui.DrawList_AddText(dl, lx, y + h - 13, C.COL.header_dim, lbl)
  W.pop_small(ctx)
end

-- The rack's gain-reduction meter: across the top, `w` wide (nothing
-- reading yet: an empty bar).
function P.gr_strip_h() return C.GR_BAR_H + C.PANEL_PAD end
local function draw_meter_h(ctx, dl, x, y, w, track, fx, meter)
  local gr = T.gain_reduction(track, fx.addr) or 0
  local now = reaper.time_precise()
  local peak, range = W.gr_state(fx.guid, gr, now, meter.range)
  local est = T.gr_estimated(track, fx.addr, fx.guid)
  local zst = est and TP.cal_status(track, fx.guid) or nil
  W.gr_meter_h(ctx, dl, x, y, w, C.GR_BAR_H, gr, peak, range, est, zst == 0)
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, "grh##" .. fx.guid, w, C.GR_BAR_H)
  W.tip(ctx, "grh##" .. fx.guid,
    ("Gain reduction%s\n%.2f dB, peak %.2f\nScale 0 to %g dB%s")
    :format(est and " (estimated)" or "", gr, peak, range,
            (range > (meter.range or 0)) and "  (expanded)" or "")
    .. (est and ("\n\nMeasured by the probe\n" ..
                 TP.cal_text(TP.cal_status(track, fx.guid))) or ""),
    ImGui.IsItemHovered(ctx), false)
end

-- The gain-reduction meter, and -- when it's opened out -- its trace to
-- the left of it, `tw` wide. Returns the width used, 0 when there's no
-- reading to show.
local function draw_meter(ctx, dl, x, y, w, h, track, fx, meter, tw_, req)
  local gr = T.gain_reduction(track, fx.addr)
  if not gr then return 0 end
  local now = reaper.time_precise()
  -- meter.range is the MINIMUM: the scale steps up a ladder if the plugin
  -- pulls down harder than that, so a meter set for gentle bus compression
  -- still reads truthfully when something slams.
  local peak, range = W.gr_state(fx.guid, gr, now, meter.range)
  local est = T.gr_estimated(track, fx.addr, fx.guid)
  local zst = est and TP.cal_status(track, fx.guid) or nil
  local bx, by, bw, bh = W.gr_meter(ctx, dl, x, y, w, h, gr, peak, range, est, zst == 0,
    C.METER_SIDE == "right" and "r" or "l")
  -- The trace sits flush against the bar and ends where the bar ends, over
  -- the room P.width set aside beside the meter's column.
  if tw_ and tw_ > 0 and bx then
    if C.METER_SIDE == "right" then
      local tx0 = x - C.PANEL_PAD - tw_
      draw_trace(ctx, dl, tx0, by, bx - tx0, bh, track, fx, meter, range, est, gr, req, "left")
    else
      local tx1 = x + w + C.PANEL_PAD + tw_
      draw_trace(ctx, dl, bx + bw, by, tx1 - (bx + bw), bh, track, fx, meter, range, est, gr, req, "right")
    end
  end

  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, "gr##" .. fx.guid, w, h,
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then
    St.toggle_gr_open(fx.guid)
    TP.invalidate()
  end
  W.tip(ctx, "gr##" .. fx.guid,
    ("Gain reduction%s\n%.2f dB, peak %.2f\nScale 0 to %g dB%s\n%s")
    :format(est and " (estimated)" or "", gr, peak, range,
            (range > (meter.range or 0)) and "  (expanded)" or "",
            (not ED.PRO) and "The trace: ChannelView Pro"
            or St.is_gr_open(fx.guid) and "Click: close trace" or "Click: trace")
    .. (est and ("\n\nMeasured by the probe\n" ..
                 TP.cal_text(TP.cal_status(track, fx.guid))) or ""),
    ImGui.IsItemHovered(ctx), false)
  return w
end


-- WET. REAPER's own per-plugin wet/dry mix, the one in the FX window's
-- top corner -- every plugin has it, whether or not the plugin has a mix
-- control of its own. Its parameter index is asked for by name (":wet").
-- REAPER puts it after the plugin's own parameters, so its index moves
-- whenever the plugin's parameter count does (ReaEQ adding or removing a
-- band): the cached index is kept only while that count stays the same.
local wet_idx, wet_n = {}, {}
local function wet_param(track, fx)
  local n = reaper.TrackFX_GetNumParams(track, fx.addr)
  local p = wet_idx[fx.guid]
  if p == nil or wet_n[fx.guid] ~= n then
    p = false
    if reaper.TrackFX_GetParamFromIdent then
      local i = reaper.TrackFX_GetParamFromIdent(track, fx.addr, ":wet")
      if i and i >= 0 then p = i end
    end
    wet_idx[fx.guid], wet_n[fx.guid] = p, n
  end
  return p or nil
end

-- A plugin's input and output meters, from the probe's tap on it: input
-- hard left of the panel, output hard right, so the panel reads the way
-- the audio flows. `lx` and `rx` are the two columns' left edges. Returns
-- true when it drew them.
local function draw_io(ctx, dl, lx, rx, y, w, h, track, fx, enabled, io)
  local lv = TP.levels(track, fx.guid)
  if not lv then return false end
  local l, r = io_l(io), io_r(io)
  local key = "io" .. fx.guid
  local tip
  if lv.old then
    -- A probe from an older version, still running: nothing to read.
    if l then W.io_bar(ctx, dl, lx, y, w, h, key .. "i", -150, nil, "?", nil, "l") end
    if r then W.io_bar(ctx, dl, rx, y, w, h, key .. "o", -150, nil, "?", nil, "r") end
    tip = "Older probe: no levels.\n" ..
          "Reopen the project to update it."
  else
    local byp = not enabled
    local out_pk  = byp and -150 or lv.out_pk
    local out_rms = byp and -150 or lv.out_rms
    local in_hold = W.level_peak(key .. "i", lv.in_pk, reaper.time_precise())
    local itxt, otxt, ocol = W.io_readouts(lv, byp, in_hold)
    if l then W.io_bar(ctx, dl, lx, y, w, h, key .. "i", lv.in_pk, lv.in_rms, itxt, C.COL.header_dim, "l") end
    if r then W.io_bar(ctx, dl, rx, y, w, h, key .. "o", out_pk, out_rms, otxt, ocol, "r") end
    local function f(v) return (v and v > -149) and ("%.1f"):format(v) or "-inf" end
    if lv.out_only then
      tip = ("Output  peak %s   RMS %s dBFS%s"):format(f(not byp and lv.out_pk or nil), f(not byp and lv.out_rms or nil),
        byp and "\nBypassed" or "")
    else
      tip = ("Input   peak %s   RMS %s dBFS\nOutput  peak %s   RMS %s dBFS\n%s")
        :format(f(lv.in_pk), f(lv.in_rms), f(not byp and lv.out_pk or nil), f(not byp and lv.out_rms or nil),
                byp and "Bypassed"
                or ((lv.in_rms > -70) and ("Change %+.1f dB RMS")
                    :format(lv.out_rms - lv.in_rms) or "No input signal"))
    end
  end
  for _, c in ipairs({ { l, lx, "ioi##" }, { r, rx, "ioo##" } }) do
    if c[1] then
      ImGui.SetCursorScreenPos(ctx, c[2], y)
      ImGui.InvisibleButton(ctx, c[3] .. fx.guid, w, h, ImGui.ButtonFlags_MouseButtonRight)
      W.tip(ctx, c[3] .. fx.guid, tip, ImGui.IsItemHovered(ctx), false)
    end
  end
  return true
end

-- Whether panels `a` and `b`, side by side in the row, share one meter
-- between them: `b` is the plugin after `a` in the same chain, with only
-- probes and ChannelView Modulators between them (they pass the audio
-- untouched) -- no other plugin, hidden or folded away, nor one running
-- beside it -- and both show their input and output meters, so `a`'s
-- output is `b`'s input.
local function passes_through(track, path)
  local addr = T.addr_at(track, path)
  if not addr then return false end
  if #path == 1 and MD.plugin(track) == addr then return true end
  local ok, name = reaper.TrackFX_GetFXName(track, addr)
  return ok and name:find(TP.PROBE_NAME, 1, true) ~= nil
end
function P.shares_io(track, a, la, ka, b, lb, kb)
  -- (parallel: REAPER's 0 runs after the one before, 1 and 2 beside it)
  if not (a and b) or a.is_container or b.is_container or (b.parallel or 0) ~= 0 then return false end
  if not (a.index and b.index) or b.index <= a.index then return false end
  if table.concat(a.parent_path or {}, ".") ~= table.concat(b.parent_path or {}, ".") then return false end
  for j = a.index + 1, b.index - 1 do
    local path = {}
    for d, v in ipairs(a.parent_path or {}) do path[d] = v end
    path[#path + 1] = j
    if not passes_through(track, path) then return false end
  end
  if St.is_collapsed(a.guid) or St.is_collapsed(b.guid) then return false end
  if own_trim(ka) or own_trim(kb) then return false end
  if T.get_offline(track, a.addr) or T.get_offline(track, b.addr) then return false end
  if not (P.has_io(track, a, la) and P.has_io(track, b, lb)) then return false end
  return TP.levels(track, a.guid) ~= nil and TP.levels(track, b.guid) ~= nil
end

-- The meter two panels share, in the gap between them (P.shares_io): the
-- signal there (`b`'s input), and under it what `a` does to it, as `a`'s
-- output meter reads
function P.draw_gap_io(ctx, dl, x, y, w, h, track, a, b)
  local la, lb = TP.levels(track, a.guid), TP.levels(track, b.guid)
  if not (la and lb) then return end
  local key = "io" .. b.guid .. "i"
  local tip
  if la.old or lb.old then
    W.io_bar(ctx, dl, x, y, w, h, key, -150, nil, "?", nil, nil)
    tip = "Older probe: no levels.\nReopen the project to update it."
  else
    local byp = not T.get_enabled(track, a.addr)
    local _, otxt, ocol = W.io_readouts(la, byp, nil)
    W.io_bar(ctx, dl, x, y, w, h, key, lb.in_pk, lb.in_rms, otxt, ocol, nil)
    local function f(v) return (v and v > -149) and ("%.1f"):format(v) or "-inf" end
    local function nm(fx) return fx.alias or U.clean_fx_name(fx.name or "") end
    tip = ("%s into %s\nPeak %s   RMS %s dBFS\n%s")
      :format(nm(a), nm(b), f(lb.in_pk), f(lb.in_rms),
              byp and (nm(a) .. " bypassed")
              or ((la.in_rms > -70) and ("%s: change %+.1f dB RMS"):format(nm(a), la.out_rms - la.in_rms)
                  or "No input signal"))
  end
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, "iog##" .. b.guid, w, h, ImGui.ButtonFlags_MouseButtonRight)
  W.tip(ctx, "iog##" .. b.guid, tip, ImGui.IsItemHovered(ctx), false)
end

-- ---------------------------------------------------------------------
-- header
-- ---------------------------------------------------------------------

local function draw_header(ctx, dl, x, y, w, track, fx, index, enabled, req)
  local h = C.HEADER_H
  local dragging = req.is_drag_source
  -- A plugin can read as bypassed for either of two independent reasons:
  -- its own enabled flag is off, or the whole chain is (T.chain_bypassed,
  -- I_FXEN) -- the latter doesn't touch any one FX's own enabled state, so
  -- without this a panel would keep its plain header even while every FX
  -- on the track, itself included, is silently doing nothing. Only the
  -- tint follows the chain state here: `enabled` stays this FX's own
  -- flag, since that's what the bypass button toggles and what its
  -- tooltip and icon state describe.
  local tint_bypassed = (not enabled) or T.chain_bypassed(track)
  -- (rounded at the top with the panel's corners)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h,
    dragging and C.COL.header_drag
      or (req.offline and C.COL.header_bg_off)
      or (tint_bypassed and C.COL.header_bg_byp or C.COL.header_bg),
    C.PANEL_RR, ImGui.DrawFlags_RoundCornersTop)
  ImGui.DrawList_AddLine(dl, x, y + h, x + w, y + h, C.COL.panel_border, 1.0)

  local btn = C.ICON_SIZE
  local gap = 2
  -- collapse, bypass, float, menu; and a pin before float while its window
  -- is one ChannelView floated itself (View > Float plugins without controls)
  local auto = AF.is_auto(fx.guid)
  local n_btn = (auto and 5 or 4) + (req.pw and 1 or 0)
  local btn_x = x + w - (btn + gap) * n_btn - 2

  -- The wet %, centred in the header: dim at 100%, in the accent colour
  -- when it's anything else, so a plugin mixed back stands out. Only when
  -- the name keeps a useful width to its left and it clears the buttons.
  local wet_p, wet_v, wet_txt, wet_w, wet_x = wet_param(track, fx), 1, nil, 0, nil
  -- a gain knob being measured (TS_CV_Taps TP.measure_gain): said here in
  -- place of the wet %, a bar along the header's foot
  local gs = TP.gain_status(fx.guid)
  if gs then wet_p = nil end
  if wet_p then
    wet_v = reaper.TrackFX_GetParam(track, fx.addr, wet_p) or 1
    wet_txt = ("%d%%"):format(math.floor(wet_v * 100 + 0.5))
    local ww = ImGui.CalcTextSize(ctx, wet_txt) + 6
    local wx = x + (w - ww) * 0.5
    if wx - (x + 30) >= 40 and wx + ww <= btn_x - 4 then wet_w, wet_x = ww, wx end
  end

  -- index chip
  local chip = tostring(index)
  local tw, th = ImGui.CalcTextSize(ctx, chip)
  ImGui.DrawList_AddText(dl, x + 5, y + (h - th) * 0.5, C.COL.header_dim, chip)

  -- The name area is the drag handle. It sits under the text so the whole
  -- label is grabbable -- anywhere in the chain, containers included.
  local name_x = x + 5 + tw + 6
  local name_w = math.max(8, (wet_x or btn_x) - name_x - 4)
  ImGui.SetCursorScreenPos(ctx, name_x, y)
  ImGui.InvisibleButton(ctx, "hdr##" .. fx.guid, name_w, h,
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  local hdr_hovered = ImGui.IsItemHovered(ctx)
  -- Alt+click: out of the chain (asked first), as in REAPER's FX chain
  local mods = ImGui.GetKeyMods(ctx)
  local alt = (mods & ImGui.Mod_Alt) ~= 0
  if alt and ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then req.remove = true end
  -- Shift+click: bypass, or back on (as REAPER's mixer FX slots)
  local shift = not alt and (mods & ImGui.Mod_Shift) ~= 0
  if shift and ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then req.toggle_bypass = true end

  if not alt and not shift and ImGui.IsItemActive(ctx) and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    -- x and y are output slots in the Lua API and must be passed as
    -- nil; the button is the FOURTH argument, not the second.
    local dx = ImGui.GetMouseDragDelta(ctx, nil, nil, ImGui.MouseButton_Left)
    if math.abs(dx) >= C.DRAG_THRESHOLD then req.begin_drag = true end
    ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeEW)
  end

  -- Hovering the header gives you the name in full. Panel headers are
  -- narrow and a long plugin name loses its tail exactly where the
  -- version number lives, which is the part you were squinting at. Where
  -- it sits -- the containers it's in, whether it runs in parallel -- goes
  -- underneath.
  if hdr_hovered then
    local full = U.clean_fx_name(fx.name)
    if fx.alias then full = fx.alias .. "\n" .. full end
    local fmt  = U.fx_format(fx.name)
    local ven  = U.fx_vendor(fx.name)
    if ven and ven ~= "" then full = full .. "\n" .. ven end
    if fmt and fmt ~= "" then
      full = full .. ((ven and ven ~= "") and "   \u{00B7} " or "\n") .. fmt
    end
    local _, where = T.where(fx)
    if where then full = full .. "\n\nIn container: " .. where end
    if (fx.index or 0) > 0 and (fx.parallel or 0) ~= 0 then
      full = full .. (where and "\n" or "\n\n") .. "Parallel with the previous plugin" ..
        (fx.parallel == 2 and ", MIDI merged" or "")
    end
    local rn = St.switch_rule(fx.guid)
    if rn then full = full .. ("\n\nLayout from switching rule %d"):format(rn) end
    W.tip(ctx, "hdr##" .. fx.guid, full, true, false)
  end
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then req.open_menu = true end
  if hdr_hovered and not shift and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then
    req.toggle_collapse = true
  end

  -- put up by a layout switching rule (TS_CV_Mappings Switch<n>): that
  -- layout's name in a pill after the plugin's
  local rule = St.switch_rule(fx.guid)
  if rule then
    local base = U.plugin_key(fx.name or "")
    local rr = (M.switch_rules(base) or {})[rule]
    local bt = rr and (rr.layout or "Standard") or nil
    if bt then
      W.push_small(ctx)
      local bw, bh = ImGui.CalcTextSize(ctx, bt)
      local pw = math.min(bw + 10, name_w * 0.45)
      if pw >= 24 then
        local bx = name_x + name_w - pw
        local by_ = y + (h - bh - 4) * 0.5
        ImGui.DrawList_AddRectFilled(dl, bx, by_, bx + pw, by_ + bh + 4, U.with_alpha(C.COL.accent, 0x40), 3.0)
        ImGui.DrawList_PushClipRect(dl, bx, by_, bx + pw - 4, by_ + bh + 4, true)
        ImGui.DrawList_AddText(dl, bx + 5, by_ + 2, C.COL.header_text, bt)
        ImGui.DrawList_PopClipRect(dl)
        name_w = name_w - pw - 4
      end
      W.pop_small(ctx)
    end
  end

  if gs then
    W.push_small(ctx)
    local gw, gh = ImGui.CalcTextSize(ctx, gs.text)
    local gx = math.max(name_x + 30, btn_x - 6 - gw)
    if gx + gw <= btn_x - 2 then
      ImGui.SetCursorScreenPos(ctx, gx, y)
      ImGui.InvisibleButton(ctx, "gainmeas##" .. fx.guid, gw, h)
      ImGui.DrawList_AddText(dl, gx, y + (h - gh) * 0.5,
        (gs.ok == false) and C.COL.warn or (gs.ok and C.COL.accent or C.COL.header_text), gs.text)
      if gs.why then W.tip(ctx, "gainmeas##" .. fx.guid, gs.why, ImGui.IsItemHovered(ctx), false) end
      name_w = math.max(8, gx - name_x - 6)
    end
    W.pop_small(ctx)
    if gs.progress then
      ImGui.DrawList_AddRectFilled(dl, x, y + h - 2, x + w * math.max(0.02, math.min(1, gs.progress)), y + h,
        W.gr_fill_col(false, false))
    end
  end

  -- the name in the header font (Options > Text)
  local name = U.fx_label(fx)
  local head_font = W.push_font(ctx, "head")
  local nw, nh = ImGui.CalcTextSize(ctx, name)
  if nw > name_w then
    local k = #name
    while k > 1 do
      k = k - 1
      local t = name:sub(1, k) .. "."
      nw = ImGui.CalcTextSize(ctx, t)
      if nw <= name_w then name = t break end
    end
  end
  local name_col = enabled and C.COL.header_text or C.COL.header_dim
  ImGui.DrawList_AddText(dl, name_x, y + (h - nh) * 0.5, name_col, name)
  if W.underlined("head") then W.underline(dl, name_x, y + (h - nh) * 0.5, math.min(nw, name_w), nh, name_col) end
  W.pop_font(ctx, head_font)

  if wet_w > 0 then
    local wx = wet_x
    ImGui.SetCursorScreenPos(ctx, wx, y)
    ImGui.InvisibleButton(ctx, "wet##" .. fx.guid, wet_w, h)
    local hov = ImGui.IsItemHovered(ctx)
    local full = wet_v >= 0.995
    local _, th2 = ImGui.CalcTextSize(ctx, wet_txt)
    ImGui.DrawList_AddText(dl, wx + 3, y + (h - th2) * 0.5,
      full and (hov and C.COL.header_text or C.COL.header_dim) or C.COL.accent, wet_txt)
    W.tip(ctx, "wet##" .. fx.guid,
      ("Wet %s\nClick: slider"):format(wet_txt),
      hov, false)
    if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then
      ImGui.OpenPopup(ctx, "wetpop##" .. fx.guid)
    end
    if ImGui.BeginPopup(ctx, "wetpop##" .. fx.guid) then
      ImGui.TextDisabled(ctx, "Wet")
      ImGui.SetNextItemWidth(ctx, 160)
      local ch, nv = ST.slider_double(ctx, "##wet", wet_v * 100, 0, 100, "%.0f%%")
      if ch then reaper.TrackFX_SetParam(track, fx.addr, wet_p, nv / 100) end
      ImGui.EndPopup(ctx)
    end
  end

  local function at(i) ImGui.SetCursorScreenPos(ctx, btn_x + (btn + gap) * i, y + 3) end

  at(0)
  -- (the rack draws a folded panel's header too: there it unfolds)
  local folded = P.RACK and St.is_collapsed(fx.guid)
  if W.icon_button(ctx, "col##" .. fx.guid, folded and "expand" or "collapse", btn, false,
      folded and "Expand (or double-click the name)" or "Collapse (or double-click the name)") then
    req.toggle_collapse = true
  end

  at(1)
  local byp_tip = enabled and "Bypass (or Shift+click the name)" or "Bypassed\nClick: enable"
  if C.POWER == "lamp" then
    if W.power_lamp(ctx, "byp##" .. fx.guid, btn, enabled, byp_tip) then req.toggle_bypass = true end
  elseif W.icon_button(ctx, "byp##" .. fx.guid, "power", btn, not enabled, byp_tip,
      C.COL.bypass_on) then
    req.toggle_bypass = true
  end

  local k = 2
  if auto then
    at(k); k = k + 1
    local pinned = AF.is_pinned(fx.guid)
    if W.icon_button(ctx, "pin##" .. fx.guid, "pin", btn, pinned,
        pinned and "Pinned: its window stays open when you change track\nClick: unpin"
               or "Its window closes when you change track\nClick: pin it open",
        C.COL.float_on) then
      req.toggle_pin = true
    end
  end

  -- (Pro, TS_FXFrame) the plugin's own window in the panel, or its controls
  if req.pw then
    at(k); k = k + 1
    local pw = req.pw
    -- (Pro: three ways, its controls, its own window, cropped -- the part
    -- of it set for its preset, TS_CV_PluginWindow; a crop that doesn't
    -- fit the window's size now shows it whole, a red dot on the button)
    local cr = pw.crop
    local cropped = cr ~= nil and cr.on
    local tip = pw.strip and "Its own window is in ChannelView Strip"
      or pw.popped and "In a window of its own\nClick: back into this panel"
      or (cropped and cr.stale and ("The crop doesn't fit: the window is %d \u{00D7} %d, the crop was set at %d \u{00D7} %d.\n"
            .. "Shown whole. Set crop\u{2026} (panel menu) to set it again.\nClick: its controls")
            :format(cr.w, cr.h, cr.gw, cr.gh))
      or (cropped and "Cropped\nClick: its controls")
      or (pw.on and cr ~= nil and "Its own window\nClick: cropped")
      or (pw.on and "Its own window\nClick: its controls" or "Its controls\nClick: its own window")
    local bx, by = ImGui.GetCursorScreenPos(ctx)
    if W.icon_button(ctx, "gui##" .. fx.guid, cropped and "plugin_crop" or "plugin_gui", btn, pw.on or pw.popped,
        tip, cropped and C.COL.crop_on or C.COL.float_on) then
      req.toggle_gui = true
    end
    if cropped and cr.stale then
      ImGui.DrawList_AddCircleFilled(dl, bx + btn - 2, by + 2, 2.5, C.COL.warn)
    end
  end

  at(k)
  local floating = T.is_floating(track, fx.addr)
  if W.icon_button(ctx, "flt##" .. fx.guid, "float", btn, floating,
      floating and "Close plugin window" or "Open plugin window",
      C.COL.float_on) then
    req.toggle_float = true
  end

  at(k + 1)
  if W.icon_button(ctx, "mnu##" .. fx.guid, "menu", btn, false, "Panel menu") then
    req.open_menu = true
  end
end

-- Drawn in a child window of its own at x0, y0 (w x h), after the body:
-- over whatever the body put in a child of its own (a grid that scrolls),
-- which no channel of the panel's can be, and first for the clicks there.
-- fn(dl) draws it.
local function on_top(ctx, id, x0, y0, w, h, fn)
  ImGui.SetCursorScreenPos(ctx, x0, y0)
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, 0)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 0, 0)
  local ok = ImGui.BeginChild(ctx, id, math.max(1, w), math.max(1, h), 0,
    ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse | ImGui.WindowFlags_NoBackground)
  ImGui.PopStyleVar(ctx)
  ImGui.PopStyleColor(ctx)
  -- (ReaImGui: EndChild only when BeginChild returned true)
  if ok then
    fn(ImGui.GetWindowDrawList(ctx))
    ImGui.EndChild(ctx)
  end
end

-- With the header hidden (C.HIDE_HEAD) and P.MINI_BTNS set (the TCP
-- window's overview): bypass and float where the header has them, on a
-- small backing, so they're there while the header isn't
local function mini_buttons(ctx, dl, x, y, w, track, fx, enabled, req)
  local btn, gap = C.ICON_SIZE, 2
  local bx = x + w - (btn + gap) * 4 - 2 + (btn + gap)
  local fx_x = bx + btn + gap
  ImGui.DrawList_AddRectFilled(dl, bx - 3, y + 1, fx_x + btn + 3, y + btn + 5,
    U.with_alpha(C.COL.header_bg, 0xd8), 3.0)
  ImGui.SetCursorScreenPos(ctx, bx, y + 3)
  local byp_tip = enabled and "Bypass" or "Bypassed\nClick: enable"
  if C.POWER == "lamp" then
    if W.power_lamp(ctx, "byp##" .. fx.guid, btn, enabled, byp_tip) then req.toggle_bypass = true end
  elseif W.icon_button(ctx, "byp##" .. fx.guid, "power", btn, not enabled, byp_tip, C.COL.bypass_on) then
    req.toggle_bypass = true
  end
  ImGui.SetCursorScreenPos(ctx, fx_x, y + 3)
  local floating = T.is_floating(track, fx.addr)
  if W.icon_button(ctx, "flt##" .. fx.guid, "float", btn, floating,
      floating and "Close plugin window" or "Open plugin window", C.COL.float_on) then
    req.toggle_float = true
  end
end

-- A collapsed panel: a narrow bar with the name running down it, plus the
-- two controls worth reaching without expanding -- bypass and float.
local function draw_collapsed(ctx, dl, x, y, w, h, track, fx, enabled, req, meter)
  local btn = C.ICON_SIZE
  local cx = x + w * 0.5

  ImGui.SetCursorScreenPos(ctx, cx - btn * 0.5, y + 4)
  if W.icon_button(ctx, "xcol##" .. fx.guid, "expand", btn, false, "Expand") then
    req.toggle_collapse = true
  end

  ImGui.SetCursorScreenPos(ctx, cx - btn * 0.5, y + 4 + btn + 3)
  local byp_tip = enabled and "Bypass" or "Bypassed\nClick: enable"
  if C.POWER == "lamp" then
    if W.power_lamp(ctx, "xbyp##" .. fx.guid, btn, enabled, byp_tip) then req.toggle_bypass = true end
  elseif W.icon_button(ctx, "xbyp##" .. fx.guid, "power", btn, not enabled, byp_tip,
      C.COL.bypass_on) then
    req.toggle_bypass = true
  end

  ImGui.SetCursorScreenPos(ctx, cx - btn * 0.5, y + 4 + (btn + 3) * 2)
  local floating = T.is_floating(track, fx.addr)
  if W.icon_button(ctx, "xflt##" .. fx.guid, "float", btn, floating,
      floating and "Close plugin window" or "Open plugin window",
      C.COL.float_on) then
    req.toggle_float = true
  end

  -- oversampled: the lit switch under them, so a folded plugin still says so
  local rows = 3
  local os_st = T.os_state(track, fx)
  if os_st.lit then
    P.os_switch(ctx, cx - W.os_width(ctx, os_st.lit) * 0.5, y + 4 + (btn + 3) * 3, btn,
                track, fx, os_st)
    rows = 4
  end

  local text_y = y + 4 + (btn + 3) * rows + 4
  local avail = h - (text_y - y) - 4
  local name = U.fx_label(fx)

  -- Collapsed, the meter is the whole point: a folded-down chain still
  -- shows which compressor is working. It takes the lower half and the
  -- name takes what's left.
  if meter then
    local m_h = math.max(40, math.floor(avail * 0.55))
    local m_y = y + h - 4 - m_h
    draw_meter(ctx, dl, x + 4, m_y, w - 8, m_h, track, fx, meter)
    avail = (m_y - text_y) - 4
  end

  W.vertical_text(ctx, dl, cx, text_y, name,
    enabled and C.COL.header_text or C.COL.header_dim, math.max(0, avail))

  -- the whole bar is a grab handle and a right-click target
  ImGui.SetCursorScreenPos(ctx, x, y)
  ImGui.InvisibleButton(ctx, "cbar##" .. fx.guid, w, h,
    ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
  W.tip(ctx, "cbar##" .. fx.guid, name, ImGui.IsItemHovered(ctx), false)
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then req.open_menu = true end
  if ImGui.IsItemHovered(ctx) and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then
    req.toggle_collapse = true
  end
  if ImGui.IsItemActive(ctx) and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
    -- x and y are output slots in the Lua API and must be passed as
    -- nil; the button is the FOURTH argument, not the second.
    local dx = ImGui.GetMouseDragDelta(ctx, nil, nil, ImGui.MouseButton_Left)
    if math.abs(dx) >= C.DRAG_THRESHOLD then req.begin_drag = true end
  end
end

-- ---------------------------------------------------------------------
-- body
-- ---------------------------------------------------------------------

local function sgn(v) return (v > 0 and 1) or (v < 0 and -1) or 0 end

-- Brushed grain, the faceplate's (see draw_plate): a faint light line
-- every 3 px and a faint dark one every 7, lighter on a dark surface.
-- The lines are counted from `y0`, so sections and backgrounds in one grid
-- share one grain. `spans(y)` gives the x ranges a line at height y may
-- cover, as a flat { a1, b1, a2, b2 ... } list.
local function grain(dl, bg, y0, ya, yb, spans)
  local light = U.is_light(bg)
  local hi, lo = light and 0xffffff09 or 0xffffff04, light and 0x00000007 or 0x0000000b
  local function lines(col, step, off)
    local ly = y0 + off + math.ceil((ya - y0 - off) / step) * step
    while ly <= yb do
      local sp = spans(ly)
      for k = 1, #sp, 2 do
        ImGui.DrawList_AddLine(dl, sp[k], ly + 0.5, sp[k + 1], ly + 0.5, col, 1.0)
      end
      ly = ly + step
    end
  end
  lines(hi, 3, 2); lines(lo, 7, 4)
end

-- a finish with its strength, as one key (TS_CV_Mappings.fin_k)
P.fin_k = M.fin_k

-- A finish over a surface (TS_CV_Finish), laid from ox, oy. Brushed falls
-- back to the drawn grain when there are no images (an older ReaImGui).
local function finish_rect(ctx, dl, key, bg, x1, y1, x2, y2, ox, oy, box)
  if not key or not FN then return end
  -- a picture of your own (img:...)
  if key:sub(1, 4) == "img:" then FN.surface(ctx, dl, key, x1, y1, x2, y2, ox, oy, box) return end
  local base, k = key:match("^(.-)@(%d+)$")
  if base then key, k = base, tonumber(k) / 100 end
  if FN.image(ctx, key) then
    FN.rect(ctx, dl, key, x1, y1, x2, y2, ox, oy, box, k)
  elseif key == "brushed" then
    grain(dl, bg, oy, y1, y2, function() return { x1, x2 } end)
  end
end

-- Where a horizontal line at `y` is inside a shape's loops (outer and
-- holes, flat point lists offset by ox): the even-odd rule along the line,
-- against the vertical edges -- every edge of a traced shape is upright or
-- level.
local function loop_spans(loops, ox, y)
  local xs = {}
  for _, p in ipairs(loops) do
    local n = #p
    for i = 1, n, 2 do
      local j = (i + 2 > n) and 1 or i + 2
      local ya, yb = p[i + 1], p[j + 1]
      if p[i] == p[j] and ((ya <= y and y < yb) or (yb <= y and y < ya)) then xs[#xs + 1] = ox + p[i] end
    end
  end
  table.sort(xs)
  return xs
end

-- The same, kept `m` px clear of every edge, so the grain stays inside the
-- rounded corners: a line's spans at y, less what isn't inside at y - m
-- and y + m too, each end then pulled in by m.
local function inner_spans(loops, ox, oy, y, m)
  local function at(yy) return loop_spans(loops, ox, yy - oy) end
  local a, b, c = at(y), at(y - m), at(y + m)
  local out = {}
  for i = 1, #a, 2 do
    local lo, hi = a[i], a[i + 1]
    -- clip [lo, hi] against each of b's and c's spans in turn
    local cur = { lo, hi }
    for _, other in ipairs({ b, c }) do
      local nxt = {}
      for k = 1, #cur, 2 do
        for q = 1, #other, 2 do
          local l, h = math.max(cur[k], other[q]), math.min(cur[k + 1], other[q + 1])
          if h > l then nxt[#nxt + 1] = l; nxt[#nxt + 1] = h end
        end
      end
      cur = nxt
    end
    for k = 1, #cur, 2 do
      if cur[k + 1] - cur[k] > 2 * m then out[#out + 1] = cur[k] + m; out[#out + 1] = cur[k + 1] - m end
    end
  end
  return out
end
P._inner_spans = inner_spans    -- for the tests

-- A shape's outline as a path, its corners rounded (radius `r`, less where
-- an edge is too short for it): each corner is an arc from the incoming
-- edge's tangent point to the outgoing one's.
local function corner_arcs(pts, r, fn)
  local n = #pts // 2
  for m = 1, n do
    local pm = (m - 2) % n + 1
    local nm = m % n + 1
    local px, py = pts[2 * m - 1], pts[2 * m]
    local qx, qy = pts[2 * pm - 1], pts[2 * pm]
    local sx, sy = pts[2 * nm - 1], pts[2 * nm]
    local ax, ay = sgn(px - qx), sgn(py - qy)
    local bx, by = sgn(sx - px), sgn(sy - py)
    local rr = math.min(r, (math.abs(px - qx) + math.abs(py - qy)) / 2,
                           (math.abs(sx - px) + math.abs(sy - py)) / 2)
    local cx, cy = px - ax * rr + bx * rr, py - ay * rr + by * rr
    local a0 = math.atan(-by, -bx)
    local d = math.atan(ay, ax) - a0
    while d > math.pi do d = d - 2 * math.pi end
    while d < -math.pi do d = d + 2 * math.pi end
    fn(cx, cy, rr, a0, d)
  end
end

local function back_path(dl, ox, oy, pts, r)
  corner_arcs(pts, r, function(cx, cy, rr, a0, d)
    ImGui.DrawList_PathArcTo(dl, ox + cx, oy + cy, rr, a0, a0 + d, r > 6 and 0 or 4)
  end)
end

-- The same outline as points, each corner's arc in a few straight pieces,
-- for laying a finish inside rounder corners.
local function rounded_poly(pts, r)
  local out = {}
  corner_arcs(pts, r, function(cx, cy, rr, a0, d)
    local k = rr > 6 and 8 or 3
    for i = 0, k do
      local a = a0 + d * i / k
      out[#out + 1] = cx + rr * math.cos(a); out[#out + 1] = cy + rr * math.sin(a)
    end
  end)
  return out
end

-- Where a line at y crosses closed outlines (even-odd), left to right.
local function poly_spans(polys, ox, y)
  local xs = {}
  for _, p in ipairs(polys) do
    local n = #p // 2
    for i = 1, n do
      local j = i % n + 1
      local x1, y1, x2, y2 = p[2 * i - 1], p[2 * i], p[2 * j - 1], p[2 * j]
      if (y1 <= y) ~= (y2 <= y) then xs[#xs + 1] = ox + x1 + (y - y1) * (x2 - x1) / (y2 - y1) end
    end
  end
  table.sort(xs)
  return xs
end
P._poly_spans, P._rounded_poly = poly_spans, rounded_poly   -- for the tests

-- The corner radius of a background or section (Corners<n>): the usual
-- slight rounding, soft, or round -- half the shorter side, so a narrow
-- one's ends are fully round, but never past ROUND_MAX, so a wide one
-- doesn't round off its controls -- on a plain rectangle; any other shape
-- is drawn soft.
local ROUND_MAX = 28
local function corner_r(corners, w, h, plain)
  if corners == "round" and plain then return math.max(4, math.min(w / 2, h / 2, ROUND_MAX)) end
  if corners == "round" or corners == "soft" then return 10 end
  return 4
end
P.corner_r = corner_r

-- What a shape sits on: its section's faceplate, if the control it starts
-- from is in one, else the panel's own colour.
local function back_base(lay, item)
  if item and item.sec then
    local kind, pl = P.section_style(lay.sections[item.sec].by)
    if kind == "plate" then return pl.bg end
  end
  return C.COL.panel_bg
end

-- A background's key for joining: what it is, its finish and flake, so a
-- brushed aluminium and a plain one stay two shapes. Also gives the finish
-- (nil: plain) and whether it has the flake.
function P.back_key(ctl)
  local kind, pl = P.back_style(ctl.back)
  if not kind then return nil end
  local fin = P.fin_k(M.part_finish(kind, pl, ctl.finish, ctl.brush), ctl.fink)
  local mt = M.part_metal(kind, ctl.metal)
  local cn = M.corners_of(ctl.corners)
  return ctl.back .. (fin and ("/" .. fin) or "") .. (mt and "/m" or "") .. (cn and ("/c" .. cn) or ""), fin, mt, cn
end

-- The metallic flake -- or, given `finish`, that finish -- inside a traced
-- shape: the shape cut into bands at every corner's height, each band's
-- insides (by the even-odd rule) filled, tiled from the grid's origin so
-- joined shapes line up.
local function flake_shape(ctx, dl, gx0, gy0, loops, light, finish, bg, r)
  local ys = {}
  for _, p in ipairs(loops) do for i = 2, #p, 2 do ys[#ys + 1] = p[i] end end
  -- rounder corners: thin strips where the outline curves, each laid
  -- inside the curve
  local polys
  if r and r > 4 then
    polys = {}
    for k, p in ipairs(loops) do polys[k] = rounded_poly(p, r) end
    local n = #ys
    for i = 1, n do
      for dy = -r, r, 2.5 do ys[#ys + 1] = ys[i] + dy end
    end
  end
  table.sort(ys)
  for i = 1, #ys - 1 do
    local ya, yb = ys[i], ys[i + 1]
    if yb - ya > 0.5 then
      local xs = polys and poly_spans(polys, gx0, (ya + yb) / 2) or loop_spans(loops, gx0, (ya + yb) / 2)
      for k = 1, #xs - 1, 2 do
        if finish then
          -- Bright and Satin reflect once across the whole shape
          local box
          local fk = finish:match("^[^@]+")
          if (C.FINISH[fk] and C.FINISH[fk].stretch) or finish:sub(1, 4) == "img:" then
            local bx1, by1, bx2, by2 = math.huge, math.huge, -math.huge, -math.huge
            for j = 1, #loops[1], 2 do
              bx1 = math.min(bx1, loops[1][j]); bx2 = math.max(bx2, loops[1][j])
              by1 = math.min(by1, loops[1][j + 1]); by2 = math.max(by2, loops[1][j + 1])
            end
            box = { gx0 + bx1, gy0 + by1, gx0 + bx2, gy0 + by2 }
          end
          finish_rect(ctx, dl, finish, bg, xs[k] + 1, gy0 + ya, xs[k + 1] - 1, gy0 + yb, gx0, gy0, box)
        else
          W.flake_rect(ctx, dl, xs[k] + 1, gy0 + ya, xs[k + 1] - 1, gy0 + yb, light, gx0, gy0)
        end
      end
    end
  end
end

draw_backs = function(ctx, dl, gx0, gy0, lay)
  -- (controls' own backgrounds: Pro)
  if not TL then return end
  local rects, owner, finish, metal, corners = {}, {}, {}, {}, {}
  local function take(it)
    local k, fin, mt, cn = P.back_key(it.ctl)
    if k and it.sx then
      local y = it.sy or it.y
      rects[#rects + 1] = { it.sx, y, it.sx + it.sw, y + (it.sh or hy(it.h)), k }
      owner[#rects] = it
      finish[k], metal[k], corners[k] = fin, mt, cn
    end
  end
  for _, it in ipairs(lay.items) do take(it) end
  for _, sp in ipairs(lay.spacers or {}) do take(sp) end
  if #rects == 0 then return end
  local gaps = {}
  for _, g in ipairs(lay.gaps or {}) do gaps[#gaps + 1] = { g.x, g.x + g.w } end
  for _, sh in ipairs(TL.shapes(rects, gaps, 2)) do
    -- the control it starts from: the first of its key whose middle is in it
    local from
    for k, r in ipairs(rects) do
      if r[5] == sh.key and TL.inside(sh.outer, (r[1] + r[3]) / 2, (r[2] + r[4]) / 2) then from = owner[k] break end
    end
    local base = back_base(lay, from)
    local kind, pl = P.back_style(sh.key:match("^[^/]+"))
    local fill, edge
    if kind == "plate" then
      fill, edge = pl.bg, pl.border
    else
      fill = U.is_light(base) and mix(base, 0x000000ff, 0.10) or mix(base, 0xffffffff, 0.05)
      edge = 0x00000040
    end
    -- its corners: a plain rectangle can have fully round ends
    local bx1, by1, bx2, by2 = math.huge, math.huge, -math.huge, -math.huge
    for j = 1, #sh.outer, 2 do
      bx1 = math.min(bx1, sh.outer[j]); bx2 = math.max(bx2, sh.outer[j])
      by1 = math.min(by1, sh.outer[j + 1]); by2 = math.max(by2, sh.outer[j + 1])
    end
    local r = corner_r(corners[sh.key], bx2 - bx1, by2 - by1, #sh.outer == 8 and #sh.holes == 0)
    back_path(dl, gx0, gy0, sh.outer, r)
    ImGui.DrawList_PathFillConcave(dl, fill)
    -- a hole shows what's under the shape again
    for _, h in ipairs(sh.holes) do
      back_path(dl, gx0, gy0, h, r)
      ImGui.DrawList_PathFillConcave(dl, base)
    end
    local loops = { sh.outer }
    for _, h in ipairs(sh.holes) do loops[#loops + 1] = h end
    if finish[sh.key] then flake_shape(ctx, dl, gx0, gy0, loops, U.is_light(fill), finish[sh.key], fill, r) end
    if metal[sh.key] then flake_shape(ctx, dl, gx0, gy0, loops, U.is_light(fill), nil, nil, r) end
    back_path(dl, gx0, gy0, sh.outer, r)
    ImGui.DrawList_PathStroke(dl, edge, ImGui.DrawFlags_Closed, 1.0)
    for _, h in ipairs(sh.holes) do
      back_path(dl, gx0, gy0, h, r)
      ImGui.DrawList_PathStroke(dl, edge, ImGui.DrawFlags_Closed, 1.0)
    end
  end
end

-- The faceplate and extent of the panel being drawn (see draw_plate).
local cur_bg = { plate = nil, y = 0, h = 1 }

-- Whether REAPER's parameter modulation is switched on for a parameter
-- (LFO, audio control signal, MIDI or parameter link all hang off it).
-- Read once and kept until the project changes -- switching modulation on
-- or off is an edit like any other, so REAPER's change count moves -- with
-- a slow re-read as a backstop for anything that doesn't move it.
local mod_cache, mod_count, mod_at = {}, nil, 0
local MOD_BACKSTOP = 5
function P.mod_on(track, fx, p)
  local now = reaper.time_precise()
  local cc = reaper.GetProjectStateChangeCount(0)
  if cc ~= mod_count or now - mod_at > MOD_BACKSTOP then
    mod_cache, mod_count, mod_at = {}, cc, now
  end
  local k = fx.guid .. ":" .. p
  local v = mod_cache[k]
  if v == nil then
    local ok, s = reaper.TrackFX_GetNamedConfigParm(track, fx.addr, ("param.%d.mod.active"):format(p))
    v = ok and tonumber(s) == 1 or false
    -- a link from the rack shows as its ring, not this mark: the mark is
    -- for the parameter's own LFO or audio follower set in REAPER
    if v and MD.link_of(track, fx.guid, p) then
      local function on(key)
        local ok2, s2 = reaper.TrackFX_GetNamedConfigParm(track, fx.addr, ("param.%d.%s"):format(p, key))
        return ok2 and tonumber(s2) == 1
      end
      v = on("lfo.active") or on("acs.active") or false
    end
    mod_cache[k] = v
  end
  return v
end
function P.forget_mod(fx, p) mod_cache[fx.guid .. ":" .. p] = nil end

local range_hot = {}    -- "guid:param" -> the end under the pointer

-- The ends as values (the plugin's way up, not reversed), and what
-- dragging end e to value v does.
local function link_ends(track, link)
  if link.macro then
    local from, to = MD.range(link)
    return { from, to }, function(e, v)
      local a, b = MD.range(link)
      if e == 1 then MD.set_range(track, link, v, b) else MD.set_range(track, link, a, v) end
    end
  end
  return (MD.swing_ends(track, link)), function(e, v) MD.set_swing_end(track, link, e, v) end
end

local function clamp01(v) return math.max(0, math.min(1, v)) end

-- A link's handles on a control -- on a knob's ring, or beside a fader.
-- From a macro: its range's two ends, where the control sits at 0% (the
-- first) and at 100% (the second); they can cross, to run it backwards.
-- From a modulator: the two ends of its swing, where the control is with
-- the modulator at rest and at full; they can cross (it then works the
-- other way). `pos(v)` is where value v is drawn, `val(mx, my)`
-- the value at the pointer.
local function range_ends(ctx, track, link, rev, key, pos, val)
  local ends, set_end = link_ends(track, link)
  local hot
  for e, v0 in ipairs(ends) do
    local v = clamp01(v0)
    if rev then v = 1 - v end
    local hx, hy = pos(v)
    local id = ("##rangeend%d%s"):format(e, key)
    ImGui.SetCursorScreenPos(ctx, hx - 7, hy - 7)
    ImGui.InvisibleButton(ctx, id, 14, 14)
    local hov, act = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
    if hov or act then
      hot = e
      ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_Hand)
    end
    local tip
    if link.macro then
      tip = ("Value at %s of %s\nDrag: set"):format(e == 1 and "0%" or "100%", link.mod.name)
    else
      tip = ("%s swing, %s\nDrag: set"):format(link.mod.name, e == 1 and "at rest" or "at full")
    end
    W.tip(ctx, id, tip, hov and not act, false)
    if act and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
      local mx, my = ImGui.GetMousePos(ctx)
      local nv = val(mx, my)
      if rev then nv = 1 - nv end
      set_end(e, nv)
    end
  end
  range_hot[key] = hot
end

-- The ends as the ring / bar draws them (clamped, reversed if need be).
local function drawn_ends(track, link, rev)
  local ends = link_ends(track, link)
  local out = {}
  for i, v in ipairs(ends) do
    v = clamp01(v)
    out[i] = rev and (1 - v) or v
  end
  return out
end

-- A link on a fader: a bar beside it over where the source can take it,
-- the live dot, and the handles.
local function fader_pos(fd, v)
  local p = fd.p0 + (fd.p1 - fd.p0) * v
  if fd.v then return fd.x1 + 5, p end
  return p, fd.y1 + 2
end
local function fader_range(ctx, dl, track, link, fd, ring, rev, key)
  local ax, ay = fader_pos(fd, ring.lo)
  local bx, by = fader_pos(fd, ring.hi)
  ImGui.DrawList_AddLine(dl, ax, ay, bx, by, U.with_alpha(ring.col, ring.hot and 0xe0 or 0x90), ring.hot and 3.0 or 2.2)
  local lx, ly = fader_pos(fd, ring.live or 0)
  ImGui.DrawList_AddCircleFilled(dl, lx, ly, 2.6, ring.col, 10)
  range_ends(ctx, track, link, rev, key,
    function(v) return fader_pos(fd, v) end,
    function(mx, my)
      local q = fd.v and my or mx
      return clamp01((q - fd.p0) / (fd.p1 - fd.p0))
    end)
  for e, v in ipairs(ring.ends or {}) do
    local hx, hy = fader_pos(fd, v)
    ImGui.DrawList_AddCircleFilled(dl, hx, hy, 3.6, C.COL.panel_bg, 12)
    ImGui.DrawList_AddCircle(dl, hx, hy, 3.6, ring.col, 12, range_hot[key] == e and 2.4 or 1.6)
  end
end

-- The tab strip under a paged panel's header: a tab per page, its name
-- under a stripe in its colour (the theme's accent unless the page break
-- was given one), the open one lifted into the body. Click a tab, or
-- wheel over the strip, to change page; right-click a tab for its colour.
local tab_menu = nil   -- { guid, page, orig } while a tab's colour popup is open
-- where each panel's tabs were drawn last (guid -> { {x1, y1, x2, y2}, ... }),
-- and its colour popup asked for from elsewhere: for Edit layout, whose
-- own window lies over the panel it shows
P.tab_rects = {}
function P.open_tab_menu(guid, page) tab_menu = { guid = guid, page = page, open = true } end
local function draw_tab_strip(ctx, dl, x, y, w, fx, pages, cur, req)
  local guid = fx.guid
  local h = C.TAB_STRIP_H
  local rects = {}
  P.tab_rects[guid] = rects
  if tab_menu and tab_menu.guid == guid and tab_menu.open then
    tab_menu.open = nil
    tab_menu.orig = pages[tab_menu.page] and pages[tab_menu.page].cap
    ImGui.OpenPopup(ctx, "tabcol##" .. guid)
  end
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, C.COL.header_bg)
  ImGui.DrawList_AddLine(dl, x, y + h - 0.5, x + w, y + h - 0.5, C.COL.panel_border, 1.0)
  ImGui.SetCursorScreenPos(ctx, x, y)
  W.allow_overlap(ctx)
  ImGui.InvisibleButton(ctx, "tabs##" .. guid, math.max(1, w), h)
  if ImGui.IsItemHovered(ctx) then
    local wheel = W.control_wheel(ctx)
    if wheel ~= 0 then
      St.set_page(guid, math.max(1, math.min(#pages, cur - wheel)))
      W.take_wheel()
    end
  end
  W.push_small(ctx)
  -- measure the whole strip first, so P.width can size the panel to it
  -- from the next frame on (its guess by character count is only for
  -- the first)
  local need = C.PANEL_PAD * 2
  for _, pg in ipairs(pages) do
    need = need + ImGui.CalcTextSize(ctx, P.page_label(pg)) + TAB_PAD_X * 2 + TAB_GAP
  end
  strip_measured[tab_strip_key(pages)] = need
  local tx = x + C.PANEL_PAD
  local open_x1, open_x2
  -- the tabs share the strip's whole width (each its name's width at
  -- least; when the names don't fit that way, each just its own)
  local even = (w - C.PANEL_PAD * 2 - TAB_GAP * (#pages - 1)) / math.max(1, #pages)
  for _, pg in ipairs(pages) do
    if ImGui.CalcTextSize(ctx, P.page_label(pg)) + TAB_PAD_X * 2 > even then even = nil break end
  end
  for i, pg in ipairs(pages) do
    local label = P.page_label(pg)
    local tw, th = ImGui.CalcTextSize(ctx, label)
    local bw = even or (tw + TAB_PAD_X * 2)
    local on = (i == cur)
    local x1, y1, x2, y2 = tx, y + (on and 2 or 4), tx + bw, y + h
    rects[i] = { x1, y1, x2, y2 }
    ImGui.SetCursorScreenPos(ctx, x1, y1)
    W.allow_overlap(ctx)
    ImGui.InvisibleButton(ctx, "tab" .. i .. "##" .. guid, bw, y2 - y1,
      ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
    local hov = ImGui.IsItemHovered(ctx)
    if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then St.set_page(guid, i) end
    if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then
      tab_menu = { guid = guid, page = i, orig = pg.cap }
      ImGui.OpenPopup(ctx, "tabcol##" .. guid)
    end
    local fill = on and C.COL.panel_bg or (hov and C.COL.knob_body_hi or C.COL.toggle_off)
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2 + (on and 1 or 0), fill, 3.0,
      ImGui.DrawFlags_RoundCornersTop)
    ImGui.DrawList_AddRect(dl, x1 + 0.5, y1 + 0.5, x2 - 0.5, y2 + (on and 1.5 or 0.5),
      C.COL.panel_border, 3.0, ImGui.DrawFlags_RoundCornersTop, 1.0)
    local stripe = W.cap_col(pg.cap) or C.COL.accent
    if not on then stripe = U.with_alpha(stripe, 0xa0) end
    ImGui.DrawList_AddRectFilled(dl, x1 + 4, y1 + 2, x2 - 4, y1 + 4, stripe, 1.0)
    ImGui.DrawList_AddText(dl, x1 + (bw - tw) * 0.5, y1 + (y2 - y1 - th) * 0.5 + 1.5,
      on and C.COL.header_text or C.COL.label, label)
    if on then open_x1, open_x2 = x1, x2 end
    tx = x2 + TAB_GAP
  end
  W.pop_small(ctx)
  -- the open tab joins the body: no line along its foot
  if open_x1 then
    ImGui.DrawList_AddLine(dl, open_x1 + 1, y + h - 0.5, open_x2 - 1, y + h - 0.5, C.COL.panel_bg, 1.0)
  end
  -- its colour, from the cap swatches, previewed as you hover and kept
  -- when you pick (or put back when you cancel)
  if tab_menu and tab_menu.guid == guid and ImGui.BeginPopup(ctx, "tabcol##" .. guid) then
    local pg = pages[tab_menu.page]
    if pg then
      ImGui.TextDisabled(ctx, "Tab colour: " .. P.page_label(pg))
      ImGui.Separator(ctx)
      if ImGui.Selectable(ctx, "Theme accent##tabcol", pg.cap == nil, CK.KEEP_OPEN, 160, 0) then
        req.page_cap = { idx = pg.idx, cap = nil, save = true }
      end
      local from = W.cap_col(pg.cap) or C.COL.accent
      CK.cap_swatches(ctx, "tabcol" .. guid, pg.cap, from >> 8, "Tab colour",
        function(k, save) req.page_cap = { idx = pg.idx, cap = k, save = save } end,
        function() req.page_cap = { idx = pg.idx, cap = tab_menu.orig, save = true } end)
    end
    ImGui.EndPopup(ctx)
  elseif tab_menu and tab_menu.guid == guid then
    tab_menu = nil
  end
end

-- a control's lamp (TS_CV_FXTree T.lamp)
P.LAMP = T.LAMP
P.lamp = T.lamp

-- `panel_h` is the panel's FULL height, header included -- the same value
-- P.width() was given, so the column count here can't disagree with the
-- width the panel was allotted.
local function draw_controls(ctx, dl, x, y, w, panel_h, track, fx, layout, key, req, meter, io)
  local controls = layout.controls or {}
  -- in the rack, on a panel under three rows, the gain-reduction meter lies
  -- across the top, the width of the panel, and the grid starts under it
  if meter and P.RACK and P.rack_gr_across(fx.guid) then
    draw_meter_h(ctx, dl, x + C.PANEL_PAD, y + C.GRID_TOP_PAD, w - C.PANEL_PAD * 2, track, fx, meter)
    y = y + P.gr_strip_h()
    panel_h = panel_h - P.gr_strip_h()
    meter = nil
  end
  -- conditional controls left out, then paged: the strip under the
  -- header, then one page's controls below (the index lookup for the
  -- context menu still runs over the whole list)
  local page_controls = P.visible(controls, track, fx)
  local pages = P.pages(page_controls)
  -- a break's index is into the list it was split from; the colour menu
  -- wants the full list's (a hidden control before it shifts them)
  if pages and page_controls ~= controls then
    for _, pg in ipairs(pages) do
      if pg.ctl then
        for i, c in ipairs(controls) do if c == pg.ctl then pg.idx = i break end end
      end
    end
  end
  if pages then
    local cur = P.page_of(fx.guid, pages)
    draw_tab_strip(ctx, dl, x, y, w, fx, pages, cur, req)
    y = y + C.TAB_STRIP_H
    panel_h = panel_h - C.TAB_STRIP_H
    page_controls = pages[cur].controls
  end
  local lock = M.locked(layout)
  local lay = P.layout(page_controls, panel_h, lock)
  local h = panel_h - P.head_h() - P.footer_h()
  local scroll = P.scrolls(lay, panel_h, lock)

  local grid_x0 = x + C.PANEL_PAD
  local grid_w  = w - C.PANEL_PAD * 2
  -- Input and output meters take the two outside edges: in at the far
  -- left, out at the far right. Everything else sits between them.
  if io then
    local ok = draw_io(ctx, dl, grid_x0, grid_x0 + grid_w - C.IO_COL_W,
                       y + C.PANEL_PAD, C.IO_COL_W, h - C.PANEL_PAD * 2,
                       track, fx, T.get_enabled(track, fx.addr), io)
    if ok then
      if io_l(io) then grid_x0 = grid_x0 + C.IO_COL_W + C.PANEL_PAD end
      grid_w = grid_w - io_w(io)
    end
  end
  if meter then
    local mx = (C.METER_SIDE == "right")
      and (grid_x0 + grid_w - C.METER_COL_W)
      or  grid_x0
    local trace = St.is_gr_open(fx.guid) and C.GRV_W or 0
    local used = draw_meter(ctx, dl, mx, y + C.PANEL_PAD, C.METER_COL_W,
                            h - C.PANEL_PAD * 2, track, fx, meter, trace, req)
    if used > 0 then
      -- the trace, when open, sits on the grid's side of the meter
      if trace > 0 then used = used + trace + C.PANEL_PAD end
      grid_w = grid_w - used - C.PANEL_PAD
      if C.METER_SIDE ~= "right" then grid_x0 = grid_x0 + used + C.PANEL_PAD end
    end
  end

  -- in the rack a grid layout takes the width it has (P.layout_w), and a
  -- locked one wider than that scrolls sideways
  local hscroll = false
  if P.RACK and P.is_grid(page_controls) then
    lay = P.layout_w(page_controls, grid_w, lock, panel_h)
    scroll = false
    hscroll = lock and lay.width > grid_w + 0.5
  elseif P.is_grid(page_controls) then
    -- the width it has, for its items anchored across
    lay = P.layout(page_controls, panel_h, lock, grid_w)
  end

  -- a locked grid too tall to fit scrolls, its scrollbar in the panel's
  -- right edge, over the grid's own edge by what the padding can't hold
  local reg_x0 = grid_x0
  local reg_w = grid_w

  -- A grid narrower than the room it has is CENTRED in it. The panel has
  -- a minimum width, so a plugin with a single column of parameters would
  -- otherwise sit hard against the left edge with all the empty air on the
  -- right, which reads as a layout that went wrong rather than as a small
  -- plugin.
  if lay.width < grid_w then
    grid_x0 = grid_x0 + (grid_w - lay.width) * 0.5
  end
  local hreg_x0, hreg_w = grid_x0, grid_w

  if #lay.items == 0 and #lay.rules == 0 and #(lay.segs or {}) == 0 and #(lay.sections or {}) == 0 then
    -- with View > Float plugins without controls on, its own window is
    -- where it's played (P.AUTO_FLOAT, set by the window drawing it)
    local msg = P.AUTO_FLOAT and "auto float" or "no layout"
    local tw, th = ImGui.CalcTextSize(ctx, msg)
    ImGui.DrawList_AddText(dl, x + w * 0.5 - tw * 0.5, y + h * 0.5 - th - 6,
      C.COL.empty_text, msg)
    local msg2 = "click to set up"
    local tw2 = ImGui.CalcTextSize(ctx, msg2)
    ImGui.DrawList_AddText(dl, x + w * 0.5 - tw2 * 0.5, y + h * 0.5 + 2,
      C.COL.empty_text, msg2)
    ImGui.SetCursorScreenPos(ctx, x, y)
    if ImGui.InvisibleButton(ctx, "empty##" .. fx.guid, w, h) then
      req.open_editor = true
    end
    return
  end

  local gx0 = grid_x0
  local gy0 = y + C.GRID_TOP_PAD
  P.grid_at[fx.guid] = { x = gx0, y = gy0 }
  local nparams = reaper.TrackFX_GetNumParams(track, fx.addr)

  -- Locked, and taller than the panel: the grid goes in a child window of
  -- its own that scrolls up and down -- the meters beside it stay put. It
  -- reaches a few pixels past the grid each side, for the sections' and
  -- backgrounds' edges. The wheel turns a control under the pointer and
  -- scrolls anywhere else (see the end of this function).
  if scroll then
    local cx = reg_x0 - 4
    -- (cut a little inside the panel's edge, where the sections start
    -- unscrolled: with the header or foot hidden that's the panel's own)
    local ins = 3
    ImGui.SetCursorScreenPos(ctx, cx, y + ins)
    ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, 0)
    ImGui.PushStyleColor(ctx, ImGui.Col_ScrollbarBg, 0)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ScrollbarSize, C.SCROLL_W)
    -- (P.WHOLE_ROWS, the overview's medium rows: as many whole rows of
    -- controls as fit, none of the next showing)
    local ch = math.max(1, h - ins * 2)
    local n = P.WHOLE_ROWS and math.floor((h - C.GRID_TOP_PAD - C.PANEL_PAD) / C.CELL_H) or 0
    if n >= 1 then ch = math.min(ch, C.GRID_TOP_PAD + n * C.CELL_H - ins) end
    local ok = ImGui.BeginChild(ctx, "grid##" .. fx.guid, reg_w + 4 + math.max(0, C.PANEL_PAD - 1), ch, 0,
      ImGui.WindowFlags_NoScrollWithMouse)
    ImGui.PopStyleVar(ctx)
    ImGui.PopStyleColor(ctx, 2)
    if not ok then return end
    dl = ImGui.GetWindowDrawList(ctx)
    -- the whole grid's height, so there's something to scroll (less
    -- the cut: it scrolls as far as it did)
    ImGui.Dummy(ctx, 1, C.GRID_TOP_PAD + lay.height + C.PANEL_PAD - ins * 2)
    gy0 = gy0 - ImGui.GetScrollY(ctx)
  elseif hscroll then
    -- sideways, its scrollbar along the foot of the grid
    ImGui.SetCursorScreenPos(ctx, hreg_x0 - 4, y)
    ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, 0)
    ImGui.PushStyleColor(ctx, ImGui.Col_ScrollbarBg, 0)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ScrollbarSize, C.SCROLL_W)
    local ok = ImGui.BeginChild(ctx, "grid##" .. fx.guid, hreg_w + 8, h, 0,
      ImGui.WindowFlags_NoScrollWithMouse | ImGui.WindowFlags_HorizontalScrollbar)
    ImGui.PopStyleVar(ctx)
    ImGui.PopStyleColor(ctx, 2)
    if not ok then return end
    dl = ImGui.GetWindowDrawList(ctx)
    ImGui.Dummy(ctx, lay.width + 8, 1)
    gx0 = gx0 - ImGui.GetScrollX(ctx)
  end

  -- A faceplate's picture laid over the grid's area (Covers: Grid), so it
  -- lines up with the controls whatever the panel's width
  do
    local pl = C.plate_of(layout.plate)
    local fk = pl and M.finish(layout, pl)
    local sf = fk and M.surface_of(fk)
    if sf and sf.grid and FN and FN.surface then
      FN.surface(ctx, dl, fk, gx0, gy0, gx0 + lay.width, gy0 + lay.height, gx0, gy0)
    end
  end

  -- What's behind the rest (Layer back: a picture, an EQ curve, a
  -- visualiser): first, under the sections, the controls free to sit over it
  local behind = false
  for _, it in ipairs(lay.items) do if it.ctl.layer == "back" then behind = true break end end
  for _, im in ipairs(lay.images or {}) do if im.by.layer == "back" then behind = true break end end
  for _, cu in ipairs(lay.curves or {}) do if cu.by.layer == "back" then behind = true break end end
  if behind then
    -- (a picture behind the rest is a faceplate: its place to the pixel,
    -- not in from the cells' edges, so what's printed on it lines up with
    -- the controls placed over it)
    local m = 0
    for _, im in ipairs(FN and FN.draw_pic and lay.images or {}) do
      if im.by.layer == "back" then
        FN.draw_pic(ctx, dl, im.by.pic, gx0 + im.x + m, gy0 + im.y + m, gx0 + im.x + im.w - m, gy0 + im.y + im.h - m)
      end
    end
    for n, cu in ipairs(lay.curves or {}) do
      if cu.by.layer == "back" then
        P.draw_curve_item(ctx, dl, gx0 + cu.x, gy0 + cu.y, cu.w, cu.h, track, fx, layout, req, n, cu.by)
      end
    end
    for _, item in ipairs(lay.items) do
      local ctl = item.ctl
      if ctl.type == "vis" and ctl.layer == "back" then
        local vi = 0
        for k, c in ipairs(controls) do if c == ctl then vi = k break end end
        P.draw_vis_item(ctx, dl, gx0 + (item.sx or item.x), gy0 + (item.sy or item.y), item.pw or item.sw or hx(item.w),
          item.sh or hy(item.h), track, fx, layout, req, ctl, vi)
      end
    end
  end

  -- Styled sections first, behind everything: an inset
  -- just darker than the plate it's on (lighter on a dark one), with a
  -- shadowed top edge and a lit bottom one, or a faceplate of its own.
  -- They reach a few pixels into the divider gaps on either side.
  -- (a grid's are the rectangles they were drawn as)
  -- (Pro: without it, the theme's plain panel)
  for _, s in ipairs(ED.PRO and lay.sections or {}) do
    local kind, pl = P.section_style(s.by)
    local x1, y1 = gx0 + s.x - 3, gy0 - 3
    local x2, y2 = gx0 + s.x + s.w + 3, gy0 + lay.height + 2
    if s.y then x1, y1, x2, y2 = gx0 + s.x, gy0 + s.y, gx0 + s.x + s.w, gy0 + s.y + s.h end
    -- its corners (Corners<n> on the divider): a section is a plain
    -- rectangle, so round gives it fully round ends
    local r = corner_r(M.corners_of(s.by.corners), x2 - x1, y2 - y1, true)
    local function grained(fill)
      local fin = P.fin_k(M.part_finish(kind, pl, s.by.finish, s.by.brush), s.by.fink)
      local mt = M.part_metal(kind, s.by.metal)
      if r > 4 then
        -- the finish laid inside the rounder corners
        local loop = { { x1 + 1 - gx0, y1 + 1 - gy0, x2 - 1 - gx0, y1 + 1 - gy0,
                         x2 - 1 - gx0, y2 - 1 - gy0, x1 + 1 - gx0, y2 - 1 - gy0 } }
        if fin then flake_shape(ctx, dl, gx0, gy0, loop, U.is_light(fill), fin, fill, r - 1) end
        if mt then flake_shape(ctx, dl, gx0, gy0, loop, U.is_light(fill), nil, nil, r - 1) end
        return
      end
      finish_rect(ctx, dl, fin, fill, x1 + 1, y1 + 1, x2 - 1, y2 - 1, gx0, gy0)
      if mt then
        W.flake_rect(ctx, dl, x1 + 1, y1 + 1, x2 - 1, y2 - 1, U.is_light(fill), gx0, gy0)
      end
    end
    local inr = math.max(0, r - 1)
    if not kind then
      -- an outline alone (below)
    elseif kind == "plate" then
      ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, pl.bg, r)
      -- (a gradient of its own, Grad<n>)
      local g2 = s.by.grad and C.plate_of(s.by.grad.col)
      if g2 then P.fill_grad(dl, x1 + 1, y1 + 1, x2 - 1, y2 - 1, pl.bg, g2.bg, s.by.grad.dir) end
      grained(pl.bg)
      ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, pl.border, r, 0, 1.0)
      ImGui.DrawList_AddLine(dl, x1 + math.max(4, inr), y1 + 1, x2 - math.max(4, inr), y1 + 1, 0xffffff18, 1.0)
    else
      local base = C.COL.panel_bg
      local fill = U.is_light(base) and mix(base, 0x000000ff, 0.10) or mix(base, 0xffffffff, 0.05)
      ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, fill, r)
      grained(fill)
      ImGui.DrawList_AddLine(dl, x1 + math.max(3, inr), y1 + 0.5, x2 - math.max(3, inr), y1 + 0.5, 0x00000050, 1.0)
      ImGui.DrawList_AddLine(dl, x1 + math.max(3, inr), y2 - 0.5, x2 - math.max(3, inr), y2 - 0.5, 0xffffff18, 1.0)
      ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, 0x00000030, r, 0, 1.0)
    end
    -- its outline, in a colour of its own (Edge<n>)
    local edge = C.edge_rgba(s.by.edge)
    if edge then ImGui.DrawList_AddRect(dl, x1 + 0.5, y1 + 0.5, x2 - 0.5, y2 - 0.5, edge, r, 0, 1.0) end
  end

  -- a grid's pictures (image controls, Pro), behind the controls
  if FN and FN.draw_pic then
    -- (in from its cells' edges as the controls are)
    local m = C.CTL_MARGIN
    for _, im in ipairs(lay.images or {}) do
      if im.by.layer ~= "back" then
        FN.draw_pic(ctx, dl, im.by.pic, gx0 + im.x + m, gy0 + im.y + m, gx0 + im.x + im.w - m, gy0 + im.y + im.h - m)
      end
    end
  end

  -- Dividers first, so a control's hit area is never shadowed by a rule.
  -- (an across fader running over one cuts it: lay.rule_cuts)
  for ri, rx in ipairs(lay.rules) do
    local y = 2
    local cuts = lay.rule_cuts and lay.rule_cuts[ri]
    if cuts then
      table.sort(cuts, function(a, b) return a[1] < b[1] end)
      for _, cut in ipairs(cuts) do
        if cut[1] > y then
          ImGui.DrawList_AddLine(dl, gx0 + rx, gy0 + y, gx0 + rx, gy0 + cut[1], C.COL.knob_ring, 1.0)
        end
        if cut[2] > y then y = cut[2] end
      end
    end
    if lay.height - 2 > y then
      ImGui.DrawList_AddLine(dl, gx0 + rx, gy0 + y,
        gx0 + rx, gy0 + lay.height - 2, C.COL.knob_ring, 1.0)
    end
  end

  -- a grid's words (text controls)
  for _, tx in ipairs(lay.texts or {}) do
    -- (its other words while a rule holds)
    tx.text = tx.by.namew and track and M.name_when(tx.by, P.reader(track, fx, layout.controls)) or nil
    P.draw_text_item(ctx, dl, gx0, gy0, tx)
  end

  -- its EQ curves (curve controls): the canvas's bands in each place
  for n, cu in ipairs(lay.curves or {}) do
    if cu.by.layer ~= "back" then
      P.draw_curve_item(ctx, dl, gx0 + cu.x, gy0 + cu.y, cu.w, cu.h, track, fx, layout, req, n, cu.by)
    end
  end

  -- a grid's lines, from end to end
  for _, sg in ipairs(lay.segs or {}) do
    -- (an upright one stops just short of its ends, whichever way it runs)
    local d = (sg.x1 == sg.x2) and ((sg.y2 >= sg.y1) and 2 or -2) or 0
    ImGui.DrawList_AddLine(dl, gx0 + sg.x1, gy0 + sg.y1 + d, gx0 + sg.x2, gy0 + sg.y2 - d, sg.col or C.COL.knob_ring, 1.0)
  end

  -- Controls' own backgrounds, over the sections and the rules: controls
  -- side by side or stacked with the same background join into one shape
  -- (TS_CV_Tiles), across a divider too. Recomputed every frame from
  -- where the layout put them, so they follow every resize and reorder.
  draw_backs(ctx, dl, gx0, gy0, lay)

  -- The layout pass placed everything; this only has to draw it. Note the
  -- index into `controls` is tracked separately, because dividers take a
  -- place in the list but not in the grid.
  local ci = 0
  for _, item in ipairs(lay.items) do
    local ctl = item.ctl
    -- find this control's index in the source list for the context menu
    repeat ci = ci + 1 until controls[ci] == (ctl.from or ctl) or ci > #controls
    local i = ci

    ImGui.SetCursorScreenPos(ctx, gx0 + item.x, gy0 + item.y)

    -- a control on its own background's faceplate, or else its
    -- section's, takes that plate's inks
    local sec_saved
    local bkind, bpl = P.back_style(ctl.back)
    if bkind == "plate" then
      sec_saved = push_plate(bpl)
    elseif item.sec then
      local kind, pl = P.section_style(lay.sections[item.sec].by)
      if kind == "plate" then sec_saved = push_plate(pl) end
    end

    local id = ("c%d##%s_%d"):format(i, fx.guid, i)

    if ctl.type == "half_gap" then
      -- Nothing to draw: it's spacing for whatever comes after it (see
      -- P.layout, which normally leaves it out of lay.items). Guarded so
      -- one that does land here doesn't fall through to "out of range
      -- parameter" below: a half gap has no parameter.
    elseif ctl.type == "blank" then
      local _, _, act = W.blank(ctx, id)
      if act.right_click then req.ctx_control = i end

    elseif ctl.type == "curve" then
      P.draw_curve_item(ctx, dl, gx0 + item.x, gy0 + item.y, hx(item.w), hy(item.h), track, fx, layout, req, "f" .. i, ctl)

    elseif ctl.type == "text" then
      P.draw_text_item(ctx, dl, gx0, gy0, { x = item.x, y = item.y, w = hx(item.w), h = hy(item.h), by = ctl,
        text = ctl.namew and M.name_when(ctl, P.reader(track, fx, layout.controls)) or nil })

    elseif ctl.type == "image" then
      if FN and FN.draw_pic then
        local ix, iy = gx0 + item.x, gy0 + item.y
        FN.draw_pic(ctx, dl, ctl.pic, ix, iy, ix + hx(item.w), iy + hy(item.h))
      end

    elseif ctl.type == "vis" then
      -- a visualiser (Pro): its own roles drawn in its place (one behind
      -- the rest: drawn first, above)
      if ctl.layer ~= "back" then P.draw_vis_item(ctx, dl, gx0 + (item.sx or item.x), gy0 + (item.sy or item.y), item.pw or item.sw or hx(item.w),
        item.sh or hy(item.h), track, fx, layout, req, ctl, i) end

    elseif ctl.type == "act" then
      -- an act button (a Trimmer's Auto, Listen: TS_CV_TrimmerPanel)
      local aw, ah = item.pw or item.sw or hx(item.w), item.sh or hy(item.h)
      local ax, ay = gx0 + (item.sx or item.x), gy0 + (item.sy or item.y)
      if TRP and TR and TR.is(fx.name or "") then
        local act = TRP.draw_act(ctx, dl, ax, ay, aw, ah, track, fx, ctl, id)
        if act.right_click then req.ctx_control = i end
      else
        local _, _, act = W.blank(ctx, id)
        if act.right_click then req.ctx_control = i end
      end

    elseif ctl.type == "vu" then
      -- a VU meter (Pro): its face, and the switch under it
      local vw, vh = item.pw or item.sw or hx(item.w), item.sh or hy(item.h)
      local vx, vy = gx0 + (item.sx or item.x), gy0 + (item.sy or item.y)
      if VU then
        local act = VU.draw(ctx, dl, vx, vy, vw, vh, track, fx, ctl, id)
        if act.right_click then req.ctx_control = i end
        if act.src then req.vu_src = { idx = i, src = act.src } end
      else
        ImGui.DrawList_AddRectFilled(dl, vx + 1, vy + 1, vx + vw - 1, vy + vh - 1, 0x00000038, 3.0)
        local msg = "VU meter (Pro)"
        local tw, th = ImGui.CalcTextSize(ctx, msg)
        ImGui.DrawList_AddText(dl, vx + (vw - tw) * 0.5, vy + (vh - th) * 0.5, C.COL.header_dim, msg)
      end

    elseif M.is_virtual(ctl) then
      local act = draw_virtual(ctx, dl, id, ctl, item, fx, controls, key, track)
      if act and act.right_click then req.ctx_control = i end

    elseif not ctl.param or ctl.param < 0 or ctl.param >= nparams then
      -- The layout refers to a parameter this instance doesn't have --
      -- a plugin updated, or two different plugins sharing a name.
      --
      -- The cursor is already at this item's own cell -- SetCursorScreenPos
      -- above, from item.x/item.y, positions every item in lay.items the
      -- same way regardless of which branch below actually draws it, so this
      -- branch draws from the cursor rather than working a position out
      -- for itself.
      local px, py = ImGui.GetCursorScreenPos(ctx)
      ImGui.InvisibleButton(ctx, id, C.CELL_W, C.CELL_H)
      W.tip(ctx, "oob" .. id, ("Parameter %s out of range")
        :format(tostring(ctl.param)), ImGui.IsItemHovered(ctx), false)
      if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then req.ctx_control = i end
      local tw = ImGui.CalcTextSize(ctx, "!")
      ImGui.DrawList_AddText(dl, px + C.CELL_W * 0.5 - tw * 0.5,
        py + C.CELL_H * 0.5 - 6, C.COL.warn, "!")

    else
      local p        = ctl.param
      -- Reverse is applied at the BOUNDARY and nowhere else: the value
      -- is flipped on the way in and flipped back on the way out, so
      -- every widget, tooltip and default below deals in what the
      -- control shows and the plugin only ever sees its own numbers.
      -- Knobs, stepped knobs and toggles only -- a combo's steps are
      -- positions in the plugin's own scale, and mirroring those means
      -- mirroring the list, which is a different job. A stepped knob
      -- turns like a knob (see W.knob's step_norm), not a list, so it
      -- reverses the same way a plain one does.
      local rev      = ctl.invert and (ctl.type == "knob" or ctl.type == "toggle"
                                        or ctl.type == "stepped" or ctl.type == "dual"
                                        or ctl.type == "xy")
      -- Linked, the control follows its source: it's where the macro or
      -- modulator has it now, and the ring's handles set the range or
      -- swing; turning it moves the whole range.
      local link     = MD.link_of(track, fx.guid, p)
      local raw
      if link then raw = MD.live(track, link)
      else raw = reaper.TrackFX_GetParamNormalized(track, fx.addr, p) or 0 end
      local value    = rev and (1 - raw) or raw
      -- Taper<n>: how the plugin's own dial is turned against its parameter
      -- (place on the dial = parameter ^ taper)
      local taper    = ctl.taper and (ctl.type == "knob" or ctl.type == "fader") and ctl.taper or nil
      if taper then value = math.max(0, value) ^ taper end
      -- Span<n>: a dial over a part of its parameter
      local span     = (ctl.type == "knob" or ctl.type == "fader") and ctl.span or nil
      if span then value = M.span_in(span, value) end
      local function make_ring(lk, rv, pp)
        local lo, hi = MD.span(lk, track)
        local live = MD.live(track, lk)
        if rv then lo, hi, live = 1 - hi, 1 - lo, 1 - live end
        if span and pp == p then
          lo, hi, live = M.span_in(span, lo), M.span_in(span, hi), M.span_in(span, live)
          if lo > hi then lo, hi = hi, lo end
        end
        return { col = lk.mod.col, lo = lo, hi = hi, live = live,
                 hot = MR.hover == lk.mod.guid
                       or (MR.ctl_hover_prev and MR.ctl_hover_prev.guid == lk.mod.guid),
                 ends = drawn_ends(track, lk, rv), hot_end = range_hot[fx.guid .. ":" .. pp] }
      end
      local ring = link and make_ring(link, rev, p) or nil
      -- an XY pad's Y, a dual knob's inner knob: a link of its own
      local link2, ring2
      local p2x = (ctl.type == "xy" or ctl.type == "dual") and ctl.param2 or nil
      if p2x and p2x >= 0 and p2x < nparams then
        link2 = MD.link_of(track, fx.guid, p2x)
        if link2 then ring2 = make_ring(link2, ctl.invert2 and true or false, p2x) end
      end
      local cell_x, cell_y = gx0 + item.x, gy0 + item.y
      local cell_w, cell_h = item.pw or hx(item.w), item.fh or hy(item.h)
      W.last_knob, W.last_fader, W.last_xy = nil, nil, nil
      -- (your name for the choice it's on, when you've given one)
      local said_raw = U.fmt_value(track, fx.addr, p)
      local shown    = M.choice_text(key, p, said_raw, track, fx.addr)
      local _, pname = reaper.TrackFX_GetParamName(track, fx.addr, p, "")
      local label    = M.display_name(key, p, ctl.label, pname,
                                      ctl.live or layout.live)
      -- another name while a rule holds (Name when)
      if ctl.namew then label = M.name_when(ctl, P.reader(track, fx, layout.controls)) or label end
      -- Just the value. The plugin's name is on the header two
      -- centimetres away and the parameter index is an implementation
      -- detail -- neither is what you're hovering to find out.
      local tip      = shown
      local modded   = P.mod_on(track, fx, p)
      if modded then tip = (tip or "") .. "\nModulation on" end

      local changed, nv, act
      -- its name hidden (a flag bit): no room for it, and the name in the
      -- tooltip
      local nameless = ctl.noname and (label ~= "" or ctl.type == "dual" or ctl.type == "xy")
      local keep_lh, keep_gap, full_label = W.LABEL_H, C.LABEL_GAP, label
      if nameless then
        W.tip_name, label = label, ""
        W.LABEL_H, C.LABEL_GAP = 0, 0
      end
      if ctl.type == "xy" or ctl.type == "dual" then
        -- two parameters: an XY pad's X and Y, a concentric knob's ring and
        -- inner knob (Dual<n>); one not chosen yet, or out of range, shows ?
        local p2 = ctl.param2
        local ok2 = p2 ~= nil and p2 >= 0 and p2 < nparams
        local raw2 = ok2 and (reaper.TrackFX_GetParamNormalized(track, fx.addr, p2) or 0) or 0
        if link2 then raw2 = MD.live(track, link2) end
        local live2 = raw2
        local rev2 = ctl.invert2 and true or false
        if rev2 then raw2 = 1 - raw2 end
        local shown2 = ok2 and U.fmt_value(track, fx.addr, p2) or "?"
        local name1 = M.display_name(key, p, nil, pname, ctl.live or layout.live)
        local name2 = "?"
        if ok2 then
          local _, pn2 = reaper.TrackFX_GetParamName(track, fx.addr, p2, "")
          name2 = M.display_name(key, p2, nil, pn2, ctl.live or layout.live)
        end
        local mod2 = ok2 and P.mod_on(track, fx, p2) or false
        local name = (ctl.label and ctl.label ~= "") and ctl.label or (name1 .. " / " .. name2)
        -- (its name hidden: in the tooltip)
        if ctl.noname then W.tip_name, name = name, "" end
        local tip2 = name1 .. ": " .. (shown or "") .. "\n" .. name2 .. ": " .. shown2
          .. (ok2 and "" or "\nRight-click: choose second parameter")
          .. ((modded or mod2) and "\nModulation on" or "")
        local c1, v1, c2, v2
        if ctl.type == "xy" then
          local under = cur_bg.plate and cur_bg.plate.bg or C.COL.panel_bg
          c1, v1, c2, v2, act = W.xypad(ctx, id, gx0 + item.x, gy0 + item.y,
            item.pw or hx(item.w), hy(item.h), value, raw2, name,
            { cap = W.cap_col(ctl.cap), dim = not T.get_enabled(track, fx.addr),
              mod = modded or mod2, shown_x = shown, shown_y = shown2, tip = tip2, under = under })
          -- a double-click puts both back: Y here, X below
          if act.double_click and ok2 then
            reaper.TrackFX_SetParamNormalized(track, fx.addr, p2, U.param_default(track, fx.addr, p2))
          end
        else
          c1, v1, c2, v2, act = W.dual_knob(ctx, id, name, value, raw2,
            { size = ({ large = "large", xl = "xl" })[P.item_size(item) or ""], cap = W.cap_col(ctl.cap),
              dim = not T.get_enabled(track, fx.addr), mod1 = modded, mod2 = mod2,
              shown1 = shown, shown2 = shown2, tip = tip2,
              style = ctl.style, style2 = ctl.style2, look = ctl.look, look2 = ctl.look2, vin = ctl.vin,
              img = ctl.img, img2 = ctl.img2, blank = ctl.scale == "blank", h = cell_h })
          -- a double-click puts back the one under the pointer: the inner
          -- knob's here, the ring's below
          if act.double_click == "inner" then
            if ok2 then
              reaper.TrackFX_SetParamNormalized(track, fx.addr, p2, U.param_default(track, fx.addr, p2))
            end
            act.double_click = nil
          end
        end
        -- Ctrl+click: a value typed for the half it was on (P.type_half
        -- keeps which while the box is open)
        if act.type_in then P.type_half[id] = act.type_in end
        local second = P.type_half[id] == "inner" or P.type_half[id] == "y"
        local typed = W.type_box(ctx, id, act.type_in and true or false,
          second and name2 or name1, second and shown2 or shown)
        if typed and (ok2 or not second) then
          local tn = require("TS_CV_Units").typed_norm(track, fx.addr, second and p2 or p, typed)
          if tn and second then v2, c2 = rev2 and (1 - tn) or tn, true
          elseif tn then v1, c1 = rev and (1 - tn) or tn, true end
        end
        if c2 and ok2 then
          local pv2 = rev2 and (1 - v2) or v2
          if link2 then MD.shift_link(track, link2, pv2 - live2)
          else reaper.TrackFX_SetParamNormalized(track, fx.addr, p2, pv2) end
          TP.touched(track, fx.guid, p2)
          ML.set_target(track, fx.guid, fx.addr, p2, "cv")
        end
        changed, nv = c1, v1
      elseif ctl.type == "toggle" then
        -- your names for its two states, when you've given them
        local st = M.state_text(key, p, raw, shown)
        local lit = W.lit_col(ctl.cap)
        -- (on a grid any width: its own size, not its place's)
        local size = P.item_size(item)
        if lay.grid then size = (ctl.size == "small" or item.h <= 1) and "small" or nil end
        local said = M.button_text(key, p, raw, shown)
        changed, nv, act = W.toggle(ctx, id, label, value, st,
          { tooltip = (size == "small") and (full_label .. ": " .. (st or "")) or st,
            text = said or ((size == "small") and full_label or nil), w = (lay.grid and not ctl.img) and hx(item.w) or nil,
            under = M.under_text(st, said, value >= 0.5) or false,
            on_col = lit, size = size, style = ctl.style, mod = modded, img = ctl.img })
      elseif ctl.type == "combo" and item.kind == "buttons" then
        -- its choices as buttons: the plugin's own names (button_choices),
        -- or yours
        local list = ctl.slot_steps or M.choice_list(key, p, button_choices(track, fx.addr, p, key, ctl.nbtn), track, fx.addr)
        local lit = W.lit_col(ctl.cap)
        -- a colour of its own for each choice you've given one
        local on_cols
        if ctl.ccols then
          on_cols = {}
          for i, e in ipairs(list) do on_cols[i] = W.lit_col(M.choice_col(ctl, e.raw or e.text)) end
        end
        changed, nv, act = W.button_row(ctx, id, label, value, list,
          { dir = ctl.buttons, n = ctl.nbtn, w = hx(item.w), h = hy(item.h),
            leds = ctl.leds, ledn = ctl.ledn, upto = ctl.upto, pattern = P.step_pattern(ctl), img = ctl.img,
            nobtn = ctl.nobtn, gap = ctl.bgap, place = ctl.place, rev = ctl.invert, short = item.short, tooltip = tip, on_col = lit, on_cols = on_cols, style = ctl.style, mod = modded })
      elseif ctl.type == "combo" and ctl.slot_steps then
        -- (Console 1's modules: its list is the loaded module's own)
        local list, cur = ctl.slot_steps, nil
        for _, e in ipairs(list) do if not cur or math.abs(e.norm - raw) < math.abs(cur.norm - raw) then cur = e end end
        for _, e in ipairs(list) do if e.text == shown then cur = e end end
        changed, nv, act = W.combo(ctx, id, label, value, shown, nil,
          { tooltip = tip, steps = list, current = cur and cur.text, list_step = true, w = hx(item.w), mod = modded,
            style = ctl.style, box = P.box_col(ctl), small_text = ctl.size == "small" or nil, ink = W.lit_col(ctl.cap) })
        if act.step then
          local to = P.step_choice(list, cur and cur.text, raw, act.step, act.wrap)
          if to then nv, changed = to, true end
        end
      elseif ctl.type == "combo" then
        -- Its list is read from the plugin when it's opened (and kept while
        -- it's open), or when an arrow or the wheel steps it; a plugin that
        -- can't name its settings that way is swept once (combo_steps).
        local rk = key .. ":" .. p
        local lv = live_lists[id]
        local open = ImGui.IsPopupOpen(ctx, id .. "_choices")
        if lv and not open and not pending_open[id] then live_lists[id], lv = nil, nil end
        local by_name = readable[rk] ~= false
        local steps
        if lv then steps = lv
        elseif by_name then steps = nil
        else steps = M.choice_list(key, p, combo_steps(track, fx.addr, p, key), track, fx.addr) end
        changed, nv, act = W.combo(ctx, id, label, value, shown,
          step_norm(track, fx.addr, p, key),
          { tooltip     = item.short and (label .. ": " .. (tip or "")) or tip,
            steps       = steps,
            current     = (lv and by_name) and shown or nil,
            open_now    = pending_open[id],
            list_step   = by_name,
            short       = item.short,
            w           = (M.combo_cells(ctl) > 1 or lay.grid) and hx(item.w) or nil,
            mod         = modded,
            style       = ctl.style,
            box         = P.box_col(ctl),
            small_text  = ctl.size == "small" or nil,
            -- its text in the current choice's colour, else the control's
            ink         = W.lit_col(M.choice_col(ctl, said_raw)) or W.lit_col(ctl.cap),
            ink_of      = ctl.ccols and function(sv) return W.lit_col(M.choice_col(ctl, sv.raw or sv.text)) end or nil })
        pending_open[id] = nil
        local typed = W.type_box(ctx, id, act and act.type_in, label, shown)
        local function read_now()
          local list, later = P.read_choices(track, fx.addr, p, key)
          -- (not now, playing say, isn't never: asked again next time)
          if not later then readable[rk] = list ~= nil end
          return list and M.choice_list(key, p, list, track, fx.addr)
        end
        if typed then
          -- Ctrl+click: a setting by its name or its number; a parameter
          -- with no list of settings takes it as a knob does
          local UN = require("TS_CV_Units")
          local list = by_name and read_now()
            or M.choice_list(key, p, combo_steps(track, fx.addr, p, key, true) or nil, track, fx.addr)
          local to = list and UN.typed_choice(list, typed, said_raw) or UN.typed_norm(track, fx.addr, p, typed)
          if to then nv, changed = to, true end
        elseif act and act.want_steps then
          -- read it now, and open it next frame
          local list = by_name and read_now()
          if list then
            live_lists[id], pending_open[id] = list, true
          elseif combo_steps(track, fx.addr, p, key, true) then
            pending_open[id] = true
          end
        elseif act and act.step then
          local list = by_name and read_now()
          local to = list and P.step_choice(list, shown, raw, act.step, act.wrap)
          if to then nv, changed = to, true
          elseif not list then
            -- (can't be read by name: along its own steps instead)
            local sn = step_norm(track, fx.addr, p, key)
            local d = (sn or C.WHEEL_STEP) * act.step
            nv, changed = math.max(0, math.min(1, raw + d)), true
          end
        end
      elseif ctl.type == "fader" then
        -- A fader's item already claims a whole column at the panel's
        -- full height (see P.layout) -- SetCursorScreenPos above put the
        -- cursor at its top-left for that reason, but W.fader wants an
        -- explicit rect of its own rather than the ambient cursor, so
        -- it's recomputed here from the same item.x/item.y. Centred at
        -- C.FADER_W within the column, the same width the channel
        -- strip's own fader uses, rather than stretched to the full
        -- CELL_W -- a fader needs a defined width to grab, not a whole
        -- cell. `value` is the plain normalized parameter (rev already
        -- applied above), not REAPER's volume taper -- there is no
        -- taper to speak of for an arbitrary plugin parameter, and
        -- W.fader doesn't care what 0..1 means, only that the caller
        -- does.
        local look = (ctl.style or ctl.cap) and { style = ctl.style, cap = W.cap_col(ctl.cap) } or nil
        -- (no style of its own: Options' default fader)
        if C.DEF.fader and not ctl.style then
          look = { style = C.DEF.fader, cap = W.cap_col(ctl.cap or C.DEF.fader_cap) }
        end
        local unity = ctl.bipolar and 0.5 or nil
        local under = cur_bg.plate and cur_bg.plate.bg or C.COL.panel_bg
        if ctl.img and W.picture(ctx, ctl.img, ctl.img.kind == "cap" and ctl.img.file or nil) then
          -- a picture of your own (Style > Image...): the whole of its place
          if link then W.allow_overlap(ctx) end
          local fw_ = item.pw or item.sw or hx(item.w)
          local fh_ = item.sh or (lay.grid and hy(item.h)) or lay.height
          changed, nv, act = W.picture_fader(ctx, id, gx0 + (item.sx or item.x), gy0 + (item.sy or item.y), fw_, fh_,
            value, ctl.img, ctl.dir, label .. "   " .. shown)
          if modded then W.mod_corner(dl, gx0 + (item.sx or item.x) + fw_, gy0 + (item.sy or item.y), 6, under) end
        elseif P.fader_kind(ctl) == "column" then
          local cw = hx(item.w)
          local fw = ctl.thin and 14 or C.FADER_W
          local fx0 = gx0 + item.x + (cw - fw) * 0.5
          local fy0 = gy0 + item.y
          -- linked: its handles sit at its edge and must win the pointer
          if link then W.allow_overlap(ctx) end
          -- (on a grid, the height of its place)
          changed, nv, act = W.fader(ctx, id, fx0, fy0, fw, lay.grid and hy(item.h) or lay.height,
            value, label .. "   " .. shown, unity, false, look)
          if modded then
            -- top right of the fader's column, against the panel under it
            W.mod_corner(dl, fx0 + fw, fy0, 6, under)
          end
        else
          -- placed among the controls: its name over it, its value under
          if link then W.allow_overlap(ctx) end
          changed, nv, act = W.param_fader(ctx, id, gx0 + item.x, gy0 + item.y,
            item.pw or hx(item.w), hy(item.h), value, label, shown,
            { dir = ctl.dir, thin = ctl.thin, unity = unity, look = look,
              tip = label .. "   " .. shown, mod = modded and under or nil })
        end
      elseif ctl.type == "stepped" then
        local size = P.item_size(item)
        local st = step_norm(track, fx.addr, p, key)
        -- Same dial as a plain knob, quantised to the parameter's own
        -- step grid (see W.knob's step_norm), which needs only the step
        -- SIZE -- a cheap native read, no sweep. The readout text above
        -- is already the plugin's own formatted value for any control
        -- type, choice name included.
        -- The plugin's own choices, once they've been read (the same list
        -- a dropdown shows): the knob lands only on those. Until then, or
        -- when the plugin can't be swept, the even step grid.
        local snaps
        local list = combo_steps(track, fx.addr, p, key)
        if type(list) == "table" and #list > 1 then
          snaps = {}
          for i = 1, #list do snaps[i] = rev and (1 - list[i].norm) or list[i].norm end
        end
        changed, nv, act = W.knob(ctx, id, label, value, shown,
          { bipolar = ctl.bipolar, arc = ctl.arc, arc_col = ctl.arcc and W.cap_col(ctl.arcc), tooltip = tip, dim = not T.get_enabled(track, fx.addr),
            step_norm = st, snaps = snaps, mod = modded, ring = ring, lamp = P.lamp(track, fx, layout, p),
            style = ctl.style, cap = W.cap_col(ctl.cap), size = size, look = ctl.look, img = ctl.img, vin = ctl.vin,
            h = cell_h, place = ctl.place, blank = ctl.scale == "blank",
            scale = P.knob_scale(track, fx, p, key, ctl, size, rev, st) })
      else
        local size = P.item_size(item)
        changed, nv, act = W.knob(ctx, id, label, value, shown,
          { bipolar = ctl.bipolar, arc = ctl.arc, arc_col = ctl.arcc and W.cap_col(ctl.arcc), tooltip = tip, dim = not T.get_enabled(track, fx.addr),
            style = ctl.style, cap = W.cap_col(ctl.cap), size = size, mod = modded, ring = ring, look = ctl.look,
            lamp = P.lamp(track, fx, layout, p), img = ctl.img, vin = ctl.vin,
            h = cell_h, place = ctl.place, blank = ctl.scale == "blank",
            scale = P.knob_scale(track, fx, p, key, ctl, size, rev, nil) })
      end

      if nameless then
        W.LABEL_H, C.LABEL_GAP, W.tip_name = keep_lh, keep_gap, nil
        label = full_label
      end
      if act and act.double_click then
        local d = U.param_default(track, fx.addr, p)
        nv, changed = rev and (1 - d) or d, true
        if taper then nv = nv ^ taper end
        if span then nv = M.span_in(span, nv) end
      end
      -- Ctrl+click (Cmd on a Mac) a knob or fader: a value typed in
      if ctl.type == "knob" or ctl.type == "stepped" or ctl.type == "fader" then
        local typed = W.type_box(ctx, id, act and act.type_in, label, shown)
        local tn = typed and require("TS_CV_Units").typed_norm(track, fx.addr, p, typed)
        if tn then
          nv, changed = rev and (1 - tn) or tn, true
          if taper then nv = nv ^ taper end
          if span then nv = M.span_in(span, nv) end
        end
      end
      if changed then
        if span then nv = M.span_out(span, nv) end
        if taper then nv = math.max(0, nv) ^ (1 / taper) end
        local pv = rev and (1 - nv) or nv
        if link then MD.shift_link(track, link, pv - raw)
        else reaper.TrackFX_SetParamNormalized(track, fx.addr, p, pv); TP.follow_link(track, fx.addr, p) end
        -- A measured plugin relearns its zero point when it's changed (not
        -- for its make-up, which the probe follows).
        TP.touched(track, fx.guid, p)
        -- the MIDI learn bar's "last touched"
        ML.set_target(track, fx.guid, fx.addr, p, "cv")
      end
      if act and act.right_click then req.ctx_control = i end
      -- the rack: a knob has its ring; anything else a corner in the
      -- modulator's colour. Where it is, for the hover lines.
      local kn = W.last_knob
      local tx, ty = cell_x + cell_w * 0.5, cell_y + cell_h * 0.5
      if kn then tx, ty = kn.cx, kn.cy end
      local fd = (not kn) and W.last_fader or nil
      local xy = (ctl.type == "xy") and W.last_xy or nil
      local dk = (kn and kn.dual) and kn or nil
      local k1, k2 = fx.guid .. ":" .. p, p2x and (fx.guid .. ":" .. p2x) or nil
      local rev_2 = ctl.invert2 and true or false
      -- which of a two-parameter control's the pointer is over: an XY pad's
      -- right half is Y, a dual knob's middle its inner knob
      local function second_under()
        local mx, my = ImGui.GetMousePos(ctx)
        if xy then return mx > (xy.x1 + xy.x2) * 0.5 end
        if dk then return (mx - dk.cx) ^ 2 + (my - dk.cy) ^ 2 <= (dk.ri * 1.15) ^ 2 end
        return false
      end
      if xy then
        -- bars along the pad's foot (X) and left side (Y), handles on them
        local fX = { v = false, p0 = xy.x1, p1 = xy.x2, y1 = xy.bottom }
        local fY = { v = true, p0 = xy.y2, p1 = xy.y1, x1 = xy.left - 7 }
        if link and ring then fader_range(ctx, dl, track, link, fX, ring, rev, k1) end
        if link2 and ring2 then fader_range(ctx, dl, track, link2, fY, ring2, rev_2, k2) end
      elseif dk then
        -- the ring's link round the outside, the inner knob's just outside it
        if link and ring then W.mod_ring(dl, dk.cx, dk.cy, dk.r, ring) end
        if link2 and ring2 then
          W.mod_ring(dl, dk.cx, dk.cy, dk.ri, ring2)
          range_ends(ctx, track, link2, rev_2, k2,
            function(v) return W.ring_point(dk.cx, dk.cy, dk.ri, v) end,
            function(mx, my) return W.ring_value(dk.cx, dk.cy, mx, my) end)
        end
      end
      if link and kn then
        range_ends(ctx, track, link, rev, fx.guid .. ":" .. p,
          function(v) return W.ring_point(kn.cx, kn.cy, kn.r, v) end,
          function(mx, my) return W.ring_value(kn.cx, kn.cy, mx, my) end)
      end
      if link and fd and ring then fader_range(ctx, dl, track, link, fd, ring, rev, fx.guid .. ":" .. p) end
      if link2 then
        local x2, y2 = tx, ty
        if xy then x2, y2 = xy.left - 2, (xy.y1 + xy.y2) * 0.5 end
        MR.note_target(link2.mod.guid, fx.guid, p2x, x2, y2)
        if not MR.drag then
          local mx, my = ImGui.GetMousePos(ctx)
          if mx >= cell_x and mx < cell_x + cell_w and my >= cell_y and my < cell_y + cell_h
             and (second_under() or not link) then
            MR.note_ctl_hover(link2.mod.guid, link2.out, x2, y2)
          end
        end
      end
      if link then
        if not ring or not (kn or fd or xy) then W.mod_corner_col(dl, cell_x + cell_w, cell_y, 6, link.mod.col) end
        MR.note_target(link.mod.guid, fx.guid, p, tx, ty)
        -- under the pointer: its line back to the modulator
        if not MR.drag then
          local mx, my = ImGui.GetMousePos(ctx)
          if mx >= cell_x and mx < cell_x + cell_w and my >= cell_y and my < cell_y + cell_h
             and not (link2 and second_under()) then
            local hx_, hy_ = tx, ty
            if xy then hx_, hy_ = (xy.x1 + xy.x2) * 0.5, xy.bottom + 2 end
            MR.note_ctl_hover(link.mod.guid, link.out, hx_, hy_)
          end
        end
      elseif CT.on[fx.guid .. ":" .. p] then
        -- on its container's own panel too (TS_CV_Containers)
        W.mod_corner_col(dl, cell_x + cell_w, cell_y, 6, C.COL.brk_container)
      end
      -- a modulator's link being dragged in: this control takes it
      if MR.drag_for(track) then
        local mx, my = MR.drop_at(ctx, ImGui)
        if mx >= cell_x and mx < cell_x + cell_w and my >= cell_y and my < cell_y + cell_h then
          local col = MR.drag.mod.col
          -- a two-parameter control: the half (or middle) under the pointer
          local second = p2x and p2x >= 0 and p2x < nparams and second_under()
          local dp, dwas = p, link
          if second then dp, dwas = p2x, link2 end
          if xy then
            local mid = (xy.x1 + xy.x2) * 0.5
            local ax0 = second and mid or (xy.left)
            local ax1 = second and (xy.x2 + 5) or mid
            ImGui.DrawList_AddRect(dl, ax0, xy.y1 - 5, ax1, xy.bottom, col, 3, 0, 2.0)
            local t = second and "Y" or "X"
            local tw = ImGui.CalcTextSize(ctx, t)
            ImGui.DrawList_AddText(dl, (ax0 + ax1 - tw) * 0.5, xy.y1, col, t)
          elseif dk then
            if second then ImGui.DrawList_AddCircle(dl, dk.cx, dk.cy, dk.ri + 3, col, 32, 2.0)
            else ImGui.DrawList_AddCircle(dl, dk.cx, dk.cy, dk.r + 9, col, 32, 2.0) end
          elseif kn then ImGui.DrawList_AddCircle(dl, kn.cx, kn.cy, kn.r + 9, col, 32, 2.0)
          else ImGui.DrawList_AddRect(dl, cell_x + 1, cell_y + 1, cell_x + cell_w - 1, cell_y + cell_h - 1, col, 4, 0, 2.0) end
          if MR.let_go(ctx, ImGui) then
            req.mod_drop = { mod = MR.drag.mod, k = MR.drag.k or 1, path = fx.path_t, param = dp,
                             guid = fx.guid, was = dwas, label = label , centre = ctl.bipolar or nil }
          end
        end
      end
    end

    -- No remove badge on a parameter cell. A control is taken off a panel
    -- from the setup dialog or the cell's own right-click menu, and a
    -- permanent x over every knob buys nothing for that -- unlike a send,
    -- which has nowhere else to be removed from.
    if sec_saved then pop_plate(sec_saved) end
  end

  -- half-gaps: nothing to draw, but a right-click on one opens its menu
  -- (it can have a background)
  for _, sp in ipairs(lay.spacers or {}) do
    local si
    for k, c in ipairs(controls) do if c == sp.ctl then si = k break end end
    if si then
      ImGui.SetCursorScreenPos(ctx, gx0 + sp.sx, gy0 + sp.y)
      local _, _, act = W.blank(ctx, ("g%d##%s_%d"):format(si, fx.guid, si), sp.sw, hy(sp.h))
      if act.right_click then req.ctx_control = si end
    end
  end

  if scroll or hscroll then
    -- the wheel, when no control under the pointer took it this frame
    if ImGui.IsWindowHovered(ctx) and not W.wheel_taken() then
      local wheel = ImGui.GetMouseWheel(ctx)
      if wheel ~= 0 then
        if scroll and P.WHOLE_ROWS then
          -- a row at a time, landing on whole rows
          local r = math.floor(ImGui.GetScrollY(ctx) / C.CELL_H + 0.5) - (wheel > 0 and 1 or -1)
          ImGui.SetScrollY(ctx, math.max(0, r) * C.CELL_H)
        elseif scroll then ImGui.SetScrollY(ctx, ImGui.GetScrollY(ctx) - wheel * C.CELL_H * 0.5)
        else ImGui.SetScrollX(ctx, ImGui.GetScrollX(ctx) - wheel * C.CELL_W * 0.5) end
        W.take_wheel()
      end
    end
    W.park(ctx)
    ImGui.EndChild(ctx)
  end
end

-- ---------------------------------------------------------------------
-- faceplates
-- ---------------------------------------------------------------------
-- A panel with a faceplate (C.PLATES) is drawn with the palette's panel
-- colours swapped for the plate's own for the length of its draw, and put
-- back after. Everything inside -- header, labels, values, icons, scale
-- ticks, dividers -- already reads those palette entries, so one swap
-- retints the lot and no widget needs to know faceplates exist. The
-- tooltip and anything else painted after the panels sees the theme again.
-- Bypass keeps its own header colour: a bypassed plugin must still look
-- bypassed on any faceplate.
local PLATE_INKS = {
  panel_bg = "bg", panel_border = "border", header_bg = "head",
  header_text = "text", header_dim = "dim", label = "text", value = "dim",
  icon = "dim", knob_ring = "tick", empty_text = "dim",
}
-- (icon_hot is left alone: a hovered header button lights a dark square
-- behind its icon on every faceplate, so the hot icon stays the theme's
-- light one.)

push_plate = function(pl)
  local saved = {}
  for k, f in pairs(PLATE_INKS) do
    saved[k] = C.COL[k]
    C.COL[k] = pl[f]
  end
  return saved
end

pop_plate = function(saved)
  for k, v in pairs(saved) do C.COL[k] = v end
end

mix = function(col, to, t)
  local out = 0
  for _, sh in ipairs({ 24, 16, 8 }) do
    local a, b = (col >> sh) & 0xff, (to >> sh) & 0xff
    out = out | (math.floor(a + (b - a) * t + 0.5) << sh)
  end
  return out | (col & 0xff)
end

-- The background at height `yy` of the panel being drawn: what draw_plate
-- painted there (gradient included), or the flat panel colour. The trace's
-- fade blends into this.
-- (cur_bg is declared further up, before draw_controls, which uses it too)
bg_at = function(yy)
  local pl = cur_bg.plate
  if not (pl and C.EFFECT_3D) then return C.COL.panel_bg end
  local sh = (pl.sheen or 1) * (C.LIGHT or 100) / 100
  local split = cur_bg.y + cur_bg.h * 0.4
  if yy <= split then
    local t = math.max(0, math.min(1, (yy - cur_bg.y) / math.max(1, split - cur_bg.y)))
    return mix(mix(pl.bg, 0xffffffff, 0.08 * sh), pl.bg, t)
  end
  local t = math.max(0, math.min(1, (yy - split) / math.max(1, cur_bg.y + cur_bg.h - split)))
  return mix(pl.bg, mix(pl.bg, 0x000000ff, 0.12 * sh), t)
end

-- The plate itself: flat, or with the 3D effect a gentle top-lit gradient
-- -- real faceplates catch the light from above, and a flat fill reads as
-- a colour rather than a surface -- and its finish (C.FINISHES: the
-- layout's choice, or aluminium's own brushed grain), with the metallic
-- flake and sheen over it if chosen. The border is drawn over it afterwards
-- and tidies the corners.
-- A gradient (TS_CV_Mappings grad_of) over x1..y2: from `c1` to `c2` down
-- or across, or radial (`c1` in the middle, `c2` out to the corners, in
-- steps fine enough not to show)
function P.fill_grad(dl, x1, y1, x2, y2, c1, c2, dir)
  if x2 - x1 < 1 or y2 - y1 < 1 then return end
  if dir == "across" then W.grad4(dl, x1, y1, x2, y2, c1, c2, c2, c1)
  elseif dir == "radial" then
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, c2)
    ImGui.DrawList_PushClipRect(dl, x1, y1, x2, y2, true)
    local cx, cy = (x1 + x2) * 0.5, (y1 + y2) * 0.5
    local rx, ry = (x2 - x1) * 0.72, (y2 - y1) * 0.72
    local n = 48
    for i = 1, n do
      local t = i / n
      ImGui.DrawList_AddEllipseFilled(dl, cx, cy, rx * (1 - t) + 0.5, ry * (1 - t) + 0.5, mix(c2, c1, t))
    end
    ImGui.DrawList_PopClipRect(dl)
  else W.vgrad(dl, x1, y1, x2, y2, c1, c2) end
end

local function draw_plate(ctx, dl, x, y, w, h, pl, finish, metal, grad)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, pl.bg, C.PANEL_RR)
  -- a gradient of its own: in place of the 3D effect's gentle one
  local g2 = grad and C.plate_of(grad.col)
  if g2 then P.fill_grad(dl, x + 1, y + 1, x + w - 1, y + h - 1, pl.bg, g2.bg, grad.dir) end
  -- (the 3D effect's own: the light catching it from above)
  if C.EFFECT_3D and not g2 then
    local L = (C.LIGHT or 100) / 100
    local split = y + h * 0.4
    local sh = (pl.sheen or 1) * L
    W.vgrad(dl, x + 1, y + 1, x + w - 1, split, mix(pl.bg, 0xffffffff, math.min(0.5, 0.08 * sh)), pl.bg)
    W.vgrad(dl, x + 1, split, x + w - 1, y + h - 1, pl.bg, mix(pl.bg, 0x000000ff, math.min(0.6, 0.12 * sh)))
  end
  -- the light falling on it (3D effect), above 100% over a gradient too
  if C.EFFECT_3D then
    local L = (C.LIGHT or 100) / 100
    if L > 1 then
      -- View > Lighting above 100%: the light across it, bright on the top
      -- left and deep on the bottom right, and its edges falling away
      local up = math.min(1.5, L - 1)
      local sk = math.max(0.5, pl.sheen or 1)
      local wa = math.floor(math.min(0x50, 0x2a * up * sk))
      local ba = math.floor(math.min(0x80, 0x48 * up * sk))
      W.grad4(dl, x + 1, y + 1, x + w - 1, y + h - 1,
        U.with_alpha(0xffffffff, wa), 0xffffff00, U.with_alpha(0x000000ff, ba), 0x00000000)
      local e = math.min(w, h) * 0.16
      local va = math.floor(math.min(0x60, 0x30 * up))
      local dk, cl = U.with_alpha(0x000000ff, va), 0x00000000
      W.grad4(dl, x + w - 1 - e, y + 1, x + w - 1, y + h - 1, cl, dk, dk, cl)            -- right
      W.grad4(dl, x + 1, y + h - 1 - e, x + w - 1, y + h - 1, cl, cl, dk, dk)            -- bottom
      local lk = U.with_alpha(0x000000ff, math.floor(va * 0.5))
      W.grad4(dl, x + 1, y + 1, x + 1 + e, y + h - 1, lk, cl, cl, lk)                    -- left
    end
  end
  -- its surface: the finish, then the flake over it (a picture laid over
  -- the grid's area instead: draw_controls)
  local sf = finish and M.surface_of(finish)
  if not (sf and sf.grid) then finish_rect(ctx, dl, finish, pl.bg, x + 1, y + 1, x + w - 1, y + h - 1, x, y) end
  if metal then
    W.flake_rect(ctx, dl, x + 1, y + 1, x + w - 1, y + h - 1, U.is_light(pl.bg), x, y)
    W.metal_sheen(dl, x, y, w, h)
  end
end

-- BYPASSED. Its body behind a veil with BYPASSED across the middle; its
-- controls are locked (BeginDisabled round them) until it's enabled again.
function P.bypassed_veil(ctx, dl, x, y, w, h)
  if w <= 2 or h <= 2 then return end
  ImGui.DrawList_AddRectFilled(dl, x + 1, y, x + w - 1, y + h, U.with_alpha(C.COL.panel_bg, 0x9e))
  local msg = "BYPASSED"
  local tw, th = ImGui.CalcTextSize(ctx, msg)
  local bw, bh = tw + 16, th + 6
  if bw > w - 4 or bh > h - 4 then return end
  local bx, by = math.floor(x + (w - bw) * 0.5), math.floor(y + (h - bh) * 0.5)
  ImGui.DrawList_AddRectFilled(dl, bx, by, bx + bw, by + bh, U.with_alpha(C.COL.panel_bg, 0xe6), 3.0)
  ImGui.DrawList_AddRect(dl, bx + 0.5, by + 0.5, bx + bw - 0.5, by + bh - 0.5, P.LAMP.red, 3.0, 0, 1.0)
  ImGui.DrawList_AddText(dl, bx + 8, by + 3, P.LAMP.red, msg)
end

-- OFFLINE. An unloaded plugin has no parameters to show: its body says so
-- and offers to bring it back. The header and foot take their offline
-- colour (draw_header, draw_footer).
local function draw_offline(ctx, dl, x, y, w, h, track, fx)
  local cx = x + w * 0.5
  local t1, t2 = "Offline", "not loaded"
  local w1, h1 = ImGui.CalcTextSize(ctx, t1)
  local w2 = ImGui.CalcTextSize(ctx, t2)
  local ty = y + math.max(8, h * 0.35)
  ImGui.DrawList_AddText(dl, cx - w1 * 0.5, ty, C.COL.header_text, t1)
  ImGui.DrawList_AddText(dl, cx - w2 * 0.5, ty + h1 + 2, C.COL.header_dim, t2)
  local bt = "Bring online"
  local bw, bh = ImGui.CalcTextSize(ctx, bt)
  bw, bh = bw + 14, bh + 8
  local bx, by = math.floor(cx - bw * 0.5), math.floor(ty + h1 * 2 + 12)
  ImGui.SetCursorScreenPos(ctx, bx, by)
  if ImGui.InvisibleButton(ctx, "online##" .. fx.guid, bw, bh) then
    T.set_offline(track, fx.addr, false, U.fx_label(fx))
  end
  local hot = ImGui.IsItemHovered(ctx)
  ImGui.DrawList_AddRectFilled(dl, bx, by, bx + bw, by + bh,
    hot and C.COL.header_bg_off or C.COL.toggle_off, 3.0)
  ImGui.DrawList_AddRect(dl, bx + 0.5, by + 0.5, bx + bw - 0.5, by + bh - 0.5, C.COL.header_bg_off, 3.0, 0, 1.0)
  ImGui.DrawList_AddText(dl, bx + 7, by + 4, C.COL.header_text, bt)
end

-- OVERSAMPLING. The switch in a panel's foot, beside the lock: REAPER's
-- own per-plugin oversampling (TS_CV_FXTree), lit with the factor the
-- plugin runs at while its setting is what raises the rate. Click for Off
-- and REAPER's "up to" rates, each with what it would mean here. Outlined
-- instead for a plugin oversampled from around it (its container, or the
-- whole chain), or set to a rate REAPER already runs at.
function P.os_tip(st)
  local lines = {}
  local rate = st.rate
  if st.lit and st.n > 0 then
    lines[1] = ("Oversampled (%s): %dx here"):format(T.os_label(st.n, rate):lower(), st.lit)
  elseif st.n > 0 then
    lines[1] = ("Set to %s: already the running rate, no effect"):format(
      T.os_label(st.n, rate):lower())
  else
    lines[1] = "Oversampling off"
  end
  for _, o in ipairs(st.outer or {}) do
    lines[#lines + 1] = ("Inside %s, oversampled %s"):format(o.what, T.os_label(o.n, rate):lower())
  end
  lines[#lines + 1] = "Click: change"
  return table.concat(lines, "\n")
end

function P.os_switch(ctx, x, y, h, track, fx, st)
  ImGui.SetCursorScreenPos(ctx, x, y)
  if W.os_badge(ctx, "os##" .. fx.guid, st.lit, h, P.os_tip(st),
                C.COL.header_text, C.COL.header_bg, st.faint) then
    ImGui.OpenPopup(ctx, "osmenu##" .. fx.guid)
  end
  if ImGui.BeginPopup(ctx, "osmenu##" .. fx.guid) then
    ImGui.TextDisabled(ctx, "Oversampling")
    P.os_choices(ctx, track, fx.addr, st, "plugin")
    ImGui.EndPopup(ctx)
  end
end

-- Off and REAPER's "up to" rates for one plugin or container (`st` from
-- T.os_state), as menu items, each with what it means at the rate REAPER
-- runs at: the factor, or "no effect" when it's no higher than the rate
-- (or than what's around it already gives).
function P.os_choices(ctx, track, addr, st, what)
  for _, o in ipairs(st.outer or {}) do
    ImGui.TextDisabled(ctx, ("Inside %s, oversampled %s."):format(o.what, T.os_label(o.n, st.rate):lower()))
  end
  local floor = math.max(st.rate or 0, st.top or 0)
  for _, n in ipairs(T.OS_CHOICES) do
    local hint
    if n > 0 then
      local hz = T.os_cap(n, st.rate)
      if st.rate then
        hint = (hz > floor) and ("%dx"):format(T.os_factor(hz, st.rate)) or "no effect"
      end
    end
    if ImGui.MenuItem(ctx, T.os_label(n, st.rate), hint, st.n == n) and st.n ~= n then
      T.set_os_shift(track, addr, n, what)
    end
  end
  ImGui.TextDisabled(ctx, "Takes effect when playback next starts.")
end

-- The panel's foot: the layout lock at the hard left -- a padlock, lit
-- while locked -- and the preset bar beside it when that's on. Clicking
-- the lock asks the caller (req.toggle_lock) to lock the layout at the
-- rows it has now, or unlock it. A ReaEQ panel is a canvas, not a grid,
-- so it has nothing to lock.
draw_footer = function(ctx, dl, x, y, w, h, track, fx, layout, avail_h, is_eq, req)
  local btn = C.ICON_SIZE
  local os_st = T.os_state(track, fx)
  local osw = W.os_width(ctx, os_st.lit)
  local lw = (is_eq and 0 or (btn + 3)) + osw + 3
  -- offline: no presets to load into it, and the foot takes the header's
  -- offline colour
  if C.PRESET_BAR and not req.offline then
    PU.footer(ctx, dl, x, y, w, h, track, fx, lw)
  else
    ImGui.DrawList_AddRectFilled(dl, x + 1, y, x + w - 1, y + h - 1,
      req.offline and C.COL.header_bg_off or C.COL.header_bg, C.PANEL_RR,
      ImGui.DrawFlags_RoundCornersBottom)
    ImGui.DrawList_AddLine(dl, x, y, x + w, y, C.COL.panel_border, 1.0)
  end
  P.os_switch(ctx, x + 3 + (is_eq and 0 or (btn + 3)), y + (h - btn) * 0.5, btn,
              track, fx, os_st)
  if is_eq then return end
  local rows = M.locked(layout)
  local bx, by = x + 3, y + (h - btn) * 0.5
  ImGui.SetCursorScreenPos(ctx, bx, by)
  -- locked, it's lit: the padlock in the foot's own colour on a block of
  -- the foot's text colour, which stands out on every faceplate (a fixed
  -- accent colour vanishes on some)
  if W.icon_button(ctx, "lock##" .. fx.guid, rows and "none" or "unlock", btn, false,
      rows and ("Layout locked at %d rows\n" ..
                "Click: unlock"):format(rows)
           or "Lock layout: no edits, controls stay put\n" ..
              "Meters can still be toggled",
      nil, nil) then
    -- (false to unlock: `rows and false or ...` would never give false)
    if rows then req.toggle_lock = false else req.toggle_lock = P.rows_for(avail_h) end
  end
  if rows then
    local hot = ImGui.IsItemHovered(ctx)
    ImGui.DrawList_AddRectFilled(dl, bx, by, bx + btn, by + btn,
      hot and C.COL.header_dim or C.COL.header_text, 2.5)
    W.draw_lock(dl, bx, by, btn, C.COL.header_bg, false, hot and C.COL.header_dim or C.COL.header_text)
  end
end

-- ---------------------------------------------------------------------
-- public
-- ---------------------------------------------------------------------

-- Where each panel's header was drawn this frame, for the rack's lines
-- to controls that aren't on screen.
function P.begin_rects() panel_at = {} end
function P.panel_at(guid) return panel_at[guid] end

-- A canvas is a screen set into the faceplate. On a light faceplate
-- (aluminium, cream, stone, amber, gold) it gets a dark screen of the
-- theme's and the theme's inks for the length of its draw -- the plate's
-- dark inks vanish on a canvas's dark grounds, and its translucent
-- grounds wash out over a light plate. A dark faceplate shows through
-- unchanged. `plate` and `saved` are the panel's (push_plate).
local function plate_light(pl)
  local c = pl and pl.bg
  if not c then return false end
  local r, g, b = (c >> 24) & 0xff, (c >> 16) & 0xff, (c >> 8) & 0xff
  return (0.299 * r + 0.587 * g + 0.114 * b) / 255 > 0.5
end
-- A canvas layout's own colours (TS_CV_Mappings CanvasCol), while it
-- draws: each stands in for the theme colours the canvases use for it, the
-- background is filled in, and an EQ's bands take theirs.
local CANVAS_KEYS = {
  curve = { "accent", "eq_curve", "fader_cap" },
  grid  = { "eq_grid", "eq_grid_0db", "header_dim", "label", "value", "knob_ring" },
  meter = { "eq_spectrum", "icon_on" },
  knob  = { "knob_fill" },
}
function P.with_canvas_cols(cv, dl, x, y, w, h, fn, ...)
  local cols = cv and cv.cols
  if not cols then return fn(...) end
  local saved = {}
  for el, keys in pairs(CANVAS_KEYS) do
    if cols[el] then
      for _, k in ipairs(keys) do saved[k] = C.COL[k]; C.COL[k] = ((cols[el] & 0xffffff) << 8) | 0xff end
    end
  end
  if cols.bg then ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, ((cols.bg & 0xffffff) << 8) | 0xff, 3.0) end
  local was_c, was_h, was_m, was_f, was_s = C.CANVAS.curve, C.CANVAS.hi, C.CANVAS.meter, C.CANVAS.fill, C.CANVAS.spec
  C.CANVAS.curve = cols.curve and (((cols.curve & 0xffffff) << 8) | 0xff) or nil
  C.CANVAS.fill  = cols.fill and (((cols.fill & 0xffffff) << 8) | 0xff) or nil
  C.CANVAS.hi    = cols.hi and (((cols.hi & 0xffffff) << 8) | 0xff) or nil
  C.CANVAS.meter = cols.meter and (((cols.meter & 0xffffff) << 8) | 0xff) or nil
  C.CANVAS.spec  = cols.spec and (((cols.spec & 0xffffff) << 8) | 0xff) or nil
  local bands
  for k = 1, M.MAX_BANDS do
    local b = cols["band" .. k]
    if b then bands = bands or {}; bands[k] = ((b & 0xffffff) << 8) | 0xff end
  end
  local was = EQP and EQP.set_band_colours(bands)
  local r = table.pack(pcall(fn, ...))
  for k, v in pairs(saved) do C.COL[k] = v end
  C.CANVAS.curve, C.CANVAS.hi, C.CANVAS.meter, C.CANVAS.fill, C.CANVAS.spec = was_c, was_h, was_m, was_f, was_s
  if EQP then EQP.set_band_colours(was) end
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, r.n)
end

-- An EQ curve (TS_CV_Mappings "curve", `ctl`): its own bands or the
-- layout's EQ canvas (M.curve_cv), drawn by TS_CV_MapPanel in its place,
-- on a screen of its own, in that EQ's colours (CanvasCol). `n`: which of
-- the layout's curves, so each has its own nodes. Pro (the canvases); a
-- placeholder without an EQ.
function P.draw_curve_item(ctx, dl, x, y, w, h, track, fx, layout, req, n, ctl)
  local x1, y1, x2, y2 = x + 1, y + 1, x + w - 1, y + h - 1
  local framed = not (ctl and ctl.noframe)
  if framed then
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, U.with_alpha(C.COL.panel_bg, 0xff), 3.0)
    ImGui.DrawList_AddRectFilled(dl, x1, y1, x2, y2, 0x00000038, 3.0)
  end
  local cv = M.curve_cv(layout, ctl)
  -- its own bands: set up by its control's number
  local setup
  if cv and ctl and ctl.vis then
    for i, c in ipairs(layout.controls or {}) do if not setup and c == ctl then setup = i break end end
  end
  if not (MP and cv) then
    W.push_small(ctx)
    local msg = MP and "EQ curve: no bands yet" or "EQ curve (Pro)"
    local tw, th = ImGui.CalcTextSize(ctx, msg)
    ImGui.DrawList_PushClipRect(dl, x1, y1, x2, y2, true)
    ImGui.DrawList_AddText(dl, x + (w - tw) * 0.5, y + (h - th) * 0.5, C.COL.header_dim, msg)
    ImGui.DrawList_PopClipRect(dl)
    W.pop_small(ctx)
  else
    P.with_canvas_cols(cv, dl, x1, y1, x2 - x1, y2 - y1, MP.draw_eq, ctx, dl, x1, y1, x2 - x1, y2 - y1,
      track, fx, layout, req, { id = ":c" .. n, small = true, cv = cv, setup = setup })
  end
  if framed then ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, C.COL.knob_ring, 3.0, 0, 1.0) end
end

-- A visualiser (TS_CV_Mappings "vis", control `ctl`, number `i`): its
-- roles drawn by TS_CV_RolePanel on the panel, in its colours (CanvasCol,
-- its Background behind it); until its roles are set up, a button to set
-- them up (req.canvas_setup). Pro; a placeholder without.
function P.draw_vis_item(ctx, dl, x, y, w, h, track, fx, layout, req, ctl, i)
  local x1, y1, x2, y2 = x + 1, y + 1, x + w - 1, y + h - 1
  local cv = ctl.vis
  local name = M.VIS_NAMES[cv and cv.kind or ""] or "Visualiser"
  local drawn
  if cv and cv.kind == "spectrum" then
    -- the track's spectrum, from its probes (nothing while there's none)
    drawn = EQP and P.with_canvas_cols(cv, dl, x1, y1, x2 - x1, y2 - y1, function()
      EQP.util.draw_spectrum(dl, x1 + 1, y1 + 1, x2 - x1 - 2, y2 - y1 - 2, track, nil, cv.sdraw, cv.ssmooth or 2)
      return true
    end) or false
  elseif cv and cv.kind == "trimfilt" then
    -- the Trimmer's own filters (TS_CV_TrimmerPanel): its spectrum, slopes
    -- and nodes
    drawn = TRP and TR and TR.is(fx.name or "") and P.with_canvas_cols(cv, dl, x1, y1, x2 - x1, y2 - y1, TRP.draw_filters,
      ctx, dl, x1 + 2, y1 + 2, x2 - x1 - 4, y2 - y1 - 4, track, fx, true) or false
  else
    drawn = RP and cv and P.with_canvas_cols(cv, dl, x1, y1, x2 - x1, y2 - y1, RP.draw_vis, ctx, dl, x1 + 1, y1 + 1,
      x2 - x1 - 2, y2 - y1 - 2, track, fx, req, cv, { id = ":v" .. i })
  end
  if not drawn then
    W.push_small(ctx)
    local msg = RP and (name .. ": not set up") or (name .. " (Pro)")
    local tw, th = ImGui.CalcTextSize(ctx, msg)
    local cy = y + h * 0.5 - (RP and th or th * 0.5)
    ImGui.DrawList_PushClipRect(dl, x1, y1, x2, y2, true)
    ImGui.DrawList_AddText(dl, x + (w - tw) * 0.5, cy, C.COL.header_dim, msg)
    ImGui.DrawList_PopClipRect(dl)
    W.pop_small(ctx)
    if RP and cv and h >= 40 then
      local bw = math.min(w - 8, 150)
      ImGui.SetCursorScreenPos(ctx, x + (w - bw) * 0.5, cy + th + 4)
      if ImGui.Button(ctx, "Set it up\u{2026}##vis" .. fx.guid .. i, bw, 0) then req.canvas_setup = i end
    end
  end
  -- (its frame hidden: kept while it's not set up, so it can be found)
  if drawn and ctl.noframe then return end
  ImGui.DrawList_AddRect(dl, x1, y1, x2, y2, C.COL.knob_ring, 3.0, 0, 1.0)
end

-- A text control (TS_CV_Mappings "text"): its words in its
-- place, across, or up when the place is taller than wide; Size small or
-- large (or its font's px), its colour (Edge), left / centred / right
-- along its room. Its font (TextFont): a name (else the panels' text
-- font), bold, italic, underlined, struck through, in capitals, its
-- letters spaced; up, the font, size and capitals only.
local TEXT_PX = { small = 11, large = 18 }
P.TEXT_PX = TEXT_PX
function P.draw_text_item(ctx, dl, ox, oy, t)
  local c = t.by
  local txt = t.text or c.label or ""
  if txt == "" then return end
  local f = c.font or {}
  if f.caps then txt = txt:upper() end
  local col = C.edge_rgba(c.edge) or C.COL.label
  local x0, y0 = ox + t.x, oy + t.y
  local base = ImGui.GetFontSize(ctx)
  -- (its own size is at 100%: it follows Overall size like the rest)
  local px = f.px or TEXT_PX[c.size]
  px = px and math.max(6, math.floor(px * (C.UI or 1) + 0.5)) or base
  local tf = C.FONTS and C.FONTS.text
  local font = W.font_of(ctx, { name = f.name or (tf and tf.name), b = f.b, i = f.i })
  ImGui.PushFont(ctx, font, px)
  ImGui.DrawList_PushClipRect(dl, x0, y0, x0 + t.w, y0 + t.h, true)
  if t.h > t.w then
    -- up: reads from the bottom; "left" is its start (the bottom)
    local len = ImGui.CalcTextSize(ctx, txt:upper())
    len = math.min(len, t.h - 4)
    local y = y0 + (t.h - len) * 0.5
    if c.align == "left" then y = y0 + t.h - len - 2 elseif c.align == "right" then y = y0 + 2 end
    W.vertical_text(ctx, dl, x0 + t.w * 0.5, y, txt, col, t.h - 4)
  else
    -- (spaced: a letter at a time)
    local sp = f.sp or 0
    local chars, tw = {}, 0
    local _, th = ImGui.CalcTextSize(ctx, txt)
    if sp > 0 then
      for _, cp in utf8.codes(txt) do
        local ch = utf8.char(cp)
        local cw = ImGui.CalcTextSize(ctx, ch)
        chars[#chars + 1] = { ch, cw }
        tw = tw + cw
      end
      tw = tw + sp * math.max(0, #chars - 1)
    else
      tw = ImGui.CalcTextSize(ctx, txt)
    end
    local x = x0 + (t.w - tw) * 0.5
    if c.align == "left" then x = x0 + 2 elseif c.align == "right" then x = x0 + t.w - tw - 2 end
    local y = y0 + (t.h - th) * 0.5
    if sp > 0 then
      local cx = x
      for _, ch in ipairs(chars) do
        ImGui.DrawList_AddTextEx(dl, font, px, cx, y, col, ch[1])
        cx = cx + ch[2] + sp
      end
    else
      ImGui.DrawList_AddTextEx(dl, font, px, x, y, col, txt)
    end
    local lw = math.max(1, px / 14)
    if f.u then
      local ly = math.floor(y + th - px * 0.08) + 0.5
      ImGui.DrawList_AddLine(dl, x, ly, x + tw, ly, col, lw)
    end
    if f.s then
      local ly = math.floor(y + th * 0.55) + 0.5
      ImGui.DrawList_AddLine(dl, x, ly, x + tw, ly, col, lw)
    end
  end
  ImGui.DrawList_PopClipRect(dl)
  ImGui.PopFont(ctx)
end

-- Whether a canvas layout's controls are folded away (in the rack:
-- `rack`): not while Edit layout has that layout open, so what's being
-- edited is on the panel.
function P.canvas_folded(canvas, key, rack)
  local f = rack and canvas.fold_rack or (not rack and canvas.fold)
  if not f then return false end
  local GE_ = package.loaded["TS_CV_GridEditor"]
  if GE_ and GE_.is_open() and GE_.key() == key then return false end
  return true
end

local function on_screen(plate, saved, dl, x, y, w, h, fn, ...)
  if not (saved and plate_light(plate)) then return fn(...) end
  pop_plate(saved)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, C.COL.panel_bg, 3.0)
  ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, U.with_alpha(0x000000ff, 0x60), 3.0, 0, 1.0)
  local r = fn(...)
  push_plate(plate)
  return r
end

-- ReaComp's canvas, with input/output meters on the panel's outside
-- edges when asked for: false when it can't draw (the grid instead)
local function rc_body(ctx, dl, x, y, ww, bh, track, fx, req, io, enabled, plate, saved)
  local ex, ew = x, ww
  if io and draw_io(ctx, dl, x + C.PANEL_PAD, x + ww - C.PANEL_PAD - C.IO_COL_W,
                    y + P.head_h() + C.PANEL_PAD, C.IO_COL_W, bh - C.PANEL_PAD * 2, track, fx, enabled, io) then
    ex, ew = x + (io_l(io) and C.IO_COL_W + C.PANEL_PAD or 0), ww - io_w(io)
  end
  -- (a tile's: however short, without words)
  local tile = P.TILE
  if tile then hush(true); CP.SHORT = true end
  local drawn = on_screen(plate, saved, dl, ex + 1, y + P.head_h() + 1, ew - 2, bh - 2,
    CP.draw, ctx, dl, ex, y + P.head_h(), ew, bh, track, fx, req)
  if tile then hush(false); CP.SHORT = nil end
  return drawn
end

local draw_panel, size_grip, fold_tab, fold_pop
local fold_req = false   -- the panel being drawn has its controls folded away

-- The Rack view (TS_ChannelView_Rack.lua) draws panels down a column:
-- P.FILL_W, when set, is the column's width -- a panel's plate, header and
-- foot span it, its body centred on it -- and P.RACK draws a collapsed
-- panel as just its header strip.
P.FILL_W = nil
P.RACK = false
-- drawing in the rack's window, a plugin on a shelf included (P.RACK is
-- off for those): a plugin's own window resizes from its bottom edge
P.IN_RACK = false

-- In the rack every panel is exactly the column's width, and its height is
-- what that width leaves it. A grid layout is as tall as it is, flowing
-- when the column is too narrow for it (P.layout_w). Any other takes the
-- fewest rows that fit across the column, never fewer than its tallest
-- control needs (a fader's length, a large knob, an XY pad); when it's
-- the layout ChannelView shows, no fewer than the rows its controls fill
-- in ChannelView's own window (laid out at P.RACK_ROWS, which ChannelView
-- publishes), so it's arranged as it is there. A canvas (any EQ or compressor, ReaEQ,
-- ReaComp) spans the column at a height of its own, its layout's other
-- controls in rows UNDER it rather than beside it; the Trimmer stands its
-- two columns side by side when they fit, or stacks them.
P.RACK_ROWS_MAX = 40
P.RACK_ROWS = nil       -- ChannelView's own rows, when known

-- The rows a grid's tallest control needs: a fader's length, a large knob,
-- an XY pad, a button row. An upright fader can be a single row long (a
-- full-height one takes the rows it's given).
function P.tallest_rows(vis)
  local n = 1
  for _, c in ipairs(vis or {}) do
    local k = P.fader_kind(c)
    if k == "column" then n = math.max(n, 1)
    elseif k ~= "band" and c.type ~= "divider" and c.type ~= "page" then
      local _, h = P.cell_size(c, 2 * P.RACK_ROWS_MAX)
      n = math.max(n, math.ceil((h or 2) / 2))
    end
  end
  return n
end
-- The rows a layout fills in ChannelView's window: laid out at its rows
-- (P.RACK_ROWS), its deepest column. 1 when they aren't known.
function P.cv_rows_used(vis)
  if not P.RACK_ROWS or #(vis or {}) == 0 then return 1 end
  local ok, lay = pcall(P.layout, vis, 0, P.RACK_ROWS)
  if not ok then return 1 end
  return math.max(1, math.ceil((lay.height or 0) / C.CELL_H - 0.01))
end
-- The rows a rack grid starts from (`shared`: ChannelView shows the same
-- layout).
function P.rack_from_rows(vis, shared)
  local n = P.tallest_rows(vis)
  if shared then n = math.max(n, P.cv_rows_used(vis)) end
  return n
end
-- (a canvas layout's own: its `h`)
-- ReaEQ's and ReaComp's own canvases: the width set by dragging the
-- panel's edge (the layout drawn last for that key, else the library's),
-- or the usual.
function P.own_w(key)
  local l = own_layout[key] or M.get(key)
  return (l and l.own_w) or (own_eq(key) and C.EQ_PANEL_W or C.RC_PANEL_W)
end

function P.rack_canvas_h(w, cv)
  if cv and cv.h then return cv.h end
  return math.floor(math.max(240, math.min(384, w * 0.5)))
end
-- a grid of n rows: the panel height that holds it
local function grid_panel_h(n, paged)
  return P.head_h() + P.footer_h() + C.GRID_TOP_PAD + C.PANEL_PAD + n * C.CELL_H
         + (paged and C.TAB_STRIP_H or 0)
end
-- the least panel height whose grid fits across w (all of it, when
-- nothing does), from `from` rows up
-- (has_meter: the gain-reduction meter upright at the side, `trace` its
-- history beside it, as in ChannelView). Returns the height and the rows.
local function rack_grid_h(vis, w, has_meter, key, io, trace, lock, from)
  local paged = P.pages(vis) ~= nil
  if lock then return grid_panel_h(lock, paged), lock end
  local h, n0 = nil, math.min(from or 1, P.RACK_ROWS_MAX)
  for n = n0, P.RACK_ROWS_MAX do
    h = grid_panel_h(n, paged)
    if P.width(vis, h, false, has_meter, key, io, trace, nil, nil) <= w then return h, n end
  end
  return h, P.RACK_ROWS_MAX
end

-- The rack's gain-reduction meter: upright at the side (and its trace) as
-- in ChannelView when the panel has three rows or more; lying across the
-- top, with no trace, when it has fewer. Kept by fx GUID by P.rack_height
-- for the drawing to read.
P.RACK_GR_ROWS = 3
local gr_across = {}
function P.rack_gr_across(guid) return gr_across[guid] == true end
-- the space either side the input and output meters take

-- How tall a grid is across `avail` in the rack: each page's, the
-- tallest; with the tab strip, and without.
local function rack_grid_tall(vis, avail, lock)
  local pages = P.pages(vis)
  local lists = { vis }
  if pages then
    lists = {}
    for i, pg in ipairs(pages) do lists[i] = pg.controls end
  end
  local tall = 0
  for _, list in ipairs(lists) do
    local lay = P.layout_w(list, avail, lock)
    if lay then
      local sb = (lock and lay.width > avail + 0.5) and C.SCROLL_W + C.S(2) or 0
      tall = math.max(tall, lay.height + sb)
    end
  end
  return tall + (pages and C.TAB_STRIP_H or 0), tall
end

-- (`shared`: ChannelView shows this layout too, P.rack_from_rows)
function P.rack_height(track, fx, layout, key, w, shared)
  if St.is_collapsed(fx.guid) then return C.HEADER_H + C.S(2) end
  local base = P.head_h() + P.footer_h()
  if own_trim(key) then return base + (layout.own_h or TRP.rack_body_h(w)) end
  local io = P.has_io(track, fx, layout)
  if own_eq(key) or own_rc(key) then
    return base + P.rack_canvas_h(w - io_w(io), layout.own_h and { h = layout.own_h } or nil)
  end
  -- (Pro, TS_FXFrame) the plugin's own window: as tall as the plugin
  if P.PW and P.PW.ok() and P.PW.HOST and not fx.is_container and not fx.container_panel
     and P.PW.showing(track, fx, layout) then
    gr_across[fx.guid] = nil
    return base + P.PW.body_h(fx, w - io_w(io)) + (P.PL and P.PL.reserve(fx) or 0)
  end
  local vis = P.visible(layout.controls or {}, track, fx)
  local lock = M.locked(layout)
  local canvas = canvas_of(layout)
  if canvas then
    local ew = w - io_w(io)
    local h = base + P.rack_canvas_h(ew, canvas)
    if P.canvas_folded(canvas, key, true) then return h end
    if #vis > 0 and P.is_grid(vis) then
      -- the controls under it, a grid: as tall as it is across the width
      h = h + C.GRID_TOP_PAD + C.PANEL_PAD + (rack_grid_tall(vis, ew - C.PANEL_PAD * 2, lock))
    elseif #vis > 0 then
      -- the controls under it: their own grid's body, header and foot aside
      h = h + (rack_grid_h(vis, ew, false, nil, false, false, lock, P.tallest_rows(vis))) - base
    end
    return h
  end
  local has_meter = M.meter_of(layout) ~= nil and T.reports_gr(track, fx.addr, fx.guid)
  if P.is_grid(vis) then
    -- as tall as the grid is in the width it has (each page's, the
    -- tallest), its meter at the side or across the top as below
    local function grid_h(meter, trace)
      local avail = w - C.PANEL_PAD * 2 - io_w(io)
      if meter then avail = avail - C.METER_COL_W - C.PANEL_PAD - (trace and C.GRV_W + C.PANEL_PAD or 0) end
      local all, tall = rack_grid_tall(vis, avail, lock)
      return base + C.GRID_TOP_PAD + C.PANEL_PAD + all, tall
    end
    -- (made taller by its foot: the body's height, kept with the layout)
    local least = layout.own_h and (base + layout.own_h) or 0
    if not has_meter then gr_across[fx.guid] = nil; return math.max(least, (grid_h(false))) end
    local h, tall = grid_h(true, St.is_gr_open(fx.guid))
    if tall >= P.RACK_GR_ROWS * C.CELL_H - 0.5 then gr_across[fx.guid] = nil; return math.max(least, h) end
    gr_across[fx.guid] = true
    return math.max(least, (grid_h(false)) + P.gr_strip_h())
  end
  local from = P.rack_from_rows(vis, shared)
  if not has_meter then
    gr_across[fx.guid] = nil
    return (rack_grid_h(vis, w, false, key, io, false, lock, from))
  end
  local h, rows = rack_grid_h(vis, w, true, key, io, St.is_gr_open(fx.guid), lock, from)
  if rows >= P.RACK_GR_ROWS then gr_across[fx.guid] = nil; return h end
  gr_across[fx.guid] = true
  return (rack_grid_h(vis, w, false, key, io, false, lock, from)) + P.gr_strip_h()
end

-- A canvas panel's size, by dragging its edge: the right edge in
-- ChannelView sets the canvas's width, the bottom edge in the rack its
-- height -- what the grid editor's Canvas width / height set, kept with
-- the layout (ReaEQ's and ReaComp's own canvases: own_w / own_h).
-- Double-click the edge: the usual size again.
local size_drag = nil   -- { guid, owner, v0, t }
-- Whether a panel's edge is being dragged: the grid editor takes the new
-- size when it's let go, not every frame of the drag. (A drag last seen
-- a moment ago: one whose panel went away mid-drag doesn't hold it up.)
function P.resizing() return size_drag ~= nil and reaper.time_precise() - (size_drag.t or 0) < 0.25 end
-- A canvas layout with controls beside the canvas (under it in the rack)
-- folds them away when its edge is dragged in past the point where the
-- canvas, at its least, and the controls fit; dragged back out, they
-- come back. Folded, they pop out from the edge (fold_pop).
local CANVAS_MIN = { w = 200, h = 120 }
-- how far above that the controls fold, so the canvas never gets squeezed
-- right down to its least before they go
local FOLD_SLACK = { w = 60, h = 40 }
local function ctl_room(track, fx, layout, key, ww, wh, canvas, io)
  layout = P.form_layout(layout, wh)
  local vis = P.visible(layout.controls or {}, track, fx)
  if #vis == 0 then return 0 end
  if P.RACK then
    local was = canvas.fold_rack
    canvas.fold_rack = nil
    local full = P.rack_height(track, fx, layout, key, ww, nil)
    canvas.fold_rack = was
    return math.max(0, full - P.head_h() - P.footer_h() - P.rack_canvas_h(ww - io_w(io), canvas))
  end
  return math.max(0, P.width(vis, wh, false, false, nil, false, false, M.locked(layout)) - C.PANEL_PAD)
end

-- A button on a panel's edge, in a window of its own: the canvas under it
-- is an item submitted first, and the first item under the pointer takes
-- the hover; a child window on top takes it from all of them.
-- Returns hovered, active.
local function edge_button(ctx, id, x, y, w, h)
  ImGui.SetCursorScreenPos(ctx, x, y)
  local hov, act = false, false
  local flags = ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse
    | ImGui.WindowFlags_NoBackground | ImGui.WindowFlags_NoNav
  if ImGui.BeginChild(ctx, "##e" .. id, w, h, 0, flags) then
    ImGui.InvisibleButton(ctx, id, w, h)
    hov, act = ImGui.IsItemHovered(ctx), ImGui.IsItemActive(ctx)
    ImGui.EndChild(ctx)
  end
  return hov, act
end

size_grip = function(ctx, dl, fx, layout, key, x, y, ww, wh, canvas, is_eq, is_rc, io, is_trim, track, gridp)
  local rack = P.RACK
  local gx, gy, gw, gh
  if rack then gx, gy, gw, gh = x + 10, y + wh - 5, ww - 20, 5
  else gx, gy, gw, gh = x + ww - 5, y + P.head_h(), 5, wh - P.head_h() end
  if gw < 4 or gh < 4 then return end
  local hov, act = edge_button(ctx, "szgrip##" .. fx.guid, gx, gy, gw, gh)
  local function get()
    if canvas then
      if rack then return P.rack_canvas_h(ww - io_w(io), canvas) end
      return MP.width(canvas.kind, canvas)
    end
    -- the Trimmer: its body's height in the rack, its width here
    if is_trim then return rack and (layout.own_h or (wh - P.head_h() - P.footer_h())) or (layout.own_w or ww) end
    if rack and gridp then return layout.own_h or (wh - P.head_h() - P.footer_h()) end
    if rack then return P.rack_canvas_h(ww - io_w(io), layout.own_h and { h = layout.own_h } or nil) end
    if gridp then return layout.own_w or ww end
    return layout.own_w or (is_eq and C.EQ_PANEL_W or C.RC_PANEL_W)
  end
  local function put(v)
    if canvas then
      if rack then canvas.h = v else canvas.w = v end
    elseif rack then layout.own_h = v
    else layout.own_w = v end
  end
  local function keep()
    M.set(key, layout)
    M.save()
  end
  if hov or act then
    ImGui.SetMouseCursor(ctx, rack and ImGui.MouseCursor_ResizeNS or ImGui.MouseCursor_ResizeEW)
    if rack then
      local mx = gx + gw * 0.5
      ImGui.DrawList_AddLine(dl, mx - 16, gy + 2.5, mx + 16, gy + 2.5, act and C.COL.accent or C.COL.knob_ring, 2.0)
    else
      local my = gy + gh * 0.5
      ImGui.DrawList_AddLine(dl, gx + 2.5, my - 16, gx + 2.5, my + 16, act and C.COL.accent or C.COL.knob_ring, 2.0)
    end
    local fold_tip = (canvas and #(layout.controls or {}) > 0)
      and ("\nPast the canvas: folds the controls away") or ""
    local what = (is_trim or gridp) and "panel's" or "canvas's"
    W.tip(ctx, "szgrip##" .. fx.guid, (rack and ("Drag: the " .. what .. " height in the rack")
                                        or ("Drag: the " .. what .. " width"))
      .. ("  (%d px)"):format(math.floor(get())) .. fold_tip .. "\nDouble-click: the usual size", hov, act)
  end
  -- a plugin still on its generated default: nothing to put back
  if hov and ImGui.IsMouseDoubleClicked(ctx, 0) and not M.get(key) then size_drag = nil return end
  if hov and ImGui.IsMouseDoubleClicked(ctx, 0) then
    put(nil)
    if canvas then if rack then canvas.fold_rack = nil else canvas.fold = nil end end
    keep()
    size_drag = nil
    return
  end
  -- whose drag it is: the same panel is drawn in the grid editor's
  -- window too (P.PREVIEW), where its edge isn't the one held
  local owner = fx.guid .. (P.PREVIEW and ":ed" or "") .. (rack and ":rack" or "")
  if act and ImGui.IsMouseDown(ctx, 0) then
    if not size_drag or size_drag.owner ~= owner then
      -- a generated default is made again whenever the chain is scanned,
      -- so the size would be lost: it becomes the plugin's layout first
      if not M.get(key) then M.set(key, layout) end
      size_drag = { guid = fx.guid, owner = owner, v0 = get() }
      -- the controls' room, and whether they're folded now
      if canvas then
        size_drag.room = ctl_room(track, fx, layout, key, ww, wh, canvas, io)
        size_drag.fold0 = rack and canvas.fold_rack or (not rack and canvas.fold)
      end
    end
    size_drag.t = reaper.time_precise()
    local dx, dy = ImGui.GetMouseDragDelta(ctx, nil, nil, ImGui.MouseButton_Left, 0)
    local d = rack and dy or dx
    if canvas and (size_drag.room or 0) > 0 then
      -- the edge: canvas plus controls (canvas alone while folded)
      local least = rack and CANVAS_MIN.h or CANVAS_MIN.w
      local slack = rack and FOLD_SLACK.h or FOLD_SLACK.w
      local edge = size_drag.v0 + (size_drag.fold0 and 0 or size_drag.room) + d
      local fold = edge < least + slack + size_drag.room
      local v = fold and math.max(least, edge) or (edge - size_drag.room)
      v = math.min(rack and 900 or 1200, v)
      if rack then canvas.fold_rack = fold or nil else canvas.fold = fold or nil end
      put(math.floor(v + 0.5))
      return
    end
    local v = size_drag.v0 + d
    if rack and gridp then v = math.max(100, math.min(1200, v))
    elseif rack then v = math.max(120, math.min(900, v))
    elseif gridp then v = math.max(C.PANEL_MIN_W, math.min(2000, v))
    else v = math.max(is_trim and 160 or 200, math.min(1200, v)) end
    put(math.floor(v + 0.5))
  elseif size_drag and size_drag.owner == owner then
    size_drag = nil
    keep()
  end
end

P._size_grip = function(...) return size_grip(...) end   -- (for the tests)

-- Folded controls: a tab on the canvas's edge (the right, the bottom in
-- the rack, above the footer); with the pointer on it they pop out beside the panel (under it
-- in the rack) in a window of their own, over whatever is there, and stay
-- while the pointer is on them or in a menu they opened.
local fold_out = {}   -- guid -> when the pointer was last on the tab or the controls
local FOLD_LINGER = 0.35
local function fold_tab_rect(x, y, ww, wh)
  if P.RACK then return x + (ww - 44) * 0.5, y + wh - P.footer_h() - 4 - 12, 44, 12 end
  return x + ww - 5 - 12, y + (wh - 44) * 0.5, 12, 44
end
fold_tab = function(ctx, dl, fx, x, y, ww, wh)
  local tx, ty, tw, th = fold_tab_rect(x, y, ww, wh)
  local hov = edge_button(ctx, "foldtab##" .. fx.guid, tx, ty, tw, th)
  if hov then fold_out[fx.guid] = reaper.time_precise() end
  local lit = hov or fold_out[fx.guid] ~= nil
  ImGui.DrawList_AddRectFilled(dl, tx, ty, tx + tw, ty + th,
    lit and C.COL.accent or U.with_alpha(C.COL.header_bg, 0xe0), 3.0)
  local ink = lit and C.COL.icon_on or C.COL.icon
  local cx, cy = tx + tw * 0.5, ty + th * 0.5
  if P.RACK then
    ImGui.DrawList_AddLine(dl, cx - 5, cy - 2, cx, cy + 2, ink, 1.6)
    ImGui.DrawList_AddLine(dl, cx, cy + 2, cx + 5, cy - 2, ink, 1.6)
  else
    ImGui.DrawList_AddLine(dl, cx - 2, cy - 5, cx + 2, cy, ink, 1.6)
    ImGui.DrawList_AddLine(dl, cx + 2, cy, cx - 2, cy + 5, ink, 1.6)
  end
end

fold_pop = function(ctx, track, fx, layout, key, req, x, y, ww, wh, io, plate)
  local t = fold_out[fx.guid]
  if not t then return end
  local now = reaper.time_precise()
  local canvas = canvas_of(layout)
  local room = canvas and ctl_room(track, fx, layout, key, ww, wh, canvas, io) or 0
  if room <= 0 then fold_out[fx.guid] = nil return end
  local px, py, pw, ph
  if P.RACK then px, py, pw, ph = x, y + wh - 1, ww, C.HEADER_H + P.footer_h() + room
  else px, py, pw, ph = x + ww - 1, y, room + C.PANEL_PAD, wh end
  ImGui.SetNextWindowPos(ctx, px, py)
  ImGui.SetNextWindowSize(ctx, pw, ph)
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 0, 0)
  local flags = ImGui.WindowFlags_NoDecoration | ImGui.WindowFlags_NoSavedSettings | ImGui.WindowFlags_NoFocusOnAppearing
    | ImGui.WindowFlags_NoDocking | ImGui.WindowFlags_NoNav | ImGui.WindowFlags_NoScrollWithMouse
  local visible = ImGui.Begin(ctx, "##cvfold" .. fx.guid, nil, flags)
  local on_it = false
  if visible then
    local pdl = ImGui.GetWindowDrawList(ctx)
    local wx, wy = ImGui.GetWindowPos(ctx)
    -- its controls' tooltip in a window of its own: ChannelView's, painted
    -- at the end of the frame, would be under this window
    local outer_tip = W.take_tip()
    local saved = plate and push_plate(plate)
    if plate then draw_plate(ctx, pdl, wx, wy, pw, ph, plate, P.fin_k(M.finish(layout, plate), layout.fink), M.metal(layout, plate), layout.grad)
    else ImGui.DrawList_AddRectFilled(pdl, wx, wy, wx + pw, wy + ph, C.COL.panel_bg, C.PANEL_RR) end
    ImGui.DrawList_AddRect(pdl, wx, wy, wx + pw, wy + ph, C.COL.accent, 3.0, 0, 1.0)
    -- (bypassed itself, or the whole chain is)
    local locked = not T.get_enabled(track, fx.addr) or T.chain_bypassed(track)
    if locked then ImGui.BeginDisabled(ctx, true) end
    if P.RACK then
      draw_controls(ctx, pdl, wx, wy, pw, ph, track, fx, layout, key, req, nil, nil)
    else
      -- the plugin's name where its header would be
      local name = U.fx_label(fx)
      local _, th = ImGui.CalcTextSize(ctx, name)
      ImGui.DrawList_PushClipRect(pdl, wx, wy, wx + pw, wy + C.HEADER_H, true)
      ImGui.DrawList_AddText(pdl, wx + 8, wy + (C.HEADER_H - th) * 0.5, C.COL.header_dim, name)
      ImGui.DrawList_PopClipRect(pdl)
      draw_controls(ctx, pdl, wx, wy + C.HEADER_H, pw, ph, track, fx, layout, key, req, nil, nil)
    end
    if locked then
      ImGui.EndDisabled(ctx)
      local top = P.RACK and 0 or C.HEADER_H
      P.bypassed_veil(ctx, pdl, wx, wy + top, pw, ph - top)
    end
    if saved then pop_plate(saved) end
    W.tip_window(ctx, W.take_tip())
    W.put_tip(outer_tip)
    on_it = ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_ChildWindows | ImGui.HoveredFlags_AllowWhenBlockedByActiveItem)
      or ImGui.IsAnyItemActive(ctx)
    -- ReaImGui: End only when Begin returned true
    ImGui.End(ctx)
  end
  ImGui.PopStyleVar(ctx)
  local menu = ImGui.IsPopupOpen(ctx, "", ImGui.PopupFlags_AnyPopupId | ImGui.PopupFlags_AnyPopupLevel)
  if on_it or menu then fold_out[fx.guid] = now
  elseif now - t > FOLD_LINGER then fold_out[fx.guid] = nil end
end

-- Draws one panel at the current cursor position and advances past it.
-- Returns a `req` table of things the caller should act on this frame:
--   toggle_bypass, toggle_float, open_menu, open_editor, ctx_control
-- (your own ranges for its parameters in force while it's drawn: TS_CV_Util
-- U.with_ranges -- the values, scales, tooltips and canvases read them)
-- A panel's faceplate alone (its own, Pro, or the theme's panel), no
-- controls: the TCP window's overview, for a row too short for them
function P.faceplate(ctx, dl, x, y, w, h, layout)
  local plate = ED.PRO and layout and C.plate_of(layout.plate) or nil
  if plate then
    draw_plate(ctx, dl, x, y, w, h, plate, P.fin_k(M.finish(layout, plate), layout.fink), M.metal(layout, plate), layout.grad)
  else
    ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, C.COL.panel_bg, C.PANEL_RR)
  end
  ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, C.COL.panel_border, C.PANEL_RR, 0, 1.0)
  return plate
end

-- A faceplate's inks for whatever's drawn on it next (a header over
-- P.faceplate): returns what to give P.pop_plate after.
function P.push_plate(plate) return plate and push_plate(plate) or nil end
function P.pop_plate(saved) if saved then pop_plate(saved) end end

function P.draw(ctx, track, fx, layout, key, avail_h, index, is_drag_source)
  local was = U.with_ranges(layout and layout.ranges)
  local a, b, c, d = draw_panel(ctx, track, fx, layout, key, avail_h, index, is_drag_source)
  U.with_ranges(was)
  return a, b, c, d
end
draw_panel = function(ctx, track, fx, layout, key, avail_h, index, is_drag_source)
  -- (too short for the whole grid: a short form of it, when it has one;
  -- `own` the layout itself, for what's kept)
  local own = layout
  layout = P.form_layout(layout, avail_h)
  if CP then CP.TILE, CP.SHORT, CP.TILE_X, CP.TILE_ON = nil, nil, nil, nil end   -- (left set by a canvas that failed)
  hush(false)
  -- (a form's controls are its own: what a request names is on it)
  local req = { is_drag_source = is_drag_source, form = M.is_form(layout) and layout.form or nil }
  local collapsed = St.is_collapsed(fx.guid)
  local is_eq = own_eq(key)
  -- ReaComp's panel is its own canvas, with its own meters beside it
  local is_rc = own_rc(key)
  -- the TS_CV Trimmer: meters, trims and filters of its own
  local is_trim = own_trim(key)
  if is_eq or is_rc or is_trim then own_layout[key] = layout end
  -- ReaEQ has nothing to meter -- T.reports_gr would already say no for
  -- it, but skipping the check entirely is one fewer FX-parameter scan
  -- for the one plugin type that's never going to answer yes.
  local meter = (not is_eq and not is_rc and not is_trim) and M.meter_of(layout) or nil
  if meter and not T.reports_gr(track, fx.addr, fx.guid) then meter = nil end
  -- input/output meters: on any panel, a canvas's or ReaComp's included
  -- (their own strip beside the curve is the reduction only)
  local io = (not is_trim) and P.has_io(track, fx, layout)
  -- one shared with the panel beside it, in the gap (ChannelView's row
  -- sets P.io_next for the panel it draws next: P.shares_io)
  local share = P.io_next
  P.io_next = nil
  if io and share then io = { l = io_l(io) and not share.l, r = io_r(io) and not share.r } end
  local canvas = (not is_eq and not is_rc and not is_trim) and canvas_of(layout) or nil
  if canvas then meter = nil end
  -- (Pro, TS_FXFrame) the plugin's own window as the body; its button in
  -- the header wherever that can be
  local pw_on = false
  if P.PW and P.PW.ok() and P.PW.HOST and not P.PREVIEW and not P.TILE
     and not fx.is_container and not fx.container_panel and P.PW.has_editor(fx) then
    pw_on = not collapsed and P.PW.showing(track, fx, own)
    req.pw = { on = pw_on, popped = P.PW.popped(track, fx), strip = P.PW.in_strip and P.PW.in_strip(fx),
               crop = pw_on and P.PW.crop_state and P.PW.crop_state(track, fx) or nil }
    if pw_on then meter, canvas = nil, nil end
  end
  local nat_w = pw_on and P.plugin_panel_w(fx, avail_h, io)
    or P.width(P.visible(layout.controls or {}, track, fx), avail_h, collapsed, meter ~= nil, key, io,
               St.is_gr_open(fx.guid), M.locked(layout), canvas)
  -- (a tile: its name's tab at the left)
  local tab = (P.TILE and not collapsed) and P.tab_w() or 0
  nat_w = nat_w + tab
  local w = (P.FILL_W and P.FILL_W > nat_w) and P.FILL_W or nat_w
  local off = math.floor((w - nat_w) * 0.5)
  -- the rack: every panel the column's width, its body all of it
  if P.RACK and P.FILL_W then w, nat_w, off = P.FILL_W, P.FILL_W, 0 end
  -- (Stacks: a plugin's own window centred in a body as wide as its
  -- column, the space round it all one colour)
  if pw_on and P.FILL_W and P.PW.STACK and not P.RACK and w == P.FILL_W then nat_w, off = w, 0 end

  local pn_x, pn_y = ImGui.GetCursorPos(ctx)
  fold_req = false
  local ok = ImGui.BeginChild(ctx, "pnl##" .. fx.guid, w, avail_h, 0,
    ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoScrollWithMouse)
  if ok then
    local dl = ImGui.GetWindowDrawList(ctx)
    local x, y = ImGui.GetWindowPos(ctx)
    local ww, wh = ImGui.GetWindowSize(ctx)
    panel_at[fx.guid] = { x + ww * 0.5, y + C.HEADER_H * 0.5 }
    local enabled = T.get_enabled(track, fx.addr)
    -- (a faceplate of its own: Pro; else the theme's panel)
    local plate = ED.PRO and C.plate_of(layout.plate) or nil
    local saved = plate and push_plate(plate)
    cur_bg.plate, cur_bg.y, cur_bg.h = plate, y, wh

    if is_drag_source then
      ImGui.DrawList_AddRectFilled(dl, x, y, x + ww, y + wh, C.COL.header_drag, C.PANEL_RR)
    elseif plate then
      draw_plate(ctx, dl, x, y, ww, wh, plate, P.fin_k(M.finish(layout, plate), layout.fink), M.metal(layout, plate), layout.grad)
    else
      ImGui.DrawList_AddRectFilled(dl, x, y, x + ww, y + wh, C.COL.panel_bg, C.PANEL_RR)
    end
    ImGui.DrawList_AddRect(dl, x, y, x + ww, y + wh,
      is_drag_source and C.COL.drop_marker or C.COL.panel_border, C.PANEL_RR, 0,
      is_drag_source and 2.0 or 1.0)

    -- The selected plugin: the panel last clicked. Plugin and FX chain
    -- buttons on the action bars add after it (TS_CV_FXButtons).
    if ImGui.IsMouseClicked(ctx, 0) or ImGui.IsMouseClicked(ctx, 1) then
      if ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_ChildWindows
                                    | ImGui.HoveredFlags_AllowWhenBlockedByActiveItem) then
        FB.select(track, fx.guid)
      end
    end

    -- the 3D effect: knobs and buttons cast shadows, the edges catch the light
    W.hw = (not is_drag_source and C.EFFECT_3D) and C.METAL_K or 0

    req.offline = T.get_offline(track, fx.addr)
    if collapsed then
      if req.offline and not is_drag_source then
        ImGui.DrawList_AddRectFilled(dl, x + 1, y + 1, x + ww - 1, y + wh - 1, C.COL.header_bg_off, C.PANEL_RR)
      end
      if P.RACK then
        draw_header(ctx, dl, x, y, ww, track, fx, index, enabled, req)
      else
        draw_collapsed(ctx, dl, x, y, ww, wh, track, fx, enabled, req, meter)
      end
    else
      -- An auto-hidden header and foot (Options), and the corner buttons
      -- shown meanwhile, are drawn over the body while the pointer is on
      -- the panel: after it, in child windows of their own (on_top).
      local sp
      -- (each shown while the pointer is over where it goes)
      local hv = P.hover[fx.guid] or {}
      local show_h = C.HIDE_HEAD and (hv.head or is_drag_source) and not P.NO_HEAD
      -- (P.NO_FOOT: never, the overview's medium rows)
      local show_f = C.HIDE_FOOT and C.FOOTER_H > 0 and hv.foot and not P.NO_FOOT
      local mini = P.MINI_BTNS and C.HIDE_HEAD and not show_h
      -- (a tile with a canvas: its controls on a channel of their own, over
      -- the canvas and under the header)
      local tile_cv = tab > 0 and canvas and not P.RACK and #(layout.controls or {}) > 0
        and not P.canvas_folded(canvas, key, false)
      local top = tile_cv and 2 or 1
      if tile_cv then
        sp = P.split(dl, top + 1, fx.guid)
        ImGui.DrawListSplitter_SetCurrentChannel(sp, 0)
      end
      if not C.HIDE_HEAD then draw_header(ctx, dl, x, y, ww, track, fx, index, enabled, req) end
      -- a measured plugin whose gain knobs weren't checked: a note over the
      -- top of its controls, on the channel painted last (TS_CV_GainCheck)
      if layout.measure and not req.offline and not is_drag_source then
        local GC = require("TS_CV_GainCheck")
        if GC.due(track, fx, key) then
          sp = sp or P.split(dl, 2, fx.guid)
          ImGui.DrawListSplitter_SetCurrentChannel(sp, top)
          GC.offer(ctx, dl, track, fx, key, x, y + P.head_h(), ww)
          ImGui.DrawListSplitter_SetCurrentChannel(sp, 0)
        end
      end
      local fh = P.footer_h()
      -- a tile's name, down its tab
      if tab > 0 then
        local off_ = T.get_offline(track, fx.addr)
        ImGui.DrawList_AddRectFilled(dl, x, y, x + tab, y + wh,
          off_ and C.COL.header_bg_off or ((enabled and not T.chain_bypassed(track)) and C.COL.header_bg or C.COL.header_bg_byp),
          C.PANEL_RR, ImGui.DrawFlags_RoundCornersLeft)
        W.push_small(ctx)
        W.vertical_text(ctx, dl, x + tab * 0.5, y + 4, U.fx_label(fx),
          (enabled and not off_) and C.COL.header_text or C.COL.header_dim, math.max(0, wh - 8))
        W.pop_small(ctx)
        -- the tab as the header's name: right-click its menu, Shift+click
        -- bypass, Alt+click out of the chain, drag to move it; its full
        -- name under the pointer
        if not is_drag_source then
          ImGui.SetCursorScreenPos(ctx, x, y)
          ImGui.InvisibleButton(ctx, "tab##" .. fx.guid, tab, wh,
            ImGui.ButtonFlags_MouseButtonLeft | ImGui.ButtonFlags_MouseButtonRight)
          local mods = ImGui.GetKeyMods(ctx)
          local alt, shift = (mods & ImGui.Mod_Alt) ~= 0, (mods & ImGui.Mod_Shift) ~= 0
          if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Left) then
            if alt then req.remove = true elseif shift then req.toggle_bypass = true end
          end
          if not alt and not shift and ImGui.IsItemActive(ctx) and ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then
            local dx = ImGui.GetMouseDragDelta(ctx, nil, nil, ImGui.MouseButton_Left)
            if math.abs(dx) >= C.DRAG_THRESHOLD then req.begin_drag = true end
          end
          if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then req.open_menu = true end
          W.tip(ctx, "tab##" .. fx.guid, U.clean_fx_name(fx.name), ImGui.IsItemHovered(ctx), false)
        end
      end
      -- the body: as wide as the panel's own layout, centred on a wider plate
      local bx, bw = x + off + tab, ww - (w - nat_w) - tab
      -- (bypassed itself, or the whole chain is: BYPASSED either way)
      local locked = (not enabled or T.chain_bypassed(track)) and not req.offline and not is_drag_source
      if locked then ImGui.BeginDisabled(ctx, true) end
      if req.offline then
        draw_offline(ctx, dl, bx, y + P.head_h(), bw, wh - P.head_h() - fh, track, fx)
      elseif pw_on then
        -- the plugin's own window, its input and output meters either side
        local bh = wh - P.head_h() - fh
        local ex, ew = bx, bw
        if io and draw_io(ctx, dl, bx + C.PANEL_PAD, bx + bw - C.PANEL_PAD - C.IO_COL_W,
                          y + P.head_h() + C.PANEL_PAD, C.IO_COL_W, bh - C.PANEL_PAD * 2, track, fx, enabled, io) then
          ex, ew = bx + (io_l(io) and C.IO_COL_W + C.PANEL_PAD or 0), bw - io_w(io)
        end
        -- its links in a strip under it (TS_CV_PluginLinks)
        local sh = P.PL and P.PL.reserve(fx) or 0
        P.PW.draw(ctx, dl, ex, y + P.head_h(), ew, bh - sh, track, fx, P.RACK, key, own)
        if P.PL then
          P.PL.draw(ctx, dl, ex, y + P.head_h() + bh - sh, ew, sh, track, fx, req, ex, y + P.head_h(), ew, bh)
        end
      elseif is_trim then
        TRP.draw(ctx, dl, bx, y + P.head_h(), bw, wh - P.head_h() - fh, track, fx, req)
      elseif is_eq then
        -- The whole body becomes the draggable-node curve canvas rather
        -- than the ordinary parameter grid: a ReaEQ panel IS the EQ view,
        -- not a grid you can optionally switch away from.
        -- With input/output meters, they take the two outside edges here
        -- too, and the canvas keeps its own width between them.
        local ex, ew = bx, bw
        if io and draw_io(ctx, dl, bx + C.PANEL_PAD, bx + bw - C.PANEL_PAD - C.IO_COL_W,
                          y + P.head_h() + C.PANEL_PAD, C.IO_COL_W,
                          wh - P.head_h() - fh - C.PANEL_PAD * 2, track, fx, enabled, io) then
          ex, ew = bx + (io_l(io) and C.IO_COL_W + C.PANEL_PAD or 0), bw - io_w(io)
        end
        if tab > 0 then hush(true) end
        EQP.draw(ctx, dl, ex, y + P.head_h(), ew, wh - P.head_h() - fh, track, fx, req)
        hush(false)
      elseif canvas then
        -- any plugin's EQ or compressor layout: the canvas, then the
        -- layout's own controls in columns beside it; with input/output
        -- meters, they take the two outside edges, as on any panel
        local cw = MP.width(canvas.kind, canvas)
        local bh = wh - P.head_h() - fh
        local ex, ew = bx, bw
        if io and draw_io(ctx, dl, bx + C.PANEL_PAD, bx + bw - C.PANEL_PAD - C.IO_COL_W,
                          y + P.head_h() + C.PANEL_PAD, C.IO_COL_W, bh - C.PANEL_PAD * 2, track, fx, enabled, io) then
          ex, ew = bx + (io_l(io) and C.IO_COL_W + C.PANEL_PAD or 0), bw - io_w(io)
        end
        -- the rack: the canvas across the whole width, the controls under it
        local stacked = P.RACK and P.FILL_W and true or false
        local full_bh = bh
        local folded = P.canvas_folded(canvas, key, stacked)
        if stacked then
          cw = ew
          if #(layout.controls or {}) > 0 and not folded then bh = math.min(bh, P.rack_canvas_h(ew, canvas)) end
        end
        -- a tile: the controls first, over the canvas's left side on a
        -- fade, on their channel (submitted first, they take the clicks
        -- where they cover it); the canvas the whole body under them
        local tile = tile_cv and not stacked and not folded
        if tile then
          cw = ew
          local vis_c = P.visible(layout.controls or {}, track, fx)
          local cwid = P.grid_w(vis_c, wh, M.locked(layout))
          ImGui.DrawListSplitter_SetCurrentChannel(sp, 1)
          local by0, fade = y + P.head_h(), C.S(24)
          local solid = U.with_alpha(C.COL.panel_bg, 0xd8)
          ImGui.DrawList_AddRectFilled(dl, ex, by0, ex + cwid, by0 + bh, solid)
          ImGui.DrawList_AddRectFilledMultiColor(dl, ex + cwid, by0, ex + cwid + fade, by0 + bh,
            solid, U.with_alpha(C.COL.panel_bg, 0), U.with_alpha(C.COL.panel_bg, 0), solid)
          draw_controls(ctx, dl, ex, by0, cwid, wh, track, fx, layout, key, req, nil, nil)
          ImGui.DrawListSplitter_SetCurrentChannel(sp, 0)
          if CP then
            -- (the canvas's own row of values: clear of these, and not
            -- what they are already)
            local on = {}
            for _, c in ipairs(vis_c) do
              if c.param and c.param >= 0 then on[c.param] = true end
              if c.param2 and c.param2 >= 0 then on[c.param2] = true end
            end
            CP.TILE, CP.TILE_X, CP.TILE_ON = true, ex + cwid + 4, on
          end
        end
        -- (any tile's canvas: drawn however short, without words)
        if CP and tab > 0 then CP.SHORT = true end
        if tab > 0 then hush(true) end
        -- (a light faceplate gives the canvas a dark screen: on_screen)
        local todo = M.canvas_todo(canvas) or (canvas.kind ~= "eq" and not next(canvas.roles or {}))
        local function screen(fn, ...)
          if todo then return fn(...) end
          return on_screen(plate, saved, dl, ex + 1, y + P.head_h() + 1, cw - 2, bh - 2,
            P.with_canvas_cols, canvas, dl, ex + 1, y + P.head_h() + 1, cw - 2, bh - 2, fn, ...)
        end
        if RP.KINDS[canvas.kind] then
          if not screen(RP.draw, ctx, dl, ex, y + P.head_h(), cw, bh, track, fx, req, canvas) then
            MP.draw_setup(ctx, dl, ex, y + P.head_h(), cw, bh, fx, canvas, req)
          end
        elseif canvas.kind ~= "eq" then
          if not screen(CP.draw_mapped, ctx, dl, ex, y + P.head_h(), cw, bh, track, fx, req, canvas) then
            MP.draw_setup(ctx, dl, ex, y + P.head_h(), cw, bh, fx, canvas, req)
          end
        else
          screen(MP.draw_eq, ctx, dl, ex, y + P.head_h(), cw, bh, track, fx, layout, req)
        end
        if CP then CP.TILE, CP.SHORT, CP.TILE_X, CP.TILE_ON = nil, nil, nil, nil end
        hush(false)
        if tile then
          -- (drawn above)
        elseif #(layout.controls or {}) > 0 and folded then
          fold_req = true
        elseif #(layout.controls or {}) > 0 then
          if stacked then
            -- a grid of its own under the canvas: its panel height is what
            -- the canvas leaves, with a header and foot's worth added back
            -- (none left: every control hidden just now)
            if full_bh - bh >= C.CELL_H then
              draw_controls(ctx, dl, ex, y + P.head_h() + bh, ew, P.head_h() + fh + (full_bh - bh),
                            track, fx, layout, key, req, nil, nil)
            end
          else
            draw_controls(ctx, dl, ex + cw - C.PANEL_PAD, y + P.head_h(), ew - cw + C.PANEL_PAD, wh, track, fx, layout,
                          key, req, nil, nil)
          end
        end
      elseif is_rc and rc_body(ctx, dl, bx, y, bw, wh - P.head_h() - fh, track, fx, req, io, enabled, plate, saved) then
        -- drawn: the transfer-curve canvas (one missing a parameter it
        -- needs falls through to the ordinary grid below instead)
      else
        -- no layout of its own: the offer of the canvas it looks like (Pro),
        -- the controls under it
        local ofr = C.CANVAS_OFFERS and not M.has(key) and ED.module("TS_CV_CanvasSetup")
        local oh = (ofr and ofr.offer) and ofr.offer(ctx, dl, track, fx, layout, key, bx, y + P.head_h(), bw) or 0
        draw_controls(ctx, dl, bx, y + P.head_h() + oh, bw, wh, track, fx, layout,
                      key, req, meter, io)
      end
      if locked then
        ImGui.EndDisabled(ctx)
        P.bypassed_veil(ctx, dl, x, y + P.head_h(), ww, wh - P.head_h() - fh)
      end
      if fh > 0 then draw_footer(ctx, dl, x, y + wh - fh, ww, fh, track, fx, layout, avail_h, is_eq or is_trim, req) end
      if sp then ImGui.DrawListSplitter_Merge(sp) end
      if show_h then
        on_top(ctx, "ahd##" .. fx.guid, x, y, ww, C.HEADER_H, function(odl)
          draw_header(ctx, odl, x, y, ww, track, fx, index, enabled, req)
        end)
      end
      if mini then
        local btn = C.ICON_SIZE
        local bx = x + ww - (btn + 2) * 3 - 2
        on_top(ctx, "amb##" .. fx.guid, bx - 3, y + 1, (btn + 2) * 2 + 6, btn + 5, function(odl)
          mini_buttons(ctx, odl, x, y, ww, track, fx, enabled, req)
        end)
      end
      if show_f then
        on_top(ctx, "aft##" .. fx.guid, x, y + wh - C.FOOTER_H, ww, C.FOOTER_H, function(odl)
          draw_footer(ctx, odl, x, y + wh - C.FOOTER_H, ww, C.FOOTER_H, track, fx, layout, avail_h,
            is_eq or is_trim, req)
        end)
      end
    end
    if W.hw > 0 then W.metal_edges(dl, x, y, ww, wh, W.hw) end
    -- the corners rounded over anything drawn square across them, and the
    -- edge drawn again round them
    if C.PANEL_RR >= 0.5 then
      W.round_off(dl, x, y, ww, wh, C.PANEL_RR, C.COL.win_bg)
      ImGui.DrawList_AddRect(dl, x, y, x + ww, y + wh,
        is_drag_source and C.COL.drop_marker or C.COL.panel_border, C.PANEL_RR, 0,
        is_drag_source and 2.0 or 1.0)
    end
    W.hw = 0
    -- the selected plugin's outline, last, so the header, footer and
    -- edges don't cover parts of it
    if not is_drag_source and FB.selected(track) == fx.guid then
      ImGui.DrawList_AddRect(dl, x + 0.5, y + 0.5, x + ww - 0.5, y + wh - 0.5, C.COL.accent, C.PANEL_RR, 0, 1.6)
    end
    if saved then pop_plate(saved) end
    -- (a grid panel too, outside the rack: its width, for what's anchored across)
    local gridp = not P.PREVIEW and own.grid ~= nil and not (canvas or is_eq or is_rc or is_trim)
    if not collapsed and not pw_on and (canvas or is_eq or is_rc or is_trim or gridp) then
      size_grip(ctx, dl, fx, own, key, x, y, ww, wh, canvas, is_eq, is_rc, io, is_trim, track, gridp)
    end
    -- (its own window: its edge resizes the plugin)
    if pw_on then P.PW.grip(ctx, dl, fx, x, y, ww, wh, P.RACK or P.IN_RACK, P.head_h()) end
    local folded_here = fold_req
    if folded_here then fold_tab(ctx, dl, fx, x, y, ww, wh) end
    -- anything another module draws over the panel, on its own draw list
    -- (a compare's letter, TS_CV_Compare): drawn on the row's list it
    -- would sit behind this child window
    if P.over_panel then P.over_panel(ctx, dl, track, fx, x, y, ww, wh) end
    -- (whether the pointer's where the header or foot goes: an
    -- auto-hidden one shows next frame)
    do
      local on = ImGui.IsWindowHovered(ctx,
        ImGui.HoveredFlags_ChildWindows | ImGui.HoveredFlags_AllowWhenBlockedByActiveItem)
      local _, my = ImGui.GetMousePos(ctx)
      P.hover[fx.guid] = on and { head = my < y + C.HEADER_H, foot = my > y + wh - C.FOOTER_H } or nil
    end
    -- ReaImGui: EndChild only when BeginChild returned true.
    W.park(ctx)
    ImGui.EndChild(ctx)
    if folded_here then fold_pop(ctx, track, fx, layout, key, req, x, y, ww, wh, io, plate) end
  else
    -- Culled: still occupy the space, or the parent's bounds
    -- never grow past it. See W.child_skipped.
    W.child_skipped(ctx, w, avail_h, pn_x, pn_y)
  end

  return w, req, collapsed
end

return P
