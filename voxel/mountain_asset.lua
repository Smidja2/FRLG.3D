-- FireRed connected Kanto mountain GLB converted into native LÖVE meshes.
-- Visual-only: no collision, map data, heights, warps, or actor movement touched.
-- X/Y: original 37-map Kanto world coords; Z: imported GLB Y height.
local use = ...
local Mountain = {}
local HF, Region, Ground = use("heightfield"), use("region"), use("ground_texture")
local surfaces, dirty = {}, {}
local readFile
local shader, atlas, invalid
local loaded = {}
local pending = nil
local parts = {
  { -189, 352, 0, 512, 123, "001.bin" },
  { -189, 512, 0, 512, 18, "002.bin" },
  { -157, 2928, 0, 3072, 104, "003.bin" },
  { -157, 3072, 0, 3584, 299, "004.bin" },
  { -155, 3584, 0, 3738, 116, "005.bin" },
  { 0, 352, 512, 512, 351, "006.bin" },
  { 0, 512, 512, 1024, 568, "007.bin" },
  { 144, 1024, 352, 1152, 134, "008.bin" },
  { 0, 2902, 512, 3072, 259, "009.bin" },
  { 0, 3072, 512, 3584, 634, "010.bin" },
  { 0, 3584, 512, 3738, 282, "011.bin" },
  { 512, 352, 652, 512, 111, "012.bin" },
  { 512, 512, 652, 512, 16, "013.bin" },
  { 512, 2880, 896, 3072, 276, "014.bin" },
  { 512, 3072, 896, 3584, 601, "015.bin" },
  { 512, 3584, 864, 3739, 224, "016.bin" },
  { 1168, 1696, 1296, 1794, 156, "017.bin" },
  { 1536, -478, 2048, 0, 799, "018.bin" },
  { 1536, 0, 2048, 512, 786, "019.bin" },
  { 1536, 512, 2048, 1024, 822, "020.bin" },
  { 1536, 1024, 2048, 1536, 953, "021.bin" },
  { 1536, 1536, 2048, 1597, 152, "022.bin" },
  { 2048, -474, 2560, 0, 775, "023.bin" },
  { 2048, 0, 2560, 512, 756, "024.bin" },
  { 2048, 512, 2560, 1024, 837, "025.bin" },
  { 2048, 1024, 2560, 1536, 985, "026.bin" },
  { 2048, 1536, 2560, 1597, 144, "027.bin" },
  { 2223, 6176, 2560, 6322, 272, "028.bin" },
  { 2560, -471, 3072, 0, 741, "029.bin" },
  { 2560, 0, 3072, 512, 729, "030.bin" },
  { 2560, 512, 3072, 1024, 1074, "031.bin" },
  { 2560, 1024, 3072, 1536, 856, "032.bin" },
  { 2560, 1536, 3072, 1597, 138, "033.bin" },
  { 2560, 6192, 2592, 6320, 22, "034.bin" },
  { 3072, -468, 3584, 0, 749, "035.bin" },
  { 3072, 0, 3584, 512, 729, "036.bin" },
  { 3072, 512, 3584, 1024, 677, "037.bin" },
  { 3072, 1024, 3584, 1536, 770, "038.bin" },
  { 3072, 1536, 3584, 1597, 138, "039.bin" },
  { 3136, 5216, 3584, 5584, 456, "040.bin" },
  { 3584, -465, 4096, 0, 773, "041.bin" },
  { 3584, 0, 4096, 512, 756, "042.bin" },
  { 3584, 512, 4096, 849, 614, "043.bin" },
  { 3584, 1088, 4096, 1536, 761, "044.bin" },
  { 3584, 1536, 4096, 1597, 150, "045.bin" },
  { 3584, 5392, 3648, 5584, 87, "046.bin" },
  { 4096, -462, 4608, 0, 720, "047.bin" },
  { 4096, 0, 4608, 513, 651, "048.bin" },
  { 4096, 512, 4480, 851, 454, "049.bin" },
  { 4096, 1088, 4224, 1536, 234, "050.bin" },
  { 4096, 1536, 4219, 1597, 51, "051.bin" },
  { 4608, -459, 5120, 0, 726, "052.bin" },
  { 4608, 0, 5120, 433, 614, "053.bin" },
  { 4992, 702, 5120, 1024, 144, "054.bin" },
  { 5023, 1024, 5120, 1536, 161, "055.bin" },
  { 5056, 1536, 5120, 2048, 144, "056.bin" },
  { 5056, 2048, 5120, 2560, 159, "057.bin" },
  { 5056, 2560, 5120, 3071, 158, "058.bin" },
  { 5056, 3408, 5121, 3491, 91, "059.bin" },
  { 4880, 3584, 4992, 3664, 110, "060.bin" },
  { 5120, -456, 5632, 0, 757, "061.bin" },
  { 5120, 0, 5632, 433, 465, "062.bin" },
  { 5120, 702, 5632, 1024, 649, "063.bin" },
  { 5120, 1024, 5632, 1536, 777, "064.bin" },
  { 5120, 1536, 5632, 2048, 756, "065.bin" },
  { 5120, 2048, 5632, 2560, 588, "066.bin" },
  { 5120, 2560, 5632, 3072, 824, "067.bin" },
  { 5119, 3408, 5152, 3488, 17, "068.bin" },
  { 5632, -452, 5952, 0, 510, "069.bin" },
  { 5632, 0, 5952, 128, 138, "070.bin" },
  { 5632, 702, 6144, 1024, 815, "071.bin" },
  { 5632, 1024, 6144, 1536, 771, "072.bin" },
  { 5632, 1536, 6144, 2048, 731, "073.bin" },
  { 5632, 2048, 6144, 2560, 579, "074.bin" },
  { 5632, 2560, 6144, 3072, 795, "075.bin" },
  { 6144, 702, 6656, 1024, 473, "076.bin" },
  { 6144, 1024, 6656, 1536, 764, "077.bin" },
  { 6144, 1536, 6656, 2048, 971, "078.bin" },
  { 6144, 2048, 6656, 2560, 756, "079.bin" },
  { 6144, 2560, 6288, 3072, 283, "080.bin" },
  { 6656, 702, 6787, 1024, 221, "081.bin" },
  { 6656, 1024, 6788, 1536, 278, "082.bin" },
  { 6656, 1536, 6789, 2048, 291, "083.bin" },
  { 6656, 2048, 6789, 2480, 275, "084.bin" },
}
-- Share the same triangular surface sampler used for foliage. Keep the
-- source footprint in global Kanto coordinates, independent of current map.
function Mountain.registerSurface(pos, grid)
  if not pos or not grid or not grid.surface then return end
  local old = surfaces[pos.name]
  if old and old.grid == grid then return end
  -- Prefer complete native-map coverage over a smaller camera window.
  local full = grid.px <= 0 and grid.py <= 0 and grid.px+grid.cols*16 >= pos.w*16 and grid.py+grid.rows*16 >= pos.h*16
  if old and old.full and not full then return end
  surfaces[pos.name] = {pos=pos, grid=grid, full=full}
  local x0,y0,x1,y1=pos.x*16,pos.y*16,(pos.x+pos.w)*16,(pos.y+pos.h)*16
  for i,a in ipairs(parts) do
    if a[1]<=x1 and a[3]>=x0 and a[2]<=y1 and a[4]>=y0 then dirty[i]=true end
  end
