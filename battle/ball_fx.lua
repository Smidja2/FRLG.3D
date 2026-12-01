-- Cosmetic send-out / recall director. Native ball events and scale tweens
-- remain authoritative; no battle state, callbacks, RNG or timing are changed.
local F={}
local function clamp(x,a,b)return math.max(a,math.min(b,x))end
local function lerp(a,b,t)return{x=a.x+(b.x-a.x)*t,y=a.y+(b.y-a.y)*t,z=a.z+(b.z-a.z)*t}end
local function offset(p,x,y,z)return{x=p.x+x,y=p.y+y,z=p.z+z}end
local function slots(s)return s.double and 4 or 2 end
local function point(m)return{x=m.x+(m.motionOffsetX or 0),y=m.y+(m.motionOffsetY or 0),height=clamp(m.bodyHeight or m.visualSize or 10,3,40),lift=(m.lift or 0)+(m.baseLift or 0)}end
local function owner(s,i)
 if i%2==1 then return s.arena.left end
 if s.wild then return nil end
 if i==4 and s.enemyB then return s.enemyBPos or s.arena.right end
 return s.enemyPos or s.arena.right
end
local function state(s)s.ballFX=s.ballFX or {events={},prev={}};return s.ballFX end
function F.open(s,i,cinematic)
 if not i or i<1 or i>slots(s) then return end
 local f=state(s);f.events[i]={kind='release',t=0,mon=nil,cinematic=cinematic==true};f.prev[i]=nil
end
function F.step(s,dt,shown,withdrawSlot,phase)
 local f=state(s)
 for i=1,slots(s) do
  local m=s.mons[i];local p=shown(i) or {};local scale=tonumber(p.scale) or 1
  local prev=f.prev[i];local e=f.events[i]
  if m and not m.fainted and p.visible~=false and scale<.995 and not (e and e.kind=='release') and
      (withdrawSlot==i or (prev and prev.mon==m and prev.visible and scale<prev.scale-.001 and (phase=='switching' or phase=='shift_prompt'))) then
   if not e or e.kind~='recall' or e.mon~=m then e={kind='recall',t=0,mon=m,at=point(m)};f.events[i]=e end
  end
  if e then
   if e.kind=='release' and m and p.visible~=false and (not e.mon or e.mon~=m) then e.mon=m;e.at=point(m) end
   if e.kind=='recall' and m==e.mon and p.visible~=false then e.at=point(m) end
   e.t=e.t+dt
   if e.t>(e.kind=='release' and .48 or .42) then f.events[i]=nil end
  end
  f.prev[i]={mon=m,visible=p.visible~=false,scale=scale}
 end
end
function F.model(s,i,m,p)
 local e=s.ballFX and s.ballFX.events[i]
 if not e or not m or m.fainted or (e.mon and e.mon~=m) or not p or p.visible==false then return 1,0 end
 local scale=clamp(tonumber(p.scale) or 1,.01,1)
 return scale,math.min(.85,(1-scale)*1.1)
