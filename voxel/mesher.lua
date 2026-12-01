-- Heightfield -> triangle list.
--
-- Every vertex carries the world pixel it shows (the "sample" coordinate,
-- in VertexTexCoord) rather than a UV: the shader looks the art up in the
-- live flat render of the map, so water, flowers, doors and weather keep
-- animating on the voxels with no re-mesh.
--
-- Only faces the camera can ever see are emitted.  The camera always looks
-- north, so north-facing walls never show; tops are greedy-merged into
-- rectangles, so a flat field costs a handful of quads.
--
-- Vertex layout (matches Scene.FORMAT):
--   x, y, z,  u, v (sample world px),  ox, oy (billboard offset, 0 here),
--   r, g, b (shade), a (1 = a top that takes baked light, 0 = a wall)

local Mesher = {}

local floor, min, max = math.floor, math.min, math.max

local SHADE_SOUTH, SHADE_WEST, SHADE_EAST = 0.80, 0.90, 0.68
local FOOT_DARK = 0.78 -- side faces darken toward their base: cheap AO
-- Every face is grown by this much (world px) on all sides so neighbouring
-- faces overlap a hair.  Merged rectangles meet at T-junctions, and on
-- phone GPUs those rasterise with pixel-thin cracks (long lines across the
-- mountains); an overlap of coplanar, identically textured faces can't.
local E = 0.08

-- packed vertices (see Mesher.build)
local BLOCK = 2048
Mesher.BLOCK = BLOCK
local tnew = (function()
  local ok, f = pcall(require, "table.new")
  if ok and type(f) == "function" then return f end
  return function() return {} end
end)()
-- vertex i of a packed list as a table { x, y, z, u, v, ox, oy, r, g, b, a }
function Mesher.vertex(verts, i, out)
  local blocks = rawget(verts, "packed")
  if not blocks then return verts[i] end
  local blk = blocks[floor((i - 1) / BLOCK) + 1]
  if not blk then return nil end
  local o = ((i - 1) % BLOCK) * 11
  if blk[o + 1] == nil then return nil end
  out = out or {}
  for j = 1, 11 do out[j] = blk[o + j] end
  return out
end
-- (verts[i] reads like the old lists of tables: tests, tools)
local PACKED = { __index = function(t, i)
  if type(i) == "number" then return Mesher.vertex(t, i) end
  return nil
end }
Mesher.PACKED = PACKED
-- vertices first..last as plain tables, into `part` (reused: its tables
-- are filled again, not made anew), for Mesh:setVertices
function Mesher.unpackRange(verts, first, last, part)
  part = part or {}
  local n = 0
  for i = first, last do
    n = n + 1
    local t = part[n]
    if not t then t = {}; part[n] = t end
    Mesher.vertex(verts, i, t)
  end
  for j = #part, n + 1, -1 do part[j] = nil end
  return part
end