end
local function groundAt(x,y)
  for _,e in pairs(surfaces) do
    local p=e.pos
    local lx,ly=x-p.x*16,y-p.y*16
    if lx>=0 and ly>=0 and lx<p.w*16 and ly<p.h*16 then
      local z=HF.surfaceAt(e.grid,lx,ly)
      if z~=nil then return z end
    end
  end
  -- Unbuilt maps and exterior filler use the existing Kanto regional
  -- height table, interpolated between tile centres, until native data arrives.
  local tx,ty=x/16-0.5,y/16-0.5
  local ix,iy=math.floor(tx),math.floor(ty)
  local u,v=tx-ix,ty-iy
  local positions=Ground.positions()
  local function h(a,b) return Region.worldHeightAt(positions,a,b) or 0 end
  return (h(ix,iy)*(1-u)+h(ix+1,iy)*u)*(1-v)+(h(ix,iy+1)*(1-u)+h(ix+1,iy+1)*u)*v
end
Mountain.groundAt = groundAt
local SHADER = [[
#ifndef LOVE_HIGHP_OR_MEDIUMP
#define LOVE_HIGHP_OR_MEDIUMP
#endif
#ifdef VERTEX
uniform mat4 uView;
uniform mat4 uProj;
uniform vec2 uMapOrigin;
varying LOVE_HIGHP_OR_MEDIUMP float vDepth;
varying LOVE_HIGHP_OR_MEDIUMP vec2 vRevealXY;
vec4 position(mat4 ignored, vec4 vertex_position) {
  vec4 viewp = uView * vec4(vertex_position.x - uMapOrigin.x,
                          vertex_position.y - uMapOrigin.y,
                          vertex_position.z, 1.0);
  vDepth = -viewp.z;
  vRevealXY=viewp.xy;
  return uProj * viewp;
}
#endif
#ifdef PIXEL
uniform vec4 uFog;
uniform vec2 uFogRange;
uniform vec3 uTint;
varying LOVE_HIGHP_OR_MEDIUMP float vDepth;

#define REVEAL_MAX 6
uniform int uRevealCount;
uniform LOVE_HIGHP_OR_MEDIUMP vec4 uRevealTargets[REVEAL_MAX];
varying LOVE_HIGHP_OR_MEDIUMP vec2 vRevealXY;
float revealCoverage(float depth, vec2 xy) {
  float coverage = 0.0;
  for (int ri=0; ri<REVEAL_MAX; ri++) {
    if (ri < uRevealCount) {
      vec4 target = uRevealTargets[ri];
      if (depth > 0.5 && depth < target.z - 1.0) {
        vec2 delta = xy * (target.z / depth) - target.xy;
        float dist = length(delta / vec2(10.0, 15.0));
        coverage = max(coverage, target.w * (1.0 - smoothstep(0.72, 1.0, dist)));
      }
    }
  }
  return clamp(coverage, 0.0, 1.0);
}
// Ordered, fixed-pixel coverage: no alpha sorting, no transparent depth writes.
// The retained pixels show the obstruction; the other pixels expose the real 3D actor.
float revealPattern(vec2 sc) {
  vec2 q=mod(floor(sc),4.0);
  vec2 a=mod(q,2.0); vec2 b=floor(q/2.0);
  float low=2.0*mod(a.x+a.y,2.0)+a.y;
  float high=2.0*mod(b.x+b.y,2.0)+b.y;
  return (low*4.0+high+0.5)/16.0;
}

vec4 effect(vec4 color, Image texture, vec2 uv, vec2 screenCoord) {
  if (uRevealCount > 0 && revealPattern(screenCoord) < revealCoverage(vDepth,vRevealXY)) discard;
  vec4 c = Texel(texture, uv) * color;
  if (c.a < 0.5) discard;
  float fog = clamp((vDepth - uFogRange.x) / max(1.0, uFogRange.y - uFogRange.x), 0.0, 1.0);
  fog = fog * fog * uFog.a;
  return vec4(mix(c.rgb * uTint, uFog.rgb, fog), c.a);
}
#endif
]]
local FORMAT = {
  { "VertexPosition", "float", 3 },
  { "VertexTexCoord", "float", 2 },
  { "BillOffset", "float", 2 },
  { "VertexColor", "byte", 4 },
}
local function decodeWord(data, pos)
  local a, b = data:byte(pos, pos + 1)
  if not b then error("truncated mountain chunk") end
  return a + b * 256
