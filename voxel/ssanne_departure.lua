-- Read-only story state. The cart owns movement, flags, sound and warp.
local use=...
local Engine=use('engine')
local A={}
local started,owner
local function clamp(x) return math.max(0,math.min(1,x)) end
function A.scene()
 local s=Engine.get('src.core.game3.scripting.space')
 local f=Engine.get('src.core.game3.scripting.flags')
 local vm=s and s.vm
 if not(vm and vm.store and f and f.getVar) then return nil end
 local ok,n=pcall(f.getVar,vm.store,vm.ctx,0x407E)
 if ok then return tonumber(n),vm.store end
end
function A.sample(name,t,docked,scene,store)
 if owner~=store then started=nil;owner=store end
 if name~='SSAnne_Exterior' or scene~=1 then started=nil end
 if scene and scene>=2 then return {visible=false,dx=0,dy=0,active=false} end
 if name=='SSAnne_Exterior' and scene==1 then
  started=started or t
  local elapsed=math.max(0,t-started)
  local u=clamp((elapsed-0.65)/4.0)
  -- Bow points west; clear the north-side pier before sailing west.
  local v=clamp((elapsed-0.35)/1.0)
  return {visible=u<1,active=true,dx=-680*u*u,dy=24*v*v*(3-2*v),elapsed=elapsed,rate=.45+.55*v}
 end
 return {visible=docked==true,dx=0,dy=0,active=false,rate=.20}
end
function A.camera(a,site,cam,Camera)
 if not(a and a.active and site) then return cam end
 -- Wide shot looking north over the ship and berth; no camera setting is changed.
 local aspect=math.max(.5,cam.width/cam.height)
 local span=math.max(320,580/aspect)
 local targetX=site.x+math.max(-260,a.dx*.48)
 local targetY=site.y+12
 return Camera.solve({fx=targetX,fy=targetY,fz=site.z+55,pitch=55,yaw=0,fov=48,scale=cam.height/span,width=cam.width,height=cam.height})
end
-- Stateless, bounded puffs: emit at the historical ship position, not attached
-- to the moving ship. The two outlets are the actual funnel cap centres.
function A.particles(site,a,t,cam)
 local v,i={},{}
 if not(site and a and a.visible) then return v,i end
 local function quad(x,y,z,size,r,g,b,alpha,flat)
  local hx,hy=cam.xa[1]*size,cam.xa[2]*size
  local ux,uy,uz=cam.ya[1]*size,cam.ya[2]*size,cam.ya[3]*size
  if flat then hx,hy,ux,uy,uz=size,0,0,size*.6,0 end
  local k=#v
  v[k+1]={x-hx-ux,y-hy-uy,z-uz,0,16,0,0,r,g,b,alpha}
  v[k+2]={x+hx-ux,y+hy-uy,z-uz,16,16,0,0,r,g,b,alpha}
  v[k+3]={x+hx+ux,y+hy+uy,z+uz,16,0,0,0,r,g,b,alpha}
  v[k+4]={x-hx+ux,y-hy+uy,z+uz,0,0,0,0,r,g,b,alpha}
  for _,n in ipairs({1,2,3,1,3,4}) do i[#i+1]=k+n end
 end
 local interval=a.active and .19 or .85
 local clock=a.active and a.elapsed or t
 local n=math.floor(clock/interval)
 for j=math.max(0,n-13),n do
  local age=clock-j*interval
  if age<2.5 then
   local k=age/2.5
   local u=clamp((j*interval-.65)/4.0)
   local dx=a.active and -680*u*u or 0
   local w=clamp((j*interval-.35)/1.0)
   local dy=a.active and 24*w*w*(3-2*w) or 0
   for _,f in ipairs({13,31}) do
    local x=site.x+dx+f*site.scale+age*(a.active and 25 or 8)
    local y=site.y+dy+math.sin(j*1.7+f)*age*1.7
    local z=site.z+39.85*site.scale+age*14
    local alpha=(a.active and .54 or .28)*math.min(1,age/.16)*(1-k)^1.2
    local gray=.52+.24*k
    quad(x,y,z,4+age*7,gray,gray,gray,alpha,false)
   end
  end
 end
 if a.active and a.elapsed>.75 then
  for j=1,12 do
   local age=j*.12;local emit=a.elapsed-age
   if emit>.65 then
    local u=clamp((emit-.65)/4.0)
    local x=site.x-680*u*u+60*site.scale+age*12
    for _,side in ipairs({-1,1}) do
     quad(x,site.y+a.dy+side*(12+age*20),site.sea+1.4,8+age*8,.88,.95,1,.36*(1-age/1.6),true)
    end
   end
  end
 end
 return v,i
end
return A