-- region (optional): { vx0, vy0, vx1, vy1 } voxels (the end exclusive) --
-- one piece of a big grid (bridge.lua builds a whole map, and meshes it in
-- pieces so only the ones in view are drawn).  A roof or a waterfall goes
-- with the piece holding its north-west corner.
-- Clean World: one original-art surface per metatile, no object meshes.
-- Retain the vertex interface used by the existing scene uploader.
function Mesher.build(grid, VOXEL, tick, region)
  VOXEL = VOXEL or 4
  tick = tick or function() end
  local per, cell = 16 / VOXEL, 16
  local x0,y0,x1,y1 = 0,0,grid.cols,grid.rows
  if region then
    x0,y0 = math.max(0,math.floor(region[1]/per)),math.max(0,math.floor(region[2]/per))
    x1,y1 = math.min(grid.cols,math.ceil(region[3]/per)),math.min(grid.rows,math.ceil(region[4]/per))
  end
  local verts,idx = {},{}
  local function quad(a,b,c,d,shade,flag)
    local n = #verts
    for _,v in ipairs({a,b,c,d}) do
      verts[#verts+1] = {v[1],v[2],v[3],v[4] or v[1],v[5] or v[2],0,0,shade,shade,shade,flag or 1}
    end
    for _,i in ipairs({1,2,3,1,3,4}) do idx[#idx+1]=n+i end
  end
  local function at(x,y)
    if x<0 or y<0 or x>=grid.cols or y>=grid.rows then return nil end
    return grid.surface[y*grid.cols+x+1]
  end
  -- Close elevation discontinuities only; these are terrain skirts, not objects.
  local function edge(ax,ay,bx,by,a,b,c,d)
    if math.abs(a-c)<0.01 and math.abs(b-d)<0.01 then return end
    quad({ax,ay,a,ax,ay},{bx,by,b,bx,by},{bx,by,d,bx,by+0.5},{ax,ay,c,ax,ay+0.5},0.85,grid.mountainSoilWalls and 0.05 or 1)
  end
  for y=y0,y1-1 do
    tick()
    for x=x0,x1-1 do
      local z=at(x,y)
      if z then
        local ax,ay=grid.px+x*cell,grid.py+y*cell
        local bx,by=ax+cell,ay+cell
        local k=y*grid.cols+x+1
        local coverage=grid.coastalCoverage or {}
        local decks=grid.openDeck or {}
        local cv=coverage[k]
        local sea=grid.seaLevel or -6
        -- Separate visual sea plane from the sloped land surface on mixed tiles.
        -- The alpha values are material tags, not transparency.
        local pc=grid.pondCoverage and grid.pondCoverage[k]
        local cp=grid.capePond and grid.capePond[k]
        if cp then
          local function bank(px,py)
            local u,v=(px-ax)/cell,(py-ay)/cell
            local original
            if u>=v then original=z[1]*(1-u)+z[2]*(u-v)+z[3]*v
            else original=z[1]*(1-v)+z[3]*u+z[4]*(v-u) end
            local dx=math.abs(px-cp.cx)-40
            local dy=math.abs(py-cp.cy)-16
            local d=math.sqrt(math.max(dx,0)^2+math.max(dy,0)^2)+math.min(math.max(dx,dy),0)-6
            -- Preserve the native outer rectangle edges exactly; a curved bank
            -- descends into a sealed basin under the calm water surface.
            local blend=math.max(0,math.min(1,(2-d)/6))
            blend=blend*blend*(3-2*blend)
            return original*(1-blend)+(cp.z-2)*blend
          end
          for sy=0,14,2 do for sx=0,14,2 do
            local lx,ly=ax+sx,ay+sy
            local rx,ry=lx+2,ly+2
            quad({lx,ly,bank(lx,ly)},{rx,ly,bank(rx,ly)},{rx,ry,bank(rx,ry)},{lx,ry,bank(lx,ry)},1,1)
          end end
          quad({ax,ay,cp.z},{bx,ay,cp.z},{bx,by,cp.z},{ax,by,cp.z},1,0.20)
        elseif pc then
          local pz=grid.pondLevel[k]
          if pc==1 then quad({ax,ay,z[1]},{bx,ay,z[2]},{bx,by,z[3]},{ax,by,z[4]},1,0.18) end
          quad({ax,ay,pz},{bx,ay,pz},{bx,by,pz},{ax,by,pz},1,0.16)
        elseif decks[k] then
          local bank=grid.nuggetBank and grid.nuggetBank[k]
          if bank then
            local mx=(ax+bx)*.5;local bz=bank.z
            if bank.side=='nuggetLeft' then
              quad({mx,ay,sea},{bx,ay,sea},{bx,by,sea},{mx,by,sea},1,0.14)
              quad({ax,ay,bz[1]},{mx,ay,(bz[1]+bz[2])*.5},{mx,by,(bz[4]+bz[3])*.5},{ax,by,bz[4]},1,1)
            else
              quad({ax,ay,sea},{mx,ay,sea},{mx,by,sea},{ax,by,sea},1,0.14)
              quad({mx,ay,(bz[1]+bz[2])*.5},{bx,ay,bz[2]},{bx,by,bz[3]},{mx,by,(bz[4]+bz[3])*.5},1,1)
            end
          else
            quad({ax,ay,sea},{bx,ay,sea},{bx,by,sea},{ax,by,sea},1,0.14)
          end
        elseif cv==2 then
          quad({ax,ay,sea},{bx,ay,sea},{bx,by,sea},{ax,by,sea},1,0.14)
        elseif cv==1 then
          quad({ax,ay,z[1]},{bx,ay,z[2]},{bx,by,z[3]},{ax,by,z[4]},1,0.10)
          quad({ax,ay,sea},{bx,ay,sea},{bx,by,sea},{ax,by,sea},1,0.12)
        else
          quad({ax,ay,z[1]},{bx,ay,z[2]},{bx,by,z[3]},{ax,by,z[4]},1,grid.seaMask and grid.seaMask[k] and 0.97 or 1)
        end
        local function join(other)
          -- No terrain extrusion below a bridge or between two sea-bearing tiles.
          return not decks[k] and not decks[other] and not (cv and coverage[other]) and not (cp and grid.capePond[other]==cp)
        end
        local cuts=grid.coastCuts and grid.coastCuts[k]
        local r=at(x+1,y)
        if r and join(k+1) and not (cuts and cuts[1]) then edge(bx,ay,bx,by,z[2],z[3],r[1],r[4]) end
        local d=at(x,y+1)
        if d and join(k+grid.cols) and not (cuts and cuts[2]) then edge(ax,by,bx,by,z[4],z[3],d[1],d[2]) end
        -- Each span follows the exact mask boundary, not the full tile edge.
        -- The land-side tile owns its upper height; sea stays at native level.
        local spans=grid.coastEdges and grid.coastEdges[k]
        if spans and not decks[k] then
          local function top(px,py)
            local u,v=(px-ax)/cell,(py-ay)/cell
            if u>=v then return z[1]*(1-u)+z[2]*(u-v)+z[3]*v end
            return z[1]*(1-v)+z[3]*u+z[4]*(v-u)
          end
          for _,s in ipairs(spans) do
            local side,e,l,h=s[3],s[4],s[5],s[6]
            local xA,yA,xB,yB
            if side<=2 then xA,yA,xB,yB=e,l,e,h else xA,yA,xB,yB=l,e,h,e end
            local a,b=top(xA,yA),top(xB,yB)
            local bottom=sea-(grid.capeCoast and 8 or 3)
            if math.max(a,b)>sea+0.02 then
              local flag=grid.coastMetal and 0.08 or 0.07
              quad({xA,yA,math.max(a,bottom)},{xB,yB,math.max(b,bottom)},{xB,yB,bottom},{xA,yA,bottom},1,flag)
            end
          end
        end
      end
    end
  end
  return verts,idx,#verts,#idx
end
return Mesher