end
function F.rows(s,ground,drawInfo)
 local out={};local f=s.ballFX or {events={}}
 local red={1,.055,.12};local pink={1,.35,.39};local core={1,.89,.82};local dark={.12,.10,.12};local white={.93,.92,.90}
 local function v(p,c)return{p.x,p.y,p.z,0,0,0,0,c[1],c[2],c[3],1}end
 local function tri(a,b,c,col)out[#out+1]=v(a,col);out[#out+1]=v(b,col);out[#out+1]=v(c,col)end
 local function quad(a,b,c,d,col)tri(a,b,c,col);tri(a,c,d,col)end
 local function beam(a,b,w,col)
  local dx,dy=b.x-a.x,b.y-a.y;local len=math.sqrt(dx*dx+dy*dy);if len<.001 then dx,dy,len=1,0,1 end
  local x,y=-dy/len*w,dx/len*w
  quad(offset(a,x,y,0),offset(a,-x,-y,0),offset(b,-x,-y,0),offset(b,x,y,0),col)
  quad(offset(a,0,0,w),offset(a,0,0,-w),offset(b,0,0,-w),offset(b,0,0,w),col)
 end
 local function gem(p,r,col)
  for k=0,5 do local a=k*math.pi/3;local b=a+math.pi/3;local l=offset(p,math.cos(a)*r,math.sin(a)*r,0);local n=offset(p,math.cos(b)*r,math.sin(b)*r,0);tri(offset(p,0,0,r),l,n,col);tri(offset(p,0,0,-r),n,l,col) end
 end
 local function ball(p,r)
  local function ring(k,z,rr)return offset(p,math.cos(k*math.pi/6)*rr,math.sin(k*math.pi/6)*rr,z)end
  for k=0,11 do
   tri(offset(p,0,0,r),ring(k,r*.08,r),ring(k+1,r*.08,r),red)
   quad(ring(k,r*.08,r),ring(k,-r*.08,r),ring(k+1,-r*.08,r),ring(k+1,r*.08,r),dark)
   tri(offset(p,0,0,-r),ring(k+1,-r*.08,r),ring(k,-r*.08,r),white)
  end
  gem(offset(p,0,-r,0),r*.24,white)
 end
 for i,e in pairs(f.events) do
  local m=s.mons[i];local at=e.at or (m and point(m));local tr=owner(s,i)
  if at and tr and not (m and m.fainted and e.mon==m) then
   local dst={x=at.x,y=at.y,z=(ground(at.x,at.y) or 0)+at.lift+at.height*.52}
   local dx,dy=at.x-tr.x,at.y-tr.y;local d=math.max(.01,math.sqrt(dx*dx+dy*dy))
   local src={x=tr.x+dx/d*2.8,y=tr.y+dy/d*2.8,z=(ground(tr.x,tr.y) or 0)+9}
   local cinematic=e.kind=='release' and e.cinematic and not s.cinematicSkipped
   local landing={x=at.x,y=at.y,z=(ground(at.x,at.y) or 0)+math.max(2,at.lift+1.5)}
   -- The projectile is cosmetic and uses the existing native release clock.
   -- Do not postpone native model visibility, scale or cries.
   if cinematic and e.t<.16 then
    local t=clamp(e.t/.16);local pos=lerp(src,landing,t);pos.z=pos.z+math.sin(t*math.pi)*8
    ball(pos,1.45)
   else
   local clock=cinematic and math.max(0,e.t-.16) or e.t
   local u=clamp(clock/(e.kind=='recall' and .25 or (cinematic and .16 or .29)),0,1)
   local a,b=cinematic and landing or src,dst;if e.kind=='recall' then a,b=dst,src end
   local fade=clamp(1-math.max(0,e.t-.22)/.22,0,1)
   local head=lerp(a,b,u);local tail=lerp(a,b,math.max(0,u-.6))
   if fade>0 then
    beam(tail,head,.92*fade,red);beam(tail,head,.36*fade,core);gem(head,1.55*fade,pink)
    for k=1,9 do local q=clamp(u-k*.062,0,1);local p=lerp(a,b,q);local angle=k*2.39996+e.t*12;local spread=(1-q)*1.7+.4
     gem(offset(p,math.cos(angle)*spread,math.sin(angle)*spread,math.sin(angle*2)*spread),.52*fade,pink)
    end
   end
   ball(cinematic and landing or src,1.45)
   local flash=e.kind=='release' and dst or src
   if clock>.12 and fade>0 then for k=1,8 do local ang=k*math.pi/4;local r=2+u*5;gem(offset(flash,math.cos(ang)*r,math.sin(ang)*r,math.sin(ang*2)*r*.45),.7*fade,core) end end
   end
  end
 end
 -- Faint return: follow the existing defeat shrink, not a new clock.
 -- No flash, no hold, no change to the native callback or model pose.
 if drawInfo then
  for i=1,slots(s) do
   local m=s.mons[i];local tr=owner(s,i)
   if m and m.fainted and tr then
    local visible,scale,lift=drawInfo(m)
    if visible and scale and scale<1 and scale>0 then
     local at=point(m)
     local dst={x=at.x,y=at.y,z=(ground(at.x,at.y) or 0)+(lift or 0)+at.height*.52*scale}
     local dx,dy=at.x-tr.x,at.y-tr.y;local d=math.max(.01,math.sqrt(dx*dx+dy*dy))
     local src={x=tr.x+dx/d*2.8,y=tr.y+dy/d*2.8,z=(ground(tr.x,tr.y) or 0)+9}
     local progress=clamp((1-scale)/.88,0,1)
     local head=lerp(dst,src,progress)
     local tail=lerp(dst,src,math.max(0,progress-.7))
     local width=.7*(1-.55*progress)
     -- The full red return ray is visible throughout shrink; a brighter
     -- traveling streak follows the same scale progression. No white burst.
     beam(dst,src,width*.48,red)
     beam(tail,head,width,red)
     beam(tail,head,width*.36,pink)
    end
   end
  end
 end
 return out
end
return F
