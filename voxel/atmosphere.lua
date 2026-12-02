-- Static visual-only light placements. No native map edits, collision or actors.
local A={}
A.forestSites={
{41,53,0.00,84.38},
{5,10,0.00,85.00},
{49,6,0.00,81.06},
{5,59,0.00,76.59},
{21,33,0.00,81.71},
{48,30,0.00,85.00},
{29,13,0.00,72.00},
{23,57,0.00,83.03},
{5,41,0.00,79.98},
{5,26,0.00,78.24},
{42,18,0.00,72.00},
{30,46,0.00,74.30},
{18,7,0.00,72.00},
{41,40,0.00,72.00},
{14,49,0.00,72.00},
{21,21,0.00,80.83},
{38,6,0.00,74.61},
{13,16,0.00,82.31}
}
local function batch(kind,owner)
 return {atmosphere=kind,owner=owner,v={},indices={},x0=math.huge,y0=math.huge,x1=-math.huge,y1=-math.huge}
end
local function quad(b,p)
 local n=#b.v
 for i,q in ipairs(p) do
  b.v[n+i]={q[1],q[2],q[3],q[4],q[5],0,0,1,1,1,1}
  b.x0=math.min(b.x0,q[1]);b.x1=math.max(b.x1,q[1]);b.y0=math.min(b.y0,q[2]);b.y1=math.max(b.y1,q[2])
 end
 for _,i in ipairs({1,2,3,1,3,4}) do b.indices[#b.indices+1]=n+i end
end
function A.finish(b,format)
 if #b.v==0 then return nil end
 local m=love.graphics.newMesh(format,b.v,'triangles','static');m:setVertexMap(b.indices)
 b.mesh=m;b.v=nil;b.indices=nil;return b
end
function A.forest(batches,p,g,format)
 local beam,pool=batch(1,tostring(p.mapId)),batch(2,tostring(p.mapId))
 for _,s in ipairs(A.forestSites) do
  local x,y=s[1],s[2];local c=p.cell(x,y)
  if c and (c.kind=='ground' or c.kind=='grass') then
   local wx,wy=x*16+8,y*16+8;local z,top=s[3],s[4]
   local cell=g.surface and g.surface[y*g.cols+x+1]
   if cell then z=(cell[1]+cell[2]+cell[3]+cell[4])*.25 end
   for k=0,2 do
    local a=k*math.pi/3;local dx,dy=math.cos(a),math.sin(a)
    local bx,by=wx-12,wy-10
    quad(beam,{{bx-dx*3,by-dy*3,top,0,0},{bx+dx*3,by+dy*3,top,1,0},{wx+dx*12,wy+dy*12,z+.5,1,1},{wx-dx*12,wy-dy*12,z+.5,0,1}})
   end
   quad(pool,{{wx-12,wy-10,z+.15,0,0},{wx+12,wy-10,z+.15,1,0},{wx+12,wy+10,z+.15,1,1},{wx-12,wy+10,z+.15,0,1}})
  end
 end
 for _,b in ipairs({beam,pool}) do local m=A.finish(b,format);if m then batches[#batches+1]=m end end
end
function A.lamps(instances,format)
 local chunks={}
 for _,o in ipairs(instances or {}) do
  local t=o.type;local offsets
  if t=='streetlight' then local scale=o.scale or 1; offsets={{-5*scale,0,19.2*scale},{5*scale,0,19.2*scale}}
  elseif t=='streetlightBulbL' then offsets={{10.5,0,41.65}}
  elseif t=='streetlightBulbR' then offsets={{-10.5,0,41.65}} end
  if offsets then
   local key=tostring(o.owner)..':'..math.floor(o.x/256)..':'..math.floor(o.y/256)
   local b=chunks[key];if not b then b=batch(3,o.owner);chunks[key]=b end
   for _,q in ipairs(offsets) do
    local x,y,z=o.x+q[1],o.y+q[2],o.z+q[3]
    for k=0,1 do local dx,dy=math.cos(k*math.pi/2)*8,math.sin(k*math.pi/2)*8
     quad(b,{{x-dx,y-dy,z+8,0,0},{x+dx,y+dy,z+8,1,0},{x+dx,y+dy,z-8,1,1},{x-dx,y-dy,z-8,0,1}})
    end
   end
  end
 end
 local out={};for _,b in pairs(chunks) do local m=A.finish(b,format);if m then out[#out+1]=m end end;return out
end
return A
