-- Lossless, shared local geometry with per-cell translation, quarter-turn and baked colors.
-- Reconstruct the existing GYM1/2/3 byte stream before the unchanged renderer.
local P={}
local cachedReader,templates
local function cursor(raw,start)
 local k=start or 1
 local function u8() local a=assert(raw:byte(k),'placement byte');k=k+1;return a end
 local function u16() local a,b=raw:byte(k,k+1);assert(b,'placement word');k=k+2;return a+256*b end
 local function bytes(n) local s=raw:sub(k,k+n-1);assert(#s==n,'placement length');k=k+n;return s end
 local function pos()return k end
 return u8,u16,bytes,pos
end
local function word(n)n=n%65536;return string.char(n%256,math.floor(n/256))end
local function sequence(u16,n)
 local t,last={},0
 for j=1,n do last=(last+u16())%65536;t[j]=last end
 return t
end
local function shape(u16)
 local n,m=u16(),u16();assert(n>0 and m>0 and m%3==0,'placement shape')
 local x,y,z=sequence(u16,n),sequence(u16,n),sequence(u16,n)
 local ids=sequence(u16,m)
 for j=1,m do assert(ids[j]>=1 and ids[j]<=n,'placement topology')end
 return {n=n,m=m,x=x,y=y,z=z,ids=ids}
end
local function library(reader,tick)
 if cachedReader==reader and templates then return templates end
 local raw=assert(reader('interiors/gyms/shared_geometry.gsd'),'missing shared environment geometry')
 assert(raw:sub(1,4)=='GSD1','shared geometry version')
 local _,u16,_,pos=cursor(raw,5);local n=u16();local t={}
 for j=1,n do t[j]=shape(u16);if j%32==0 then tick() end end
 assert(pos()==#raw+1,'shared geometry trailing data');templates=t;cachedReader=reader;return t
end
function P.decode(raw,reader,tick)
 if type(raw)~='string' or raw:sub(1,4)~='GYM4' then return raw end
 local version=raw:sub(5,8);assert(version=='GYM1' or version=='GYM2' or version=='GYM3','placement source version')
 local _,head=cursor(raw,9);local w,h,nv,ng=head(),head(),head(),head()
 local prefix=raw:sub(5,20+2*w*h)
 local u8,u16,bytes,pos=cursor(raw,21+2*w*h)
 local dict=library(reader,tick);local groups={}
 for j=1,ng do
  local cell,ref,turn=u16(),u16(),u8();assert(cell>=1 and cell<=w*h and turn<=3,'placement transform')
  local s=ref==0 and shape(u16) or assert(dict[ref],'placement reference')
  groups[j]={cell=cell,turn=turn,s=s};if j%32==0 then tick() end
 end
 for j,g in ipairs(groups) do
  g.ids=sequence(u16,g.s.n);for _,id in ipairs(g.ids)do assert(id>=1 and id<=nv,'placement vertex index')end
  if j%32==0 then tick() end
 end
 local vertices,indices={},{}
 for j,g in ipairs(groups) do
  local s,ids,turn=g.s,g.ids,g.turn
  local r,gr,b=bytes(s.n),bytes(s.n),bytes(s.n)
  local ox,oy=((g.cell-1)%w)*1024,math.floor((g.cell-1)/w)*1024
  for a=1,s.n do
   local x,y=s.x[a],s.y[a]
   if turn==1 then x,y=1024-y,x elseif turn==2 then x,y=1024-x,1024-y elseif turn==3 then x,y=y,1024-x end
   local value=word(x+ox)..word(y+oy)..word(s.z[a])..r:sub(a,a)..gr:sub(a,a)..b:sub(a,a)
   local id=ids[a];assert(not vertices[id] or vertices[id]==value,'placement vertex conflict');vertices[id]=value
  end
  local ii={word(g.cell),word(s.m)}
  for a=1,s.m do ii[a+2]=word(ids[s.ids[a]]) end
  indices[j]=table.concat(ii)
  if j%16==0 then tick() end
 end
 local missing=u16()
 for j=1,missing do local id=u16();assert(id>=1 and id<=nv and not vertices[id],'placement unused vertex');vertices[id]=bytes(9)end
 assert(pos()==#raw+1,'placement trailing data')
 for j=1,nv do assert(vertices[j],'placement missing vertex')end
 return prefix..table.concat(vertices)..table.concat(indices)
end
return P
