-- Prebaked approved One Island group. Shared native foliage batches, no runtime terrain mesh generation.
local use=...
local S=use('sevii_region')
local I={}
local read, specs, textures
local sea=-3.5
function I.setReader(fn) read=fn end
function I.match(L)
 if not read then return nil end
 local name=S.nameForLayout(L)
 if not name then return nil end
 if not specs then specs=assert(load(assert(read('mountain/islands/index.lua')),'@islands/index.lua'))() end
 return specs[name]
end
local function texture(path,clamp)
 textures=textures or {};local key=path..tostring(clamp)
 if not textures[key] then
  local t=love.graphics.newImage(love.filesystem.newFileData(assert(read(path)),path))
  t:setFilter('linear','linear');local mode=clamp and 'clamp' or 'repeat';t:setWrap(mode,mode);textures[key]=t
 end
 return textures[key]
end
function I.releaseTextures() for _,t in pairs(textures or {}) do t:release() end;textures=nil end
-- Reuse the actual Viridian Pokemon Center exterior from the existing Kanto building pack.
-- Object 62 is anchored at the native Center warp (26,26). Do not reuse Pewter gym object 14.
local centerSource
local function centerModel()
 if centerSource then return centerSource end
 local raw=assert(read('buildings/095.bin'));local function word(k)local a,b=raw:byte(k,k+1);assert(b);return a+b*256 end
 local function signed(k)local v=word(k);return v>=32768 and v-65536 or v end
 local n,ni=word(1),word(3);assert(#raw==4+n*12+ni*2 and ni%3==0)
 local source,remap,v,idx={},{},{},{};local lo={1e9,1e9,1e9};local hi={-1e9,-1e9,-1e9}
 for i=1,n do local k=5+(i-1)*12;if word(k+10)==62 then
   local q={signed(k)/16,signed(k+2)/16,signed(k+4)/32,signed(k+6)/4096,signed(k+8)/4096}
   v[#v+1]=q;remap[i]=#v;for j=1,3 do lo[j]=math.min(lo[j],q[j]);hi[j]=math.max(hi[j],q[j]) end
 end end
 for j=0,ni-1,3 do local k=5+n*12+j*2;local a,b,c=remap[word(k)],remap[word(k+2)],remap[word(k+4)];if a and b and c then idx[#idx+1]=a;idx[#idx+1]=b;idx[#idx+1]=c end end
 assert(#idx>0);centerSource={v=v,i=idx,lo=lo,hi=hi};return centerSource
end
local function appendCenter(s,p,Scene,batches)
 local c=s.center;if not c then return 0,0 end
 local a=centerModel();local v={};local sx=(c[4]-c[1])/(a.hi[1]-a.lo[1]);local sy=(c[5]-c[2])/(a.hi[2]-a.lo[2]);local sz=(c[6]-c[3])/(a.hi[3]-a.lo[3]);local x0,y0,x1,y1=1e9,1e9,-1e9,-1e9
 for _,q in ipairs(a.v) do local x=c[7]+(q[1]-424)*sx;local y=c[8]+(q[2]-424)*sy;local z=c[3]+(q[3]-a.lo[3])*sz;v[#v+1]={x,y,z,q[4],q[5],0,0,1,1,1,1};x0=math.min(x0,x);x1=math.max(x1,x);y0=math.min(y0,y);y1=math.max(y1,y) end
 local mesh=love.graphics.newMesh(Scene.FORMAT,v,'triangles','static');mesh:setVertexMap(a.i)
 batches[#batches+1]={kind='islandExterior',owner=tostring(p.mapId),mesh=mesh,texture=texture('buildings/tex01.png',true),x0=x0,y0=y0,x1=x1,y1=y1}
 return #v,#a.i/3
end
function I.build(s,g,own,p,scale,Scene,HF,tick,data)
 local W,H=s.w,s.h
 local raw=assert(read('mountain/islands/'..s.name..'.bin'));assert(raw:sub(1,4)=='ISL1')
 local k=5
 local function u8() local a=assert(raw:byte(k));k=k+1;return a end
 local function u16() local a,b=raw:byte(k,k+1);k=k+2;return a+b*256 end
 local function i16() local a=u16();return a>=32768 and a-65536 or a end
 local function u32() local a=u16();return a+65536*u16() end
 local batches,buckets,nv,nt={}, {},0,0
 local function index(a,b,c,priority)
  local dx,dy,ex,ey=b[1]-a[1],b[2]-a[2],c[1]-a[1],c[2]-a[2];local den=dx*ey-dy*ex
  if math.abs(den)<.000001 then return end
  local x0,x1=math.max(0,math.floor(math.min(a[1],b[1],c[1])/16)),math.min(W-1,math.floor(math.max(a[1],b[1],c[1])/16))
  local y0,y1=math.max(0,math.floor(math.min(a[2],b[2],c[2])/16)),math.min(H-1,math.floor(math.max(a[2],b[2],c[2])/16))
  local t={a[1],a[2],a[3],dx,dy,ex,ey,b[3]-a[3],c[3]-a[3],1/den,priority}
  for y=y0,y1 do for x=x0,x1 do local j=y*W+x+1;local q=buckets[j];if not q then q={};buckets[j]=q end;q[#q+1]=t end end
 end
 local n=u16();assert(n==#s.batch)
 for i=1,n do
  local kind,count,ni=u8(),u16(),u32();local v,idx={},{}
  local x0,y0,x1,y1=1e9,1e9,-1e9,-1e9
  for j=1,count do
   local x,y,z,u,t=i16()/8,i16()/8,i16()/8,i16()/256,i16()/256
   v[j]={x,y,z,u,t,0,0,1,1,1,1};x0=math.min(x0,x);x1=math.max(x1,x);y0=math.min(y0,y);y1=math.max(y1,y)
   if j%512==0 then tick() end
  end
  for j=1,ni do local a=u16();assert(a>=1 and a<=count);idx[j]=a end
  if kind<3 or kind==4 or kind==5 then for j=1,ni,3 do index(v[idx[j]],v[idx[j+1]],v[idx[j+2]],kind);if j%1500==1 then tick() end end end
  local mesh=love.graphics.newMesh(Scene.FORMAT,v,'triangles','static');mesh:setVertexMap(idx)
  batches[#batches+1]={kind=kind==5 and 'fountainWater' or 'islandExterior',caveWater=kind==4 or kind==5,owner=tostring(p.mapId),mesh=mesh,texture=texture(s.batch[i][1],s.batch[i][2]),x0=x0,y0=y0,x1=x1,y1=y1}
  nv=nv+count;nt=nt+ni/3;tick()
 end
 assert(k==#raw+1,'Island packed asset length mismatch')
 local cv,ct=appendCenter(s,p,Scene,batches);nv=nv+cv;nt=nt+ct;tick()
 local heights={};for _,q in ipairs(s.heights) do heights[q[1]]=q[2] end
 local water,fresh={},{};for _,q in ipairs(s.fresh or {}) do fresh[q[1]]=q[2] end;g.surfSurface={};g.seaLevel=sea;g.hasWater=true
 for y=0,H-1 do for x=0,W-1 do
  local j=y*W+x+1;local c=own.cell(x,y)
  if fresh[j] or (c and c.kind=='water') then water[j]=true;g.surfSurface[j]=fresh[j] or sea end
 end;tick() end
 local function sample(x,y)
  local cx,cy=math.floor(x/16),math.floor(y/16)
  if cx<0 or cy<0 or cx>=W or cy>=H then return nil end
  local j=cy*W+cx+1
  if water[j] and not fresh[j] and not s.eventIsland then return sea end
  local best,priority=nil,-1
  for _,t in ipairs(buckets[j] or {}) do
   local px,py=x-t[1],y-t[2];local u=(px*t[7]-py*t[6])*t[10];local v=(t[4]*py-t[5]*px)*t[10]
   if u>=-1e-6 and v>=-1e-6 and u+v<=1.000001 then
    local z=t[3]+u*t[8]+v*t[9]
    if (t[11]<3 or fresh[j]) and (t[11]>priority or (t[11]==priority and (not best or z>best))) then best,priority=z,t[11] end
   end
  end
  if fresh[j] then return (priority>=4 and best) or fresh[j] end
  if s.eventIsland then return best or sea end
  return (priority>0 and best) or heights[j] or best
 end
 g.emberSample=sample
 for y=0,H-1 do for x=0,W-1 do
  local j=y*W+x+1;local a,b=x*16,y*16;local z=sample(a+8,b+8)
  if z then g.surface[j]={sample(a+.01,b+.01) or z,sample(a+15.99,b+.01) or z,sample(a+15.99,b+15.99) or z,sample(a+.01,b+15.99) or z} end
  local c=own.cell(x,y);if c and (c.kind=='ground' or c.kind=='grass' or c.kind=='door' or c.kind=='ledge' or c.kind=='water') then g.surfaceWalk[j]=true end
 end;tick() end
 -- Reuse stock models. Explicit approved placements replace the automatic instances of the same types.
 local instances,seen={},{}
 for _,o in ipairs(s.props) do
  local typ,x,y,mid=o[1],o[2],o[3],o[4]
  local cx,cy=math.floor((x-(typ=='tree' and 8 or 0))/16),math.floor(y/16)
  local c=own.cell(cx,cy);local j=math.floor(y/16)*W+math.floor(x/16)+1
  local key=typ..':'..x..':'..y
  if not seen[key] and (mid==0 or (c and c.mid==mid)) then
   local z=typ=='rock2' and sea or sample(x,y) or (s.explicitProps and tonumber(o[7] or o[6])) or HF.surfaceAt(g,x,y)
   if z then
    local obj={type=typ,owner=tostring(p.mapId),x=x,y=y,z=z,corners=g.surface[j]}
    if s.explicitProps then
     if typ=='fence' then obj.fenceKey=o[5] elseif typ=='coastalMetal' then obj.metalKey=o[5] end
    end
    if typ=='tallGrass' then obj.groundTint={math.min(1,o[5]/255*1.042),math.min(1,o[6]/255*1.042),math.min(1,o[7]/255*1.042)} end
    instances[#instances+1]=obj;seen[key]=true
   end
  end
 end
 g.foliageInstances=instances
 for _,b in ipairs(Scene.buildFoliage(instances,tick)) do batches[#batches+1]=b end
 -- Reuse the existing Memorial Pillar landmark, no duplicate packed landmark geometry.
 for _,o in ipairs(s.landmarks or {}) do
  if o[1]=='memorial' and Scene.appendLandmark then
   Scene.appendLandmark(batches,o[1],o[2],o[3],sample(o[2],o[3]) or o[4],p.mapId)
  end
 end
 local function plane(x0,y0,x1,y1,z)
  local v={};for _,q in ipairs({{x0,y0},{x1,y0},{x1,y1},{x0,y1}}) do v[#v+1]={q[1],q[2],z,q[1],q[2],0,0,1,1,1,.97} end
  return Scene.makePiece(v,{1,2,3,1,3,4},4,6,tick,x0,y0,x1,y1)
 end
 local mask=love.graphics.newImage(love.filesystem.newFileData(assert(read('mountain/islands/'..s.name..'_sea.png')),'island_sea.png'));mask:setFilter('linear','linear')
 local tex=love.graphics.newImage(data);tex:setFilter('nearest','nearest')
 local flySpots={};for _,o in ipairs(instances) do if o.type=='tallGrass' or o.type=='tree' then flySpots[#flySpots+1]={o.x,o.y,o.z} end end
 return {mapId=p.mapId,mapName=s.region,cutTrees={},grid=g,pieces=s.inland and {} or {plane(0,0,W*16,H*16,sea)},texture=tex,seaMaterial=mask,seaOrigin=s.origin,scenerySea=not s.inland and plane(-8192,-8192,8192,8192,sea-.25) or nil,foliage=batches,flySpots=flySpots,verts=nv,tris=nt,built={mapId=p.mapId,def=p.def,x0=0,y0=0,x1=W-1,y1=H-1,whole=true,heightScale=scale}}
end
return I
