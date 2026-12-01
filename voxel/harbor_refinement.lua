local H={}
local uv={wood={0.968750,0.281250},woodlight={0.906250,0.406250},dark={0.031250,0.031250},metal={0.281250,0.031250},rope={0.906250,0.406250},plank={0.906250,0.406250}}
local sites={
VermilionCity={{22,29,453,-6,0},{37,29,455,6,0},{22,31,453,-6,0},{24,31,455,6,0},{27,30,454,0,6},{30,30,454,0,6},{33,30,454,0,6},{35,25,453,-6,0},{37,25,455,6,0}},
SSAnne_Exterior={{31,1,770,-6,0},{33,1,771,6,0},{31,7,449,-6,0},{33,7,449,6,0},{31,11,770,-6,0},{33,11,771,6,0},{31,14,770,-6,0},{33,14,771,6,0},{46,2,805,0,-6},{46,4,770,0,6},{52,2,795,0,-6},{52,4,449,0,6},{57,9,449,-6,0},{59,9,771,6,0},{57,15,449,-6,0},{59,15,771,6,0},{57,21,449,-6,0},{59,21,771,6,0},{57,27,449,-6,0},{59,27,771,6,0}},
}
local function builder()
 local v,i={},{}
 local function quad(a,b,c,d,col)
  local k=#v;local t=uv[col]
  for _,p in ipairs({a,b,c,d}) do v[#v+1]={p[1],p[2],p[3],t[1],t[2],0,0,1,1,1,1} end
  for _,q in ipairs({1,2,3,1,3,4}) do i[#i+1]=k+q end
 end
 local function box(x,y,z,X,Y,Z,col)
  local a,b,c,d={x,y,z},{X,y,z},{X,Y,z},{x,Y,z};local e,f,g,h={x,y,Z},{X,y,Z},{X,Y,Z},{x,Y,Z}
  quad(a,d,c,b,col);quad(e,f,g,h,col);quad(a,b,f,e,col);quad(b,c,g,f,col);quad(c,d,h,g,col);quad(d,a,e,h,col)
 end
 local function batch(batches,fmt,owner,ship)
  if #v==0 then return end
  local x0,y0,x1,y1=math.huge,math.huge,-math.huge,-math.huge
  for _,p in ipairs(v) do x0=math.min(x0,p[1]);y0=math.min(y0,p[2]);x1=math.max(x1,p[1]);y1=math.max(y1,p[2]) end
  local mesh=love.graphics.newMesh(fmt,v,'triangles','static');mesh:setVertexMap(i)
  batches[#batches+1]={kind='landmark',landmark=ship and 'ship' or 'harborSupport',owner=tostring(owner),mesh=mesh,x0=x0,y0=y0,x1=x1,y1=y1}
 end
 return quad,box,batch
end
function H.append(batches,fmt,name,cell,grid,owner,surface,tick)
 local s=sites[name];if not s then return end
 local _,box,finish=builder()
 local sea=grid.seaLevel or -11
 for index,q in ipairs(s) do
  local x,y=q[1]*16+8+q[4],q[2]*16+8+q[5];local c=cell(q[1],q[2])
  local z=surface(grid,q[1]*16+8,q[2]*16+8)
  if c and c.mid==q[3] and z and z>sea+2 then
   -- Pile with dark submerged foot and iron bands. Top stays below deck.
   box(x-1.65,y-1.65,sea-18,x+1.65,y+1.65,z-.25,'wood')
   box(x-1.9,y-1.9,sea+1,x+1.9,y+1.9,sea+2,'metal')
   box(x-1.9,y-1.9,z-3,x+1.9,y+1.9,z-2,'dark')
   -- Low bollards only on the outer edge; no added collision or warp obstruction.
   if index%3==1 and (name~='SSAnne_Exterior' or q[2]>5) then
    box(x-1.3,y-1.3,z,x+1.3,y+1.3,z+2.8,'metal')
    box(x-1.9,y-1.9,z+2.8,x+1.9,y+1.9,z+3.5,'dark')
   end
  end
  tick()
 end
 finish(batches,fmt,owner,false)
 if name=='SSAnne_Exterior' then
  local a,b=cell(32,14),cell(33,15)
  if a and a.mid==737 and b and b.mid==800 then
   -- Boarding gangway aligns with native approach and original ship deck (z=0).
   -- Ship-dependent batch vanishes with the native departure event.
   local quad,box,finish=builder()
   for y=237,245,2 do box(516,y,-.7,524,y+2,.18,'plank') end
   for _,x in ipairs({515.8,524.2}) do
    for _,y in ipairs({237,241,245}) do box(x-.25,y-.25,.1,x+.25,y+.25,2.4,'metal') end
    box(x-.18,237,2.1,x+.18,245,2.4,'rope')
   end
   -- Twin mooring ropes and small cleats, outside the centre boarding lane.
   local function line(a,b)
    local dx,dy=b[1]-a[1],b[2]-a[2];local len=math.sqrt(dx*dx+dy*dy);local nx,ny=-dy/len*.22,dx/len*.22
    local p={a[1]+nx,a[2]+ny,a[3]-.22};local q={a[1]-nx,a[2]-ny,a[3]-.22};local r={b[1]-nx,b[2]-ny,b[3]-.22};local t={b[1]+nx,b[2]+ny,b[3]-.22}
    local P,Q,R,T={p[1],p[2],p[3]+.44},{q[1],q[2],q[3]+.44},{r[1],r[2],r[3]+.44},{t[1],t[2],t[3]+.44}
    quad(p,q,r,t,'rope');quad(P,T,R,Q,'rope');quad(p,P,Q,q,'rope');quad(q,Q,R,r,'rope');quad(r,R,T,t,'rope');quad(t,T,P,p,'rope')
   end
   for _,side in ipairs({-1,1}) do
    local x=520+side*15;local shipX=520+side*30
    box(x-1,232-1,0,x+1,232+1,2.2,'metal');box(x-1.5,231.5,1.8,x+1.5,232.5,2.4,'metal')
    local a={x,232,2};local b={x+side*7,236,-.8};local c={shipX,242,1.5};line(a,b);line(b,c)
   end
   finish(batches,fmt,owner,true)
  end
 end
end
function H.deckOcean(Scene,tick,w,h)
 local v,i={},{};local z=-11;local r=1024
 for _,q in ipairs({{-r,-r},{w*16+r,-r},{w*16+r,h*16+r},{-r,h*16+r}}) do
  v[#v+1]={q[1],q[2],z,.5,.5,0,0,1,1,1,.97}
 end
 i={1,2,3,1,3,4}
 return Scene.makePiece(v,i,#v,#i,tick,-r,-r,w*16+r,h*16+r)
end
return H
