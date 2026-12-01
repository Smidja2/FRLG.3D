-- Mt. Ember approved V6 outdoor geometry. Native collision and scripts stay in the engine.
local E={}
local read, spec, textures
local W,H=57,54
function E.setReader(fn) read=fn end
local function info()
 if not spec and read then local raw=read('mountain/ember/layout.lua');if raw then spec=assert(load(raw,'@ember/layout.lua'))() end end
 return spec
end
function E.matches(L)
 if not L or not L.midAt or (L.trueWidth or L.width)~=W or (L.trueHeight or L.height)~=H then return false end
 local s=info();if not s then return false end
 local n=0
 for _,q in ipairs(s.sample) do local ok,v=pcall(L.midAt,L,q[1]%W,math.floor(q[1]/W));if ok and v==q[2] then n=n+1 end end
 return n>=#s.sample*.95
end
local function texture(i,kind)
 textures=textures or {}
 if not textures[i] then
  local raw=assert(read('mountain/ember/'..i..'.png'))
  local t=love.graphics.newImage(love.filesystem.newFileData(raw,'ember.png'))
  t:setFilter('linear','linear');local wrap=(kind==1 or kind==4) and 'clamp' or 'repeat';t:setWrap(wrap,wrap);textures[i]=t
 end
 return textures[i]
