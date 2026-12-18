-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_CV_Stacks.lua -- Stacks: panels in columns, each a stack, in chain
  order (down each column, then across). The arranging alone, no drawing.

  Each panel is one of:
    rigid  a plugin's own window at its own size (w by h): never squashed.
           It goes under the panel before it when it fits the column's
           height (and, `tidy`, is within ST.TIDY of the column's width);
           else it starts a column. One taller than the column takes the
           column's height (it scrolls in its panel, as now).
    fluid  ChannelView's controls: as tall as it's given, as wide as that
           needs. It takes the room left at the foot of the column before
           it, when that's at least its min_h; else a column of its own,
           the whole height. Nothing goes under it.
    alone  a column of its own, the whole height, nothing under it (a
           folded panel, a container's panels, a blind compare's box).

  Placed one at a time, as the row draws them (a panel's width is known
  once it's drawn):
    local pl = ST.placer(H, gap, tidy)
    local x, y, h = pl:place(kind, w, h, min_h)   -- w, h: a rigid's size
    ... draw at x, y (from the row's start), h tall ... pl:drawn(width)
    pl:width()                                     -- the whole row's
--]]

local ST = {}

ST.TIDY = 60

local Placer = {}
Placer.__index = Placer

function ST.placer(H, gap, tidy)
  return setmetatable({ H = H, gap = gap, tidy = tidy, cols = 0, cur = nil, x = 0 }, Placer)
end

function Placer:open()
  if self.cur then self.x = self.x + self.cur.w + self.gap end
  self.cur = { x = self.x, w = 0, used = 0, n = 0, closed = false }
  self.cols = self.cols + 1
  return self.cur
end

-- Where the next panel goes: x, y (from the row's start) and its height.
function Placer:place(kind, w, h, min_h)
  local H, gap, c = self.H, self.gap, self.cur
  local open = c and not c.closed and c.n > 0
  local y, ph
  if kind == "rigid" then
    ph = math.min(h, H)
    local fits = open and c.used + gap + ph <= H + 0.5
      and (not self.tidy or math.abs(w - c.w) <= ST.TIDY)
    if not fits then c = self:open() end
  elseif kind == "fluid" then
    local free = open and (H - c.used - gap) or 0
    if free >= (min_h or H) then ph = free
    else c = self:open(); ph = H end
    c.closed = true
  else
    c = self:open(); ph = H
    c.closed = true
  end
  y = (c.n > 0) and (c.used + gap) or 0
  c.n, c.used = c.n + 1, y + ph
  self.last = c
  return c.x, y, ph
end

-- The width the panel just placed was drawn at.
function Placer:drawn(w)
  local c = self.last
  if c and w > c.w then c.w = w end
end

function Placer:width()
  return self.cur and (self.cur.x + self.cur.w) or 0
end

-- All at once, then made uniform: every column of plugins' own windows
-- alone scaled to reach the row's foot (its plugins asked for that size,
-- in proportion, at most `kmax` times theirs: past that their plates share
-- the rest), and every panel in a column its width.
--   items[i] = { kind, pw, ph (a rigid's plugin, its size), cw, ch (the
--     panel round it: across, down), fixed (it keeps its size), min_h,
--     width_at(h) (a fluid's, an alone's) }
-- -> by[i] = { x, y, w (the column's), h, k (its plugin's scale) }, the
--    row's width
function ST.layout(items, H, gap, kmax)
  kmax = kmax or 1.5
  local pl = ST.placer(H, gap, false)
  local cols = {}
  for i, it in ipairs(items) do
    local w, h = it.pw and (it.pw + it.cw) or nil, it.ph and (it.ph + it.ch) or nil
    local x, y, ph = pl:place(it.kind, w, h, it.min_h)
    local c = pl.last
    if not cols[#cols] or cols[#cols].c ~= c then cols[#cols + 1] = { c = c, list = {} } end
    local col = cols[#cols]
    col.list[#col.list + 1] = { i = i, y = y, h = ph }
    pl:drawn(it.kind == "rigid" and w or it.width_at(ph))
  end
  local by, x = {}, 0
  for _, col in ipairs(cols) do
    local all_rigid, sum, chrome, n = true, 0, 0, #col.list
    for _, e in ipairs(col.list) do
      local it = items[e.i]
      if it.kind ~= "rigid" then all_rigid = false break end
      if it.fixed then chrome = chrome + it.ph + it.ch else sum, chrome = sum + it.ph, chrome + it.ch end
    end
    -- (one taller than the row: as placed, scrolling in its panel)
    if all_rigid and sum + chrome + gap * (n - 1) > H + 0.5 then all_rigid = false end
    local k = 1
    if all_rigid and sum > 0 then
      k = math.max(1, math.min(kmax, (H - gap * (n - 1) - chrome) / sum))
    end
    -- (what's left when it can't reach the foot -- the cap, or plugins
    -- that keep their size -- shared out among its panels, each plugin in
    -- the middle of its plate)
    local spare = 0
    if all_rigid then
      local used = gap * (n - 1)
      for _, e in ipairs(col.list) do
        local it = items[e.i]
        used = used + it.ph * (it.fixed and 1 or k) + it.ch
      end
      spare = math.max(0, H - used) / n
    end
    local y, cw = 0, 0
    for j, e in ipairs(col.list) do
      local it = items[e.i]
      local w, h, kk
      if it.kind == "rigid" and all_rigid then
        kk = it.fixed and 1 or k
        w, h = it.pw * kk + it.cw, it.ph * kk + it.ch + spare
        if j == n then h = H - y end
      elseif it.kind == "rigid" then
        kk, w, h = 1, it.pw + it.cw, e.h
      else
        kk, w, h = 1, it.width_at(e.h), e.h
      end
      w, h = math.floor(w + 0.5), math.floor(h + 0.5)
      by[e.i] = { y = y, w = w, h = h, k = kk }
      if w > cw then cw = w end
      y = y + h + gap
    end
    for _, e in ipairs(col.list) do by[e.i].x, by[e.i].w = x, cw end
    x = x + cw + gap
  end
  return by, math.max(0, x - gap)
end

-- (tests) All at once: items[i] = { kind, w, h, min_h, width_at(h) } ->
-- by[i] = { x, y, w, h }, the row's width
function ST.columns(items, H, gap, tidy)
  local pl, by = ST.placer(H, gap, tidy), {}
  for i, it in ipairs(items) do
    local x, y, h = pl:place(it.kind, it.w, it.h, it.min_h)
    local w = it.kind == "rigid" and it.w or it.width_at(h)
    pl:drawn(w)
    by[i] = { x = x, y = y, w = w, h = h }
  end
  return by, pl:width()
end

return ST
