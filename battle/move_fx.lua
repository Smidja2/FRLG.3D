-- World-space cosmetic geometry. No writes to battle state, RNG, native HP or timing.
return function(profiles)
 local F={}
 local pi=math.pi
 local colors={
 [0]={1,.91,.66},[1]={1,.51,.22},[2]={.78,.89,1},[3]={.72,.30,.92},[4]={.83,.55,.26},[5]={.67,.54,.36},[6]={.67,.91,.30},[7]={.53,.22,.88},[8]={.72,.83,.97},[9]={.86,.78,.87},[10]={1,.34,.08},[11]={.15,.65,1},[12]={.35,.93,.28},[13]={1,.88,.15},[14]={1,.30,.74},[15]={.51,.88,1},[16]={.42,.48,1},[17]={.51,.34,.66}}
 local familyColor={fire_stream=10,fire_ring=10,water_stream=11,bubbles=11,wave=11,water_orb=11,ice_beam=15,ice_storm=15,ice_shards=15,lightning=13,electric_contact=13,psychic=14,leaves=12,vines=12,drain=12,poison_orb=3,rocks=5,quake=4,heal=12,guard=11,explosion=10}
 local nameToId={};for id,p in pairs(profiles) do nameToId[p.name:gsub('_','')]=id end
 local function clamp(x,a,b)return math.max(a,math.min(b,x))end
 local function rgb(c,k)return {clamp(c[1]*k,0,1),clamp(c[2]*k,0,1),clamp(c[3]*k,0,1)}end
 local function mix(a,b,t)return {x=a.x+(b.x-a.x)*t,y=a.y+(b.y-a.y)*t,z=a.z+(b.z-a.z)*t}end
 local function offset(a,x,y,z)return{x=a.x+x,y=a.y+y,z=a.z+z}end
 local function norm(s)return tostring(s or ''):upper():gsub('^MOVE_',''):gsub('[^A-Z0-9]','')end
 function F.resolve(id,move)
  local n=tonumber(id) or (move and tonumber(move.numId)) or nameToId[norm(id)] or (move and nameToId[norm(move.id)])
  local p=profiles[n]; if not p then return nil end
  local typ=tonumber(move and move.type) or familyColor[p.kind] or 0
  local c=colors[typ] or colors[0]
  return {id=n,name=p.name,kind=p.kind,color=c,power=tonumber(move and move.power) or 0,category=move and move.category}
 end
 local function snapshot(m)
  if not m then return nil end
  return {x=m.x,y=m.y,lift=m.lift,visualSize=m.visualSize,motionOffsetX=m.motionOffsetX,motionOffsetY=m.motionOffsetY}
 end
 local function pos(m,ground,high)
  if not m then return nil end
  local h=clamp(tonumber(m.visualSize) or 10,4,23)
  local x,y=m.x+(m.motionOffsetX or 0),m.y+(m.motionOffsetY or 0)
  return {x=x,y=y,z=(ground(x,y) or 0)+(m.lift or 0)+h*(high or .55)}
 end
 function F.begin(s,id,move,side,target,opts)
  local p=F.resolve(id,move);if not p or not s.mons[side] then return end
  s.moveFX=s.moveFX or {hits={}}
  local f=s.moveFX
  local action=s.action
  if action and action.suppressFX then f.active=nil;f.last=nil;return end
  if f.active and f.active.miss and f.active.passThrough then
   f.tails=f.tails or {};f.tails[#f.tails+1]=f.active
   if #f.tails>4 then table.remove(f.tails,1) end
  end
  local targetIndex=target or (action and action.target) or side
  local travelling={fire_stream=true,water_stream=true,ice_beam=true,beam=true,bubbles=true,orb=true,water_orb=true,poison_orb=true,spit=true,leaves=true,needles=true,ice_shards=true,stars=true,rocks=true,psychic=true,sound=true,lightning=true,vines=true}
  local pass=opts and opts.miss and targetIndex~=side and travelling[p.kind] and p.name~='THUNDER' and p.name~='THUNDERBOLT' and p.name~='THUNDER_WAVE'
  f.active={p=p,side=side,target=targetIndex,t=0,miss=opts and opts.miss,turn=opts and opts.moveTurn,serial=s.serial,delay=action and action.fxDelay or 0,passThrough=pass}
  if f.active.miss then f.active.src=snapshot(s.mons[side]);f.active.dst=snapshot(s.mons[targetIndex]) end
  f.last=f.active
 end
 function F.finish(s,serial)
  local f=s.moveFX;local a=f and f.active
  if a and a.serial==serial then a.ended=true end
 end
 function F.hit(s,i,source)
  local f=s.moveFX;if not f or not f.last or not s.mons[i] or f.last.miss then return end
  local a=f.last;if a.t>3 or a.side==i then return end
  local prev=f.hits[i];if source=='hp' and prev and prev.source=='blink' and prev.t<.85 then return end
  f.hits[i]={p=a.p,t=0,source=source}
 end
 function F.step(s,dt)
  local f=s.moveFX;if not f then return end
  if f.last then f.last.t=f.last.t+dt end
  local a=f.active
  if a and a~=f.last then a.t=a.t+dt end
  if a then
   local special=a.p.name=='FIRE_BLAST' or a.p.name=='SLUDGE_BOMB'
   local life=(a.delay or 0)+(a.passThrough and 1.95 or special and .78 or .55)
   if (a.ended and a.t>math.max(life,(a.delay or 0)+.42)) or (a.passThrough and a.t>life) or a.t>4 then f.active=nil end
  end
  for i=#(f.tails or {}),1,-1 do local old=f.tails[i];if old~=f.last then old.t=old.t+dt end;if old.t>(old.delay or 0)+1.95 then table.remove(f.tails,i) end end
  for i,h in pairs(f.hits) do h.t=h.t+dt;if h.t>.48 then f.hits[i]=nil end end
 end
 -- One dynamic mesh of solid, depth-tested retro shapes. All colours are normalized.
 function F.rows(s,ground)
  local out={};local f=s.moveFX or {hits={}}
  local opacity=1
  local function v(p,c,bx,by)return {p.x,p.y,p.z,0,0,bx or 0,by or 0,c[1],c[2],c[3],opacity} end
  local function tri(a,b,c,col)out[#out+1]=v(a,col);out[#out+1]=v(b,col);out[#out+1]=v(c,col)end
  local function quad(a,b,c,d,col)tri(a,b,c,col);tri(a,c,d,col)end
  local function diamond(p,r,col,stretch)
   if r<.04 then return end
   local h=r*(stretch or 1);local a,b,c,d=v(p,col,0,h),v(p,col,r,0),v(p,col,0,-h),v(p,col,-r,0)
   for _,q in ipairs({a,b,c,a,c,d}) do out[#out+1]=q end
  end
  local function gem(p,r,c)
   if r<.04 then return end
   local a,b=offset(p,0,0,r),offset(p,0,0,-r)
   for k=0,3 do local q=k*pi/2;local w=q+pi/2;local l=offset(p,math.cos(q)*r,math.sin(q)*r,0);local m=offset(p,math.cos(w)*r,math.sin(w)*r,0);tri(a,l,m,rgb(c,.82+.15*(k%2)));tri(b,m,l,rgb(c,.58+.15*(k%2))) end
  end
  local function ribbon(a,b,width,c)
   local dx,dy=b.x-a.x,b.y-a.y;local len=math.sqrt(dx*dx+dy*dy)
   if len<.01 then dx,dy,len=1,0,1 end
   local x,y=-dy/len*width,dx/len*width
   quad(offset(a,x,y,0),offset(a,-x,-y,0),offset(b,-x,-y,0),offset(b,x,y,0),c)
   quad(offset(a,0,0,width),offset(a,0,0,-width),offset(b,0,0,-width),offset(b,0,0,width),c)
  end
  local function ring(p,r,w,c,vertical,angle)
   if r<.1 then return end
   for k=0,15 do local a=k*pi/8+(angle or 0);local b=a+pi/8
    local function q(t,d)if vertical then return offset(p,math.cos(t)*d,0,math.sin(t)*d)end;return offset(p,math.cos(t)*d,math.sin(t)*d,0)end
    quad(q(a,r),q(b,r),q(b,math.max(0,r-w)),q(a,math.max(0,r-w)),c)
   end
  end
  local function burst(p,t,c,count,radius)
   local u=clamp(t,0,1);for k=1,count do local a=k*2.399963;local d=radius*(.2+u*.8);local q=offset(p,math.cos(a)*d,math.sin(a)*d,(k%3-1)*d*.55+math.sin(u*pi)*2);diamond(q,(1-u)*1.5,c,1.5)end
  end
  local function drawAttack(a)
  if a and a.t>=(a.delay or 0) then
   local m,n=s.mons[a.side],s.mons[a.target];local p=a.p;local k,c,t=p.kind,p.color,a.t-(a.delay or 0)
   local src=pos(a.src or m,ground,.60);local dst=pos(a.dst or n or m,ground,.54)
   if src and dst then
    local u=clamp(t/.55,0,1);local pulse=.8+.2*math.sin(t*20);local dx,dy=dst.x-src.x,dst.y-src.y;local len=math.max(1,math.sqrt(dx*dx+dy*dy));local nx,ny=-dy/len,dx/len
    local limit=a.passThrough and 1+math.min(.85,22/len) or 1
    local function fade(q) return q<=1 and 1 or clamp((limit-q)/math.max(.001,limit-1),0,1) end
    local function flight(q) return math.max(0,math.min(limit,q)) end
    local function visible(q) return q>=0 and q<=limit end
    local function alpha(q) opacity=fade(q);return opacity end
    local feet=pos(a.dst or n or m,ground,.04);local own=pos(a.src or m,ground,.05)
    local function path(q,j,spread)
     local x=mix(src,dst,q);local z=math.sin(clamp(q,0,1)*pi)*(spread or 0);return offset(x,nx*math.sin(j*2.4+t*9)*z,ny*math.sin(j*2.4+t*9)*z,math.cos(j*2.4+t*9)*z)
    end
    local function stream(count,r,spread,shape,speed)
     for j=1,count do local q=(t*(speed or 2.2)-j*.105);if visible(q) then local x=path(q,j,spread);local size=r*(.65+.35*math.sin(clamp(q,0,1)*pi))*alpha(q);if shape=='gem' then gem(x,size,c) else diamond(x,size,rgb(c,.75+.25*(j%2)),shape=='leaf' and .48 or 1)end;opacity=1 end end
    end
    if p.name=='FIRE_BLAST' then
     local q=flight(t/0.60);local aFade=alpha(q);if aFade<=.005 then opacity=1;return end;local center=path(q,1,0)
     local radius=clamp((tonumber((a.dst or n or m).visualSize) or 10)*1.15,6,19)*(.32+.68*clamp(q*3,0,1))*aFade
     -- Thick crossed flame arms in a plane perpendicular to the shot; the
     -- five tips form the classic 大 glyph. 3D width gives a side silhouette.
     local function glyph(x,z) return offset(center,nx*x*radius,ny*x*radius,z*radius) end
     local arms={{0,-.02,0,1},{0,.22,-.95,.35},{0,.22,.95,.35},{0,-.02,-.72,-.86},{0,-.02,.76,-.86}}
     for j,b in ipairs(arms) do
      local base=glyph(b[1],b[2]);local tip=glyph(b[3],b[4]);local width=radius*(.15+.025*math.sin(t*28+j))
      -- Ribbon handles depth, while the custom front face remains visible head-on.
      local vx,vz=b[3]-b[1],b[4]-b[2];local l=math.sqrt(vx*vx+vz*vz);local px,pz=-vz/l*width,vx/l*width
      local function face(pt,w) return offset(pt,nx*px*w,ny*px*w,pz*w) end
      local mid=mix(base,tip,.67)
      quad(face(base,1),face(base,-1),face(mid,-.7),face(mid,.7),{1,.23,.025})
      tri(face(mid,.7),face(mid,-.7),tip,{1,.55,.055})
      local inner=mix(base,tip,.78);tri(face(base,.44),face(base,-.44),inner,{1,.88,.24})
      ribbon(base,mid,width*.48,{1,.37,.035})
      for h=1,3 do local f=(t*2+h*.31+j*.13)%1;local ep=mix(base,tip,f);ep=offset(ep,-dx/len*f*radius*.32,-dy/len*f*radius*.32,math.sin(t*23+j+h)*width);gem(ep,width*.35*(1-f),{1,.63,.08}) end
     end
     gem(center,radius*.23,{1,.69,.12});opacity=1
    elseif p.name=='SLUDGE_BOMB' then
     local q=flight(t/.65);local aFade=alpha(q);if aFade<=.005 then opacity=1;return end;local x=path(q,1,0)
     local arc=math.sin(clamp(q,0,limit)*pi)*clamp(len*.23,5,17)
     x=offset(x,0,0,arc);local r=(2.5+math.min(1.7,p.power/100))*aFade
     -- Low-poly rounded goo sphere, not the generic octahedral energy orb.
     local function goo(pt,radius,phase)
      if radius<.04 then return end
      local function point(i,j)
       local lat=-pi/2+i*pi/6;local ang=j*pi/6;local rr=radius*(1+.09*math.sin(ang*3+lat*4+phase)*math.cos(lat))
       return offset(pt,math.cos(ang)*math.cos(lat)*rr,math.sin(ang)*math.cos(lat)*rr,math.sin(lat)*rr)
      end
      for i=0,5 do for j=0,11 do local col=rgb({.59,.16,.76},.62+.36*(i+1)/6+.16*math.sin(j*2.3+i));quad(point(i,j),point(i,j+1),point(i+1,j+1),point(i+1,j),col) end end
      gem(offset(pt,-radius*.34,-radius*.22,radius*.82),radius*.19,{.92,.65,1})
     end
     goo(x,r,t*12)
     for j=1,5 do local f=q-j*.055;if f>=0 then local d=path(f,j,0);d=offset(d,nx*math.sin(j*4)*r*.42,ny*math.sin(j*4)*r*.42,math.sin(f*pi)*clamp(len*.23,5,17)-j*.15);gem(d,r*.19*fade(f),{.49,.13,.62}) end end
     opacity=1
    elseif k=='fire_stream' or k=='water_stream' or k=='ice_beam' or k=='beam' then
     local r=k=='fire_stream' and 1.8 or k=='water_stream' and 1.15 or .85
     if p.name=='HYPER_BEAM' or p.name=='HYDRO_CANNON' or p.name=='BLAST_BURN' then r=r*1.6 end
     if p.name=='EMBER' then stream(6,1.35,1.4,'gem',1.9)
     else local q=flight(t*3.4);local stop=mix(src,dst,q);local start=src;local width=1;if a.passThrough then width=clamp(1-math.max(0,t-.34)/.55,0,1);start=mix(src,dst,clamp((t-.34)*2.8,0,q));opacity=width end;if width>.02 then ribbon(start,stop,r*pulse*width,c);ribbon(start,stop,r*.34*width,{1,1,.92}) end;opacity=1;stream(12,r,2.4,k=='fire_stream' and 'gem' or nil,2.0) end
    elseif k=='bubbles' then
     for j=1,12 do local q=t*1.9-j*.10;if visible(q) then local x=path(q,j,3);local r=(.7+(j%3)*.38)*alpha(q);diamond(x,r,c);diamond(offset(x,0,0,.18),r*.45,{.85,1,1});opacity=1 end end
    elseif k=='lightning' then
     local last=p.name=='THUNDER' and offset(dst,0,0,21) or src;local q=flight(t*5);local endp=mix(last,dst,q);local start=last;local width=a.passThrough and clamp(1-math.max(0,t-.2)/.45,0,1) or 1;opacity=width
     for j=1,8 do local q=mix(start,endp,j/8);if j<8 then q=offset(q,nx*math.sin(j*7+t*35)*2,ny*math.sin(j*7+t*35)*2,math.sin(j*4+t*32)*2)end;ribbon(last,q,.45*pulse*width,c);ribbon(last,q,.16*width,{1,1,.92});last=q end;opacity=1
    elseif k=='orb' or k=='water_orb' or k=='poison_orb' or k=='spit' then
     local q=flight(t*2.2);local x=path(q,1,1);local r=(1.5+math.min(2,p.power/60))*alpha(q);gem(x,r*pulse,c);ring(x,r*1.4,.4*fade(q),rgb(c,1.25),true,t*5);opacity=1;stream(5,.6,1.3,nil,2.6)
    elseif k=='leaves' or k=='needles' or k=='ice_shards' or k=='stars' then stream(14,k=='leaves' and 1.5 or 1.1,3,k=='leaves' and 'leaf' or 'gem',2.1)
    elseif k=='vines' then
     for j=1,2 do local last=src;for h=1,10 do local q=h/10*flight(t*3);local x=path(q,j,3);local fadeAll=a.passThrough and clamp(1-math.max(0,t-.48)/.55,0,1) or 1;local w=alpha(q)*fadeAll;opacity=w;if w>.01 then ribbon(last,x,.42*w,c) end;last=x end end;opacity=1
    elseif k=='drain' then
     for j=1,10 do local q=t*2-j*.09;if q>=0 and q<=1 then gem(mix(dst,src,q),.75,c)end end
    elseif k=='rocks' then
     for j=1,6 do local q=t*1.8-j*.09;if visible(q) then local x=mix(src,dst,q);x=offset(x,nx*(j%3-1)*1.5,ny*(j%3-1)*1.5,math.sin(q*pi)*8);gem(x,(1.2+(j%3)*.45)*alpha(q),c);opacity=1 end end
    elseif k=='quake' or k=='wave' or k=='ground_trap' then
     local center=k=='wave' and mix(own,feet,u) or own
     for j=1,3 do local q=clamp(t*1.8-j*.17,0,1);if q>0 then ring(center,2+q*math.min(20,len+5),.7,c,false) end end
     for j=1,12 do local ang=j*2.4;local r=(2+u*12);gem(offset(center,math.cos(ang)*r,math.sin(ang)*r,1+math.abs(math.sin(t*14+j))*2),.7,c)end
    elseif k=='powder' or k=='ice_storm' or k=='vortex' or k=='fire_ring' then
     local center=mix(src,dst,math.min(1,t*2));for j=1,22 do local ang=j*2.4+t*(k=='vortex' and 8 or 4);local r=1.4+(j%5)*.8;local x=offset(center,math.cos(ang)*r,math.sin(ang)*r,(j%7-3)*.8);diamond(x,.6+(j%3)*.25,c,k=='ice_storm' and 1.5 or 1)end
    elseif k=='psychic' or k=='sound' then
     for j=1,5 do local q=t*1.8-j*.14;if visible(q) then local f=alpha(q);ring(mix(src,dst,q),(1.5+q*3)*f,.5*f,c,true,t);opacity=1 end end
    elseif k=='bind' then
     for j=1,4 do ring(offset(dst,0,0,(j-2)*1.3),2.5+.35*math.sin(t*9+j),.42,c,false,t*2) end
    elseif k=='guard' then
     for j=1,3 do ring(offset(src,0,0,(j-2)*1.8),4.4*pulse,.48,c,false,t*2)end;ring(src,5,.45,{.8,.95,1},true,t)
    elseif k=='heal' or k=='boost' or k=='utility' or k=='weather' or k=='flash' or k=='status' then
     local center=(k=='status' and dst or src);local col=k=='heal' and colors[12] or c
     for j=1,12 do local ang=j*2.4+t*3;local h=(t*7+j*.85)%8-3;local r=2.3+(j%3)*.8;diamond(offset(center,math.cos(ang)*r,math.sin(ang)*r,h),.8,col,1.3)end;ring(offset(center,0,0,-2),3+u*2,.5,col,false,t)
    elseif k=='explosion' then burst(src,u,c,24,13);ring(own,3+u*16,1,c,false)
    elseif k=='slash' then
     -- Swing arcs at the attacker; target hit flashes are driven by native impact.
     for j=1,3 do local q=offset(src,nx*(j-2)*1.1,ny*(j-2)*1.1,0);ring(q,2.7+u*1.6,.48,c,true,t*4+j) end
    elseif k=='flight' then burst(src,u,c,9,5)
    elseif k=='electric_contact' then ring(src,3,.5,c,true,t*7);burst(src,u,c,10,4)
    elseif k=='contact' then diamond(src,1.2*pulse,c,1.4);burst(src,math.min(.96,t*1.7),c,6,3) end
   end
  end
  opacity=1
  end
  for _,old in ipairs(f.tails or {}) do drawAttack(old) end
  drawAttack(f.active)
  for _,m in pairs(s.mons) do if m.burrowMarker and not m.fainted then
   local p={x=m.x,y=m.y,z=(ground(m.x,m.y) or 0)+.55};local c=m.burrowMarker=='water' and colors[11] or colors[4]
   local time=s.t or 0;ring(p,3.3+.65*math.sin(time*10),.48,c,false)
   for j=1,5 do local q=j*2.4+time*2;gem(offset(p,math.cos(q)*2.5,math.sin(q)*2.5,.7+math.abs(math.sin(time*9+j))*1.8),.55,c) end
  end end
  for i,h in pairs(f.hits) do local m=s.mons[i];local p=pos(m,ground,.55);if p then local u=clamp(h.t/.48,0,1);local c=h.p.color;if h.p.name=='SLUDGE_BOMB' then
   opacity=1-u;for j=1,18 do local ang=j*2.399963;local d=1+u*(4+j%5);local q=offset(p,math.cos(ang)*d,math.sin(ang)*d,math.sin(u*pi)*(2+j%4)-u*2);gem(q,(1-u)*(.55+j%3*.35),{.58,.17,.73}) end;opacity=1
  elseif h.p.name=='FIRE_BLAST' then burst(p,u,{1,.35,.06},24,11);burst(p,u,{1,.78,.15},12,7)
  else burst(p,u,c,14,7);if u<.6 then diamond(p,(1-u)*3.2,{1,.96,.79},1);ring(p,2+u*6,.65*(1-u),c,true)end end end end
  return out
 end
 return F
end