end
function Mountain.setReader(fn) readFile = fn end
local function initialize()
  if invalid then return false end
  if shader and atlas then return true end
  if not readFile then return false end
  local ok, err = pcall(function()
    shader = assert(love.graphics.newShader(SHADER))
    local raw = assert(readFile("mountain/atlas.png"))
    atlas = love.graphics.newImage(love.filesystem.newFileData(raw, "kanto_mountain_atlas.png"))
    atlas:setFilter("linear", "linear")
    atlas:setWrap("clamp", "clamp")
  end)
  if not ok then invalid = tostring(err); shader, atlas = nil, nil; return false end
  return true
end
local function prepare(i)
  local p=parts[i]
  local data=assert(readFile("mountain/chunks/" .. p[6]))
  local nv=decodeWord(data,1)
  local ni=decodeWord(data,3)
  if nv>65000 or ni>65000 or #data~=4+nv*10+ni*2 then error("bad mountain chunk header") end
  local vertices={}
  local k=5
  for j=1,nv do
    local x=decodeWord(data,k)/4-256
    local y=decodeWord(data,k+2)/4-512
    local localZ=(decodeWord(data,k+4)/4-16)*1.5
    local z=localZ + groundAt(x,y)
    -- Sink the original mountain base below the ocean even on elevated terrain.
    -- Upper contours, texture coordinates and collision are unchanged.
    if localZ <= 0.375 then z=math.min(z-12, HF.WATER-12) end
    local u=decodeWord(data,k+6)/65535
    local v=decodeWord(data,k+8)/65535
    vertices[j]={x,y,z,u,v,0,0,1,1,1,1}
    k=k+10
  end
  local map={}
  for j=1,ni do map[j]=decodeWord(data,k); k=k+2 end
  local m=love.graphics.newMesh(FORMAT,nv,"triangles","static")
  m:setVertices(vertices)
  m:setVertexMap(map)
  m:setDrawRange(1,ni)
  m:setTexture(atlas)
  local old=loaded[i]
  loaded[i]=m
  dirty[i]=nil
  if old then old:release() end
