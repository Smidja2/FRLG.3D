-- WORLD HEIGHTS: the ground height of every outdoor tile of a region, from
-- a hand-made table (kanto_heights.lua: Kanto as one landscape, every ledge
-- row a step up, maps meeting at the same height), instead of each map
-- being levelled on its own.  Characters, trees and buildings stand on it,
-- so a mesh built from the same table lines up with the game.
--
-- A map is recognised by its size and a sample of its metatiles, not by
-- its name: the table needs nothing from the engine but the map's layout.
-- (a few tiles may change in play -- a cut tree, a moved boulder -- so a
-- map matches when most of its sample does)

local use = ...
local Region = {}

local data -- the tables, read the first time a height is asked for
local function tables()
  if data == nil then
    local ok, t = pcall(use, "kanto_heights")
    data = ok and type(t) == "table" and t or false
  end
  return data or nil
end

local function decode(rows)
  local out = {}
  for j, s in ipairs(rows) do
    local r = {}
    for item in s:gmatch("[^,]+") do
      local v, n = item:match("^(%-?[%d%.]+)%*(%d+)$")
      if v then
        v = tonumber(v)
        for _ = 1, tonumber(n) do r[#r + 1] = v end
      else
        r[#r + 1] = tonumber(item)
      end
    end
    out[j] = r
  end
  return out
end


-- All-map walkable grade repair. A ledge is a collision type, NOT merely an
-- 8px difference in the height table. Preserve the actual 0xA0..0xA3 ledge
-- cells and the ground touching them. Ordinary walkable height discontinuities
-- are eased over four tile intervals, with existing heights at each end.
-- Work on the matched layout once, so scrolling and whole-map builds agree.
local BLOCKED = { [0x07]=true, [0xff]=true, [0x82]=true, [0x90]=true,
  [0x93]=true, [0x29]=true, [0x71]=true, [0x72]=true }
local function ledge(c)
  return c == 0xA0 or c == 0xA1 or c == 0xA2 or c == 0xA3
end

local function softenWalkable(rows, L, w, h, fixedLedgeShoulder)
  if not (L and type(L.collAt) == "function") then return rows, 0 end
  local usable, raw, nearLedge, elevations = {}, {}, {}, {}
  for y = 1, h do
    local ur, cr, nr, er = {}, {}, {}, {}
    usable[y], raw[y], nearLedge[y], elevations[y] = ur, cr, nr, er
    for x = 1, w do
      local ok, c = pcall(L.collAt, L, x - 1, y - 1)
      -- If collision can't be read, make no height edits on that cell.
      if not ok or type(c) ~= "number" then c = 0xff end
      cr[x] = c
      ur[x] = not BLOCKED[c] and not ledge(c)
      nr[x] = false
      if type(L.elevAt) == "function" then
        local good, lev = pcall(L.elevAt, L, x - 1, y - 1)
        if good then er[x] = lev end
      end
    end
  end
  -- Freeze the actual ledge line and its immediate shoulders. They must
  -- not become an artificial ramp, even when a path runs around its end.
  for y = 1, h do
    for x = 1, w do
      if ledge(raw[y][x]) then
        for dy = -1, 1 do
          local yy = y + dy
          if yy >= 1 and yy <= h then
            for dx = -1, 1 do
              local xx = x + dx
              if xx >= 1 and xx <= w then nearLedge[yy][xx] = true end
            end
          end
        end
      end
    end
  end
  local proposals, weights = {}, {}
  for y = 1, h do proposals[y], weights[y] = {}, {} end
  local function valid(x, y)
    return x >= 1 and x <= w and y >= 1 and y <= h
      and usable[y][x] and not nearLedge[y][x]
      and not (fixedLedgeShoulder and fixedLedgeShoulder[(y-1)*w+x])
  end
  local function sameLevel(x1, y1, x2, y2)
    local a, b = elevations[y1][x1], elevations[y2][x2]
    return not (a and b and a ~= b and a ~= 0 and b ~= 0
      and a ~= 15 and b ~= 15)
  end
  local function propose(x, y, z, weight)
    local row, wr = proposals[y], weights[y]
    row[x] = (row[x] or 0) + z * weight
    wr[x] = (wr[x] or 0) + weight
  end
  -- The five cell positions are fixed anchor, high shoulder, low shoulder,
  -- low approach, fixed anchor. E.g. 64,64,56,56,56 becomes
  -- 64,62,60,58,56. Do not erase other shallow gradients.
  local N = { {1,0}, {0,1} }
  for y = 1, h do
    for x = 1, w do
      if valid(x, y) then
        for _, d in ipairs(N) do
          local dx, dy = d[1], d[2]
          if valid(x + dx, y + dy) then
            local a = rows[y][x]
            local b = rows[y + dy][x + dx]
            if math.abs(a - b) >= 7.5 then
              local ax, ay = x - dx, y - dy
              local bx, by = x + 3 * dx, y + 3 * dy
              if valid(ax, ay) and valid(bx, by)
                  and valid(x + 2 * dx, y + 2 * dy)
                  and sameLevel(ax, ay, x, y)
                  and sameLevel(x, y, x + dx, y + dy)
                  and sameLevel(x + dx, y + dy, x + 2 * dx, y + 2 * dy)
                  and sameLevel(x + 2 * dx, y + 2 * dy, bx, by) then
                local hi, lo = rows[ay][ax], rows[by][bx]
                -- A clean unbroken grade: reject sharp reversals and
                -- wildly different anchors, common around cliffs/buildings.
                if (a - b) * (hi - lo) > 0 and math.abs(hi - lo) >= 6
                    and math.abs(hi - lo) <= 32 then
                  local weight = math.min(24, math.abs(a - b))
                  for n = 1, 3 do
                    local px, py = ax + n * dx, ay + n * dy
                    local z = hi + (lo - hi) * n / 4
                    propose(px, py, z, weight)
                  end
                end
              end
            end
          end
        end
      end
    end
  end
  local edited = 0
  for y = 1, h do
    for x = 1, w do
      if weights[y][x] then
        local value = math.floor(proposals[y][x] / weights[y][x] + 0.5)
        -- Keep the source table's other features; a roof, water, rock or
        -- ledge is never edited because none is a valid walkable cell.
        if value ~= rows[y][x] then rows[y][x] = value; edited = edited + 1 end
      end
    end
  end
  return rows, edited
end

-- TEST13 LEDGE ANCHORS (FireRed Kanto / WORLD HEIGHTS)
-- A ledge is a fixed elevation marker, not a wall standing in front of
-- unrelated lower ground. The *uphill* side of each actual ledge collision
-- holds the ledge's top height. Only ground farther behind the lip may grade
-- into the table's pre-existing landscape. This runs on the full matched
-- layout before the world heightfield is built, so neighbouring map windows
-- and actors always use the same heights.
local LEDGE_DROP = { [0xA0]={1,0}, [0xA1]={-1,0}, [0xA2]={0,-1}, [0xA3]={0,1} }
local function anchorLedgeGround(rows, L, w, h)
  if not (L and type(L.collAt) == 'function') then return rows, 0, 0 end
  local coll, elevation, markers = {}, {}, {}
  local function inside(x,y) return x>=1 and y>=1 and x<=w and y<=h end
  for y=1,h do
    coll[y], elevation[y] = {}, {}
    for x=1,w do
      local ok,c=pcall(L.collAt,L,x-1,y-1)
      coll[y][x] = ok and type(c)=='number' and c or 0xff
      if LEDGE_DROP[coll[y][x]] then markers[#markers+1]={x=x,y=y,c=coll[y][x]} end
      if type(L.elevAt)=='function' then
        local eo,e=pcall(L.elevAt,L,x-1,y-1)
        if eo and type(e)=='number' then elevation[y][x]=e end
      end
    end
  end
  local function valid(x,y)
    return inside(x,y) and not BLOCKED[coll[y][x]] and not LEDGE_DROP[coll[y][x]]
  end
  local function sameLevel(x,y,bx,by)
    local a,b=elevation[y][x],elevation[by][bx]
    return not (a and b and a~=b and a~=0 and a~=15 and b~=0 and b~=15)
  end
  -- Gather individual lip heights, then unify each contiguous segment of
  -- a ledge line. This prevents alternating raised/lowered teeth along one
  -- physical ledge. Segments split when the source landscape has >8px
  -- difference; those are genuinely different terraces, not one lip.
  local cellMarker={}
  for i,m in ipairs(markers) do cellMarker[(m.y-1)*w+m.x]=i end
  local candidate={}
  for i,m in ipairs(markers) do
    local d=LEDGE_DROP[m.c]
    local hx,hy=m.x-d[1],m.y-d[2]
    local lx,ly=m.x+d[1],m.y+d[2]
    local z=rows[m.y][m.x]
    if valid(hx,hy) then z=math.max(z,rows[hy][hx]) end
    if valid(lx,ly) then z=math.max(z,rows[ly][lx]+8) end
    candidate[i]=z
  end
  local anchors,visited={},{}
  for i,m in ipairs(markers) do
    if not visited[i] then
      local segment={i};visited[i]=true
      local pos=1
      while pos<=#segment do
        local k=segment[pos];pos=pos+1
        local q=markers[k]
        local d=LEDGE_DROP[q.c]
        for sign=-1,1,2 do
          local nx,ny=q.x-sign*d[2],q.y+sign*d[1]
          if inside(nx,ny) then
            local j=cellMarker[(ny-1)*w+nx]
            if j and not visited[j] and markers[j].c==m.c
              and math.abs(candidate[j]-candidate[k])<=8 then
              visited[j]=true;segment[#segment+1]=j
            end
          end
        end
      end
      local top=-math.huge
      for _,j in ipairs(segment) do if candidate[j]>top then top=candidate[j] end end
      for _,j in ipairs(segment) do anchors[j]=top end
    end
  end
  -- Upper ledge shoulders are *flat*, not descending immediately behind
  -- the ledge face. Beyond eight tiles, ease back over eight more tiles;
  -- this makes continuous ground slopes instead of building an unsupported
  -- vertical wall at the far end of the newly raised plateau. Stop at
  -- another ledge, water, wall, map edge, or explicit game elevation edge.
  local FLAT=8
  local GRADE=8
  local proposal,protected={},{}
  local SIDE=4
  local function propose(x,y,z)
    local k=(y-1)*w+x
    if not proposal[k] or z>proposal[k] then proposal[k]=z end
  end
  for i,m in ipairs(markers) do
    local d=LEDGE_DROP[m.c]
    local hx,hy=m.x-d[1],m.y-d[2]
    local z=anchors[i]
    if valid(hx,hy) then
      propose(m.x,m.y,z)
      protected[(m.y-1)*w+m.x]=true
      local px,py=hx,hy
      for n=1,FLAT+GRADE do
        if not valid(px,py) or not sameLevel(px,py,hx,hy) then break end
        local original=rows[py][px]
        local weight=n<=FLAT and 1 or (FLAT+GRADE+1-n)/(GRADE+1)
        if original<z then propose(px,py,original+(z-original)*weight) end
        if n<=FLAT then protected[(py-1)*w+px]=true end
        -- The end of a ledge row must grade sideways as well as backwards:
        -- otherwise its last raised column is a perpendicular cliff.
        for sign=-1,1,2 do
          local sx,sy=px,py
          for side=1,SIDE do
            sx,sy=sx-sign*d[2],sy+sign*d[1]
            if not valid(sx,sy) or not sameLevel(sx,sy,px,py) then break end
            local sw=weight*(SIDE+1-side)/(SIDE+1)
            if rows[sy][sx]<z then propose(sx,sy,rows[sy][sx]+(z-rows[sy][sx])*sw) end
          end
        end
        px,py=px-d[1],py-d[2]
      end
    end
  end
  local changed,locked=0,0
  for k,z in pairs(proposal) do
    local x=(k-1)%w+1
    local y=math.floor((k-1)/w)+1
    -- Keep original heights for objects, water and non-ledges: the only
    -- adjustments are traversable upland and the identified ledge lip.
    if (valid(x,y) or LEDGE_DROP[coll[y][x]]) and z>rows[y][x]+0.001 then
      rows[y][x]=math.floor(z*2+0.5)/2
      changed=changed+1
    end
  end
  return rows, changed, #markers, protected
end

-- [layout] = decoded rows, or false: no table for it
local byLayout = setmetatable({}, { __mode = "k" })
-- Named map registration for native ground lookup. This reuses the verified
-- fingerprint matching below instead of guessing map names or indexes.
local nameByLayout = setmetatable({}, { __mode = "k" })
Region.matched = {} -- name -> true, for the PERF line and the tests
Region.slopeEdits = {} -- map name -> number of tile heights eased
Region.ledgeEdits = {} -- map name -> number of uphill cells raised to ledge anchors
Region.ledgeMarkers = {} -- map name -> actual ledge collision count

local function match(L)
  local t = tables()
  if not t or not (L and L.midAt) then return false end
  local w = L.trueWidth or L.width
  local h = L.trueHeight or L.height
  if not (w and h) then return false end
  local best, bestHits
  for _, e in ipairs(t) do
    if e.w == w and e.h == h then
      local hits, n = 0, 0
      for i, mid in e.sample:gmatch("(%d+):(%d+)") do
        i = tonumber(i)
        n = n + 1
        local ok, m = pcall(L.midAt, L, i % w, math.floor(i / w))
        if ok and m == tonumber(mid) then hits = hits + 1 end
      end
      if n > 0 and hits >= n * 0.85 and (not bestHits or hits > bestHits) then best, bestHits = e, hits end
    end
  end
  if not best then return false end
  if not best.decoded then
    local rows = decode(best.rows)
    local anchored, up, markers, shoulders = anchorLedgeGround(rows, L, w, h)
    local fixed, n = softenWalkable(anchored, L, w, h, shoulders)
    best.decoded = fixed
    Region.ledgeEdits[best.name] = up
    Region.ledgeMarkers[best.name] = markers
    Region.slopeEdits[best.name] = n
  end
  nameByLayout[L] = best.name
  Region.matched[best.name] = true
  return best.decoded
end

-- Height of the cell `info` (a provider's cell: cells.lua gives it its
-- layout and its place in it), or nil when no table covers it.
function Region.at(info)
  if not info or info.border then return nil end
  local L, lx, ly = info.lay, info.lx, info.ly
  if not (L and lx and ly) then return nil end
  local rows = byLayout[L]
  if rows == nil then
    rows = match(L)
    byLayout[L] = rows
  end
  if not rows then
    -- Sevii is a separate fallback; existing Kanto match and processing wins.
    if not Region._sevii then Region._sevii = use("sevii_region") end
    return Region._sevii.at(info)
  end
  local r = rows[ly + 1]
  return r and r[lx + 1] or nil
end

-- Restore the public lookup used by Test46 bridge.lua. This was accidentally
-- omitted when the Test37 region module was restored. Match/cache once, using
-- the SAME recognition algorithm as Region.at() (heightfield).
function Region.nameForLayout(L)
  if not L then return nil end
  local rows = byLayout[L]
  if rows == nil then
    rows = match(L)
    byLayout[L] = rows
  end
  return nameByLayout[L]
end

-- TEST50: ground height for any Kanto world tile, for the scenic filler.
-- Every mapped tile takes its height-table value; every tile outside the
-- maps takes the nearest mapped tile's (filled outward once), so the filler
-- sits just under the real ground at a map's edge instead of 100+ px below.
local worldGrid
function Region.worldHeightAt(positions, tx, ty)
  if worldGrid == nil then
    worldGrid = false
    local t = tables()
    if t and positions then
      local W, H = 408, 400
      local z, queue, qn = {}, {}, 0
      for _, e in ipairs(t) do
        local pos = positions[e.name]
        if pos and e.name~="SaffronCity" then
          local rows = decode(e.rows)
          for j = 1, e.h do
            local r = rows[j]
            for i = 1, e.w do
              local x, y = pos.x + i - 1, pos.y + j - 1
              if r and r[i] and x >= 0 and y >= 0 and x < W and y < H then
                local k = y * W + x + 1
                z[k] = r[i]; qn = qn + 1; queue[qn] = k
              end
            end
          end
        end
      end
      local head = 1
      while head <= qn do
        local k = queue[head]; head = head + 1
        local x = (k - 1) % W
        local y = (k - 1 - x) / W
        local v = z[k]
        if x > 0 and z[k - 1] == nil then z[k - 1] = v; qn = qn + 1; queue[qn] = k - 1 end
        if x < W - 1 and z[k + 1] == nil then z[k + 1] = v; qn = qn + 1; queue[qn] = k + 1 end
        if y > 0 and z[k - W] == nil then z[k - W] = v; qn = qn + 1; queue[qn] = k - W end
        if y < H - 1 and z[k + W] == nil then z[k + W] = v; qn = qn + 1; queue[qn] = k + W end
      end
      worldGrid = { W = W, H = H, z = z }
    end
  end
  if not worldGrid then return nil end
  local x = math.max(0, math.min(worldGrid.W - 1, math.floor(tx)))
  local y = math.max(0, math.min(worldGrid.H - 1, math.floor(ty)))
  return worldGrid.z[y * worldGrid.W + x + 1]
end

local exactByName={}
function Region.namedHeight(name,x,y)
  local e=exactByName[name]
  if e==nil then
    e=false
    for _,row in ipairs(tables() or {}) do
      if row.name==name then e={w=row.w,h=row.h,rows=decode(row.rows)}; break end
    end
    exactByName[name]=e
  end
  if not e or x<0 or y<0 or x>=e.w or y>=e.h then return nil end
  return e.rows[y+1] and e.rows[y+1][x+1]
end

return Region