end
function E.releaseTextures() for _,t in pairs(textures or {}) do t:release() end;textures=nil end
function E.mesh(owner,tick,format)
 local raw=read and read('mountain/ember/exterior.bin');if not raw or raw:sub(1,4)~='EMB6' then return nil end
 local k=5
 local function u8() local a=assert(raw:byte(k));k=k+1;return a end
 local function u16() local a,b=raw:byte(k,k+1);k=k+2;return a+b*256 end
 local function i16() local a=u16();return a>=32768 and a-65536 or a end
 local function u32() local a=u16();return a+65536*u16() end
 local batches, buckets,nv,nt={}, {},0,0
 local function index(a,b,c,priority)
  local dx,dy,ex,ey=b[1]-a[1],b[2]-a[2],c[1]-a[1],c[2]-a[2];local den=dx*ey-dy*ex
  if math.abs(den)<.000001 or math.max(a[3],b[3],c[3])<0 then return end
  local x0,x1=math.max(0,math.floor(math.min(a[1],b[1],c[1])/16)),math.min(W-1,math.floor(math.max(a[1],b[1],c[1])/16))
  local y0,y1=math.max(0,math.floor(math.min(a[2],b[2],c[2])/16)),math.min(H-1,math.floor(math.max(a[2],b[2],c[2])/16))
  local t={a[1],a[2],a[3],dx,dy,ex,ey,b[3]-a[3],c[3]-a[3],1/den,priority}
  for y=y0,y1 do for x=x0,x1 do local j=y*W+x+1;local q=buckets[j];if not q then q={};buckets[j]=q end;q[#q+1]=t end end
 end
 local n=u16()
 for i=1,n do
  local kind,count,ni=u8(),u16(),u32();local v,idx={},{}
  local x0,y0,x1,y1=1e9,1e9,-1e9,-1e9
  for j=1,count do
   local x,y,z,u,t=i16()/16,i16()/16,i16()/16,i16()/256,i16()/256
   v[j]={x,y,z,u,t,0,0,1,1,1,1};x0=math.min(x0,x);x1=math.max(x1,x);y0=math.min(y0,y);y1=math.max(y1,y)
   if j%512==0 then tick() end
  end
  for j=1,ni do local a=u16();assert(a>=1 and a<=count);idx[j]=a end
  if kind~=3 then for j=1,ni,3 do index(v[idx[j]],v[idx[j+1]],v[idx[j+2]],kind==4 and 2 or (kind==0 and 0 or 1));if j%1500==1 then tick() end end end
  local mesh=love.graphics.newMesh(format,v,'triangles','static');mesh:setVertexMap(idx)
  batches[#batches+1]={kind='emberExterior',owner=tostring(owner),mesh=mesh,texture=texture(i,kind),x0=x0,y0=y0,x1=x1,y1=y1}
  nv=nv+count;nt=nt+ni/3;tick()
 end
 assert(k==#raw+1,'Mt Ember packed asset length mismatch')
 local function sample(x,y)
  local cx,cy=math.floor(x/16),math.floor(y/16)
  if cx<0 or cy<0 or cx>=W or cy>=H then return nil end
  local best,priority=nil,-1
  for _,t in ipairs(buckets[cy*W+cx+1] or {}) do
   local px,py=x-t[1],y-t[2];local u=(px*t[7]-py*t[6])*t[10];local v=(t[4]*py-t[5]*px)*t[10]
   if u>=-1e-6 and v>=-1e-6 and u+v<=1.000001 then
    local z=t[3]+u*t[8]+v*t[9]
    if t[11]>priority or (t[11]==priority and (not best or z>best)) then best,priority=z,t[11] end
   end
  end
  return best
 end
 return batches,nv,nt,sample
end
function E.apply(g,p,sample,tick)
 g.emberSample=sample
 -- Exact triangle heights are authoritative; cached tile corners support foliage and other consumers.
 for y=0,H-1 do for x=0,W-1 do
  local k=y*W+x+1;local ax,ay=x*16,y*16;local z=sample(ax+8,ay+8)
  if z then g.surface[k]={sample(ax+.01,ay+.01) or z,sample(ax+15.99,ay+.01) or z,sample(ax+15.99,ay+15.99) or z,sample(ax+.01,ay+15.99) or z} end
  local c=p.cell(x,y);if c and (c.kind=='ground' or c.kind=='grass' or c.kind=='door' or c.kind=='ledge' or c.kind=='water') then g.surfaceWalk[k]=true end
 end;tick() end
end
function E.tintGrass(g,tick)
 local s=info();if not s then return end
 for _,o in ipairs(g.foliageInstances or {}) do if o.type=='tallGrass' then
  local i=math.floor(o.y/16)*W+math.floor(o.x/16)+1;local c=s.grass[i]
  if c then
   -- Existing grass texture is neutral grayscale; compensate its mean luminance at the roots.
   o.groundTint={math.min(1,c[1]*1.042),math.min(1,c[2]*1.042),math.min(1,c[3]*1.042)}
   o.z=g.emberSample(o.x,o.y) or o.z;o.corners=g.surface[i]
  end
 end end;tick()
end
-- Visual-only regional backdrop, packed offline. No map loads, NPCs or collision.
function E.overlook(Scene,tick)
 local raw=read and read('mountain/ember/overlook.bin')
 if not raw or raw:sub(1,4)~='EMO1' then return nil,nil end
 local k=5
 local function u8() local a=assert(raw:byte(k));k=k+1;return a end
 local function u16() local a,b=raw:byte(k,k+1);k=k+2;return a+b*256 end
 local function i16() local a=u16();return a>=32768 and a-65536 or a end
 local n=u16();local ni=u16()+65536*u16();local v,i={},{}
 local x0,y0,x1,y1=1e9,1e9,-1e9,-1e9
 for j=1,n do
  local x,y,z=i16(),i16(),i16();local r,g,b=u8()/255,u8()/255,u8()/255
  v[j]={x,y,z,.5,.5,0,0,r,g,b,1};x0=math.min(x,x0);y0=math.min(y,y0);x1=math.max(x,x1);y1=math.max(y,y1)
  if j%512==0 then tick() end
 end
 for j=1,ni do local a=u16();assert(a>=1 and a<=n);i[j]=a;if j%2048==0 then tick() end end
 assert(k==#raw+1,'Mt Ember overlook asset length mismatch')
 local land=Scene.makePiece(v,i,n,ni,tick,x0,y0,x1,y1)
 -- Extend beyond the existing camera far plane in all directions.
 local sea={}
 local r=8192
 for _,q in ipairs({{-r,-r},{r,-r},{r,r},{-r,r}}) do sea[#sea+1]={q[1],q[2],-6,.5,.5,0,0,1,1,1,.97} end
 local ocean=Scene.makePiece(sea,{1,2,3,1,3,4},4,6,tick,-r,-r,r,r)
 return land,ocean
end
return E