end
function Mountain.draw(p)
  if not p or not p.mountainMapPos or not initialize() then return end
  local ox = p.mountainMapPos.x * 16
  local oy = p.mountainMapPos.y * 16
  -- Camera focus is in the CURRENT map's coordinates. Mesh assets use Kanto-global coordinates.
  local cx = ox + (p.cam.fx or p.cam.ex or 0)
  local cy = oy + (p.cam.fy or p.cam.ey or 0)
  -- Conservative culling for third-person camera; ensures fast turns see nearby rock.
  local radius = 1150
  local want = {}
  for i,a in ipairs(parts) do
    local x0,y0,x1,y1=a[1],a[2],a[3],a[4]
    if cx+radius >= x0 and cx-radius <= x1 and cy+radius >= y0 and cy-radius <= y1 then
      want[#want+1]=i
    end
  end
  -- GPU uploads are staggered to avoid stalling all 37 map loads at once.
  local made=0
  for _,i in ipairs(want) do
    if (loaded[i]==nil or dirty[i]) and made<2 then
      local ok = pcall(prepare,i)
      if not ok then
        if loaded[i]==nil then loaded[i]=false end
        dirty[i]=nil
      end
      made=made+1
    end
  end
  love.graphics.setShader(shader)
  love.graphics.setDepthMode("lequal",true)
  shader:send("uView","row",p.view)
  shader:send("uProj","row",p.proj)
  shader:send("uMapOrigin", {ox,oy})
  shader:send("uFog", {p.fog[1],p.fog[2],p.fog[3],p.fogStrength or 1})
  shader:send("uFogRange", {p.fogStart,p.fogEnd})
  shader:send("uTint",p.tint or {1,1,1})
  local reveal={}
  for i=1,6 do reveal[i]=(p.revealTargets or {})[i] or {0,0,0,1} end
  shader:send("uRevealCount",#(p.revealTargets or {}))
  shader:send("uRevealTargets",unpack(reveal))
  love.graphics.setColor(1,1,1,1)
  for _,i in ipairs(want) do
    if loaded[i] then love.graphics.draw(loaded[i]) end
  end
end
return Mountain
