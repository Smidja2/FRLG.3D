-- What a map tile (metatile) holds, read once from the game's own tileset
-- at full resolution -- not from the quarter-size picture of the screen
-- the heightfield judges relief by.
--
-- The engine keeps every tileset pair's metatiles as image data in three
-- layers (src/core/game3/tileset_native.lua, built by
-- src/import/gba/metatile.lua after pret's DrawMetatile):
--   imageData     drawn under sprites
--   midImageData  NORMAL: the bottom layer;  COVERED: the top layer
--   overImageData drawn over sprites (NORMAL / SPLIT: the top layer)
-- Map designers draw ground in a metatile's bottom layer and the object
-- standing on it -- a lamp post, a sign, a fence -- in its top layer, so the
-- top layer's opaque pixels are the object's exact outline.
--
-- The answer depends only on (tileset pair, metatile id): every lamp built
-- from the same tile gets the same verdict, wherever it stands and however
-- the camera lines up -- in FireRed/LeafGreen and Ruby/Sapphire/Emerald
-- alike, with no per-map tables.

local use = ...
local Engine = use("engine")

local Tiles = {}

local floor = math.floor
local cache = {}
Tiles._cache = cache
local overCache = {}
local objectCache = {}

-- for tests: a stand-in for tileset_native
local source
function Tiles.setSource(src)
  source = src
  for k in pairs(cache) do cache[k] = nil end
  for k in pairs(overCache) do overCache[k] = nil end
  for k in pairs(objectCache) do objectCache[k] = nil end
end

local function tileset(pair)
  local NT = source or Engine.get("src.core.game3.tileset_native")
  if not (NT and pair) then return nil end
  -- only a pair already resident: loading one streams and yields, which
  -- must not happen inside the background rebuild (the field view keeps
  -- the pairs on screen loaded anyway)
  return NT._pairs and NT._pairs[pair] or nil
end

local function opaque(data, x0, y0)
  local mask, n = {}, 0
  for y = 0, 15 do
    for x = 0, 15 do
      local _, _, _, a = data:getPixel(x0 + x, y0 + y)
      if a and a > 0.5 then
        mask[y * 16 + x] = true
        n = n + 1
      end
    end
  end
  return mask, n
end

-- The outline of the object in a metatile's top layer:
--   { n = opaque pixels, rows, cols, medW = median row width, minX, maxX,
--     minY, maxY, left/right/top/bottom = touches that edge }
-- false when the tileset has no layer split (nothing to tell by);
-- nil while the tileset is not loaded yet (asked again later).
function Tiles.shape(pair, mid)
  if not (pair and mid) then return nil end
  local key = tostring(pair) .. ":" .. tostring(mid)
  local s = cache[key]
  if s ~= nil then return s end
  local ts = tileset(pair)
  if not ts then return nil end
  if not (ts.overImageData and ts.midToSlot and ts.cols) then
    cache[key] = false
    return false
  end
  local slot = ts.midToSlot[mid]
  if slot == nil then
    cache[key] = false
    return false
  end
  local x0, y0 = (slot % ts.cols) * 16, floor(slot / ts.cols) * 16
  local mask, n = opaque(ts.overImageData, x0, y0)
  -- nothing over sprites: a COVERED metatile keeps its top layer in the
  -- middle image (a NORMAL one keeps its bottom layer there -- solid ground,
  -- which reads as a full block, not a post)
  if n == 0 and ts.midImageData then
    mask, n = opaque(ts.midImageData, x0, y0)
  end
  s = { n = n, rows = 0, cols = 0, medW = 0, minX = 16, maxX = -1, minY = 16, maxY = -1 }
  local widths = {}
  local colSeen = {}
  for y = 0, 15 do
    local w = 0
    for x = 0, 15 do
      if mask[y * 16 + x] then
        w = w + 1
        colSeen[x] = true
        if x < s.minX then s.minX = x end
        if x > s.maxX then s.maxX = x end
        if y < s.minY then s.minY = y end
        if y > s.maxY then s.maxY = y end
      end
    end
    if w > 0 then widths[#widths + 1] = w end
  end
  s.rows = #widths
  for _ in pairs(colSeen) do s.cols = s.cols + 1 end
  table.sort(widths)
  s.medW = #widths > 0 and widths[floor((#widths + 1) / 2)] or 0
  s.left, s.right = s.minX == 0, s.maxX == 15
  s.top, s.bottom = s.minY == 0, s.maxY == 15
  cache[key] = s
  return s
end

-- How many pixels of a metatile are drawn over sprites (its top layer in
-- the over image alone): FRLG draws a tree's crown there, so the player
-- walks behind it; rock, roofs and walls draw nothing there.
-- nil while the tileset is not loaded, 0 when it has no layer split.
function Tiles.overCount(pair, mid)
  if not (pair and mid) then return nil end
  local key = tostring(pair) .. ":" .. tostring(mid)
  local v = overCache[key]
  if v ~= nil then return v end
  local ts = tileset(pair)
  if not ts then return nil end
  local slot = ts.midToSlot and ts.midToSlot[mid]
  if not (ts.overImageData and ts.cols and slot) then
    overCache[key] = 0
    return 0
  end
  local _, n = opaque(ts.overImageData, (slot % ts.cols) * 16, floor(slot / ts.cols) * 16)
  overCache[key] = n
  return n
end

-- A metatile's art at a pixel (x, y in 0..15), as drawn: the layers under
-- sprites, then the top layer over them.  Read from the tileset itself, so
-- the same for every cell built from that tile, wherever the camera is --
-- the heightfield's tests on art (rock or house, trees, relief) gave a
-- different answer near the edge of the screen capture than in its
-- middle, and the scene changed shape as you walked.
-- nil when the tileset is not resident.
function Tiles.pixel(pair, mid, x, y)
  local ts = tileset(pair)
  if not ts then return nil end
  local slot = ts.midToSlot and ts.midToSlot[mid]
  local data = ts.imageData
  if slot == nil or not (data and ts.cols) then return nil end
  local px, py = (slot % ts.cols) * 16 + x, floor(slot / ts.cols) * 16 + y
  local r, g, b, a = data:getPixel(px, py)
  -- (a COVERED metatile keeps its top layer in the middle image: tree
  -- crowns over the teal ground between them in RSE forests)
  if ts.midImageData then
    local r1, g1, b1, a1 = ts.midImageData:getPixel(px, py)
    if a1 and a1 > 0.5 then r, g, b, a = r1, g1, b1, 1 end
  end
  if ts.overImageData then
    local r2, g2, b2, a2 = ts.overImageData:getPixel(px, py)
    if a2 and a2 > 0.5 then r, g, b, a = r2, g2, b2, 1 end
  end
  if not a or a < 0.5 then return nil end
  return r, g, b
end

-- Scoped, cached visual object matching. Never infer a secondary object from its ID alone.
local bushReference = {{0,0,115,206,165},{1,0,115,206,165},{2,0,115,206,165},{3,0,115,206,165},{4,0,115,206,165},{5,0,115,206,165},{6,0,115,206,165},{7,0,115,206,165},{8,0,115,206,165},{9,0,115,206,165},{10,0,115,206,165},{11,0,115,206,165},{12,0,115,206,165},{13,0,115,206,165},{14,0,115,206,165},{15,0,115,206,165},{0,1,115,206,165},{1,1,115,206,165},{2,1,115,206,165},{3,1,115,206,165},{4,1,115,206,165},{5,1,115,206,165},{6,1,57,148,49},{7,1,57,148,49},{8,1,57,148,49},{9,1,57,148,49},{10,1,140,222,189},{11,1,115,206,165},{12,1,115,206,165},{13,1,115,206,165},{14,1,115,206,165},{15,1,115,206,165},{0,2,115,206,165},{1,2,115,206,165},{2,2,115,206,165},{3,2,115,206,165},{4,2,57,148,49},{5,2,57,148,49},{6,2,189,255,140},{7,2,132,214,99},{8,2,132,214,99},{9,2,189,255,140},{10,2,57,148,49},{11,2,57,148,49},{12,2,115,206,165},{13,2,140,222,189},{14,2,115,206,165},{15,2,115,206,165},{0,3,115,206,165},{1,3,115,206,165},{2,3,115,206,165},{3,3,57,148,49},{4,3,189,255,140},{5,3,189,255,140},{6,3,189,255,140},{7,3,189,255,140},{8,3,189,255,140},{9,3,189,255,140},{10,3,189,255,140},{11,3,132,214,99},{12,3,57,148,49},{13,3,115,206,165},{14,3,115,206,165},{15,3,115,206,165},{0,4,115,206,165},{1,4,115,206,165},{2,4,57,148,49},{3,4,132,214,99},{4,4,189,255,140},{5,4,189,255,140},{6,4,189,255,140},{7,4,189,255,140},{8,4,189,255,140},{9,4,189,255,140},{10,4,189,255,140},{11,4,189,255,140},{12,4,132,214,99},{13,4,57,148,49},{14,4,115,206,165},{15,4,115,206,165},{0,5,115,206,165},{1,5,115,206,165},{2,5,57,148,49},{3,5,132,214,99},{4,5,132,214,99},{5,5,189,255,140},{6,5,189,255,140},{7,5,132,214,99},{8,5,132,214,99},{9,5,189,255,140},{10,5,189,255,140},{11,5,132,214,99},{12,5,132,214,99},{13,5,57,148,49},{14,5,115,206,165},{15,5,115,206,165},{0,6,57,148,49},{1,6,57,148,49},{2,6,132,214,99},{3,6,57,148,49},{4,6,189,255,140},{5,6,189,255,140},{6,6,189,255,140},{7,6,189,255,140},{8,6,189,255,140},{9,6,189,255,140},{10,6,189,255,140},{11,6,189,255,140},{12,6,57,148,49},{13,6,132,214,99},{14,6,57,148,49},{15,6,57,148,49},{0,7,132,214,99},{1,7,132,214,99},{2,7,57,148,49},{3,7,132,214,99},{4,7,189,255,140},{5,7,189,255,140},{6,7,189,255,140},{7,7,189,255,140},{8,7,189,255,140},{9,7,189,255,140},{10,7,189,255,140},{11,7,189,255,140},{12,7,132,214,99},{13,7,57,148,49},{14,7,132,214,99},{15,7,132,214,99},{0,8,57,90,16},{1,8,57,90,16},{2,8,132,214,99},{3,8,57,148,49},{4,8,132,214,99},{5,8,189,255,140},{6,8,189,255,140},{7,8,132,214,99},{8,8,132,214,99},{9,8,189,255,140},{10,8,189,255,140},{11,8,132,214,99},{12,8,57,148,49},{13,8,132,214,99},{14,8,57,90,16},{15,8,57,90,16},{0,9,57,148,49},{1,9,57,148,49},{2,9,132,214,99},{3,9,57,148,49},{4,9,132,214,99},{5,9,132,214,99},{6,9,132,214,99},{7,9,132,214,99},{8,9,132,214,99},{9,9,132,214,99},{10,9,132,214,99},{11,9,132,214,99},{12,9,57,148,49},{13,9,132,214,99},{14,9,57,148,49},{15,9,57,148,49},{0,10,57,90,16},{1,10,57,90,16},{2,10,57,148,49},{3,10,132,214,99},{4,10,132,214,99},{5,10,57,148,49},{6,10,57,148,49},{7,10,132,214,99},{8,10,132,214,99},{9,10,57,148,49},{10,10,57,148,49},{11,10,132,214,99},{12,10,132,214,99},{13,10,57,148,49},{14,10,57,90,16},{15,10,57,90,16},{0,11,57,90,16},{1,11,57,90,16},{2,11,57,148,49},{3,11,57,148,49},{4,11,132,214,99},{5,11,132,214,99},{6,11,132,214,99},{7,11,57,148,49},{8,11,57,148,49},{9,11,132,214,99},{10,11,132,214,99},{11,11,132,214,99},{12,11,57,148,49},{13,11,57,148,49},{14,11,57,90,16},{15,11,57,90,16},{0,12,66,181,140},{1,12,66,181,140},{2,12,57,90,16},{3,12,57,148,49},{4,12,57,148,49},{5,12,57,148,49},{6,12,57,148,49},{7,12,132,214,99},{8,12,132,214,99},{9,12,57,148,49},{10,12,57,148,49},{11,12,57,148,49},{12,12,57,148,49},{13,12,57,90,16},{14,12,24,165,107},{15,12,24,165,107},{0,13,115,206,165},{1,13,115,206,165},{2,13,24,165,107},{3,13,57,148,49},{4,13,57,90,16},{5,13,57,90,16},{6,13,57,148,49},{7,13,57,148,49},{8,13,57,148,49},{9,13,57,148,49},{10,13,57,90,16},{11,13,57,90,16},{12,13,57,148,49},{13,13,24,165,107},{14,13,66,181,140},{15,13,66,181,140},{0,14,115,206,165},{1,14,115,206,165},{2,14,115,206,165},{3,14,24,165,107},{4,14,24,165,107},{5,14,24,165,107},{6,14,57,90,16},{7,14,57,90,16},{8,14,57,90,16},{9,14,57,90,16},{10,14,24,165,107},{11,14,24,165,107},{12,14,24,165,107},{13,14,24,165,107},{14,14,115,206,165},{15,14,115,206,165},{0,15,115,206,165},{1,15,115,206,165},{2,15,115,206,165},{3,15,115,206,165},{4,15,115,206,165},{5,15,66,181,140},{6,15,24,165,107},{7,15,24,165,107},{8,15,24,165,107},{9,15,24,165,107},{10,15,24,165,107},{11,15,66,181,140},{12,15,115,206,165},{13,15,115,206,165},{14,15,115,206,165},{15,15,115,206,165}}
local function foreground(ts,mid)
  local slot=ts.midToSlot and ts.midToSlot[mid]
  if slot==nil or not ts.cols then return nil end
  local x0,y0=(slot%ts.cols)*16, floor(slot/ts.cols)*16
  for _,data in ipairs({ts.overImageData or false,ts.midImageData or false}) do
    if data then
      local out,n={},0
      for y=0,15 do for x=0,15 do
        local r,g,b,a=data:getPixel(x0+x,y0+y)
        if a and a>0.5 then
          n=n+1;out[#out+1]=string.char(floor(r*255+0.5),floor(g*255+0.5),floor(b*255+0.5),255)
        else out[#out+1]=string.char(0,0,0,0) end
      end end
      if n>=16 and n<245 then return table.concat(out) end
    end
  end
end
function Tiles.objectKind(pair,mid)
  if not pair or mid==nil then return nil end
  local key=tostring(pair)..':'..mid
  if objectCache[key]~=nil then return objectCache[key] or nil end
  local ts=tileset(pair); if not ts then return nil end
  local kind
  -- Primary General IDs supplied by user and existing V9 bush mapping.
  if mid==0x005 then kind='bush'
  elseif mid==0x002 or mid==0x003 or mid==0x168 then kind='sign'
  else
    local fg=foreground(ts,mid)
    if fg then
      for _,seed in ipairs({0x005,0x002,0x003,0x168}) do
        if fg==foreground(ts,seed) then kind=seed==0x005 and 'bush' or 'sign';break end
      end
    end
    -- Compare the round bush's actual colored pixels, not the ground behind it.
    if not kind then
      local best=0
      for dy=-1,1 do for dx=-1,1 do
        local hits=0
        for _,q in ipairs(bushReference) do
          local x,y=q[1]+dx,q[2]+dy
          if x>=0 and x<16 and y>=0 and y<16 then
            local r,g,b=Tiles.pixel(pair,mid,x,y)
            if r and math.abs(r*255-q[3])<=12 and math.abs(g*255-q[4])<=12 and math.abs(b*255-q[5])<=12 then hits=hits+1 end
          end
        end
        if hits>best then best=hits end
      end end
      if best>=#bushReference*0.90 then kind='bush' end
    end
  end
  objectCache[key]=kind or false;return kind
end

return Tiles
