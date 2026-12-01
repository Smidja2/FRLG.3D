-- V14: native-event-driven, cosmetic movement. No battle state or clock writes.
return function(A,profiles)
 local M={}
 local pi=math.pi
 local function clamp(x,a,b)return math.max(a,math.min(b,x))end
 local function ease(t)t=clamp(t,0,1);return t*t*(3-2*t)end
 local sets={}
 local function group(kind,str)for n in str:gmatch('%S+') do sets[n]=kind end end
 group('air','FLY BOUNCE')
 group('burrow','DIG DIVE')
 group('throw','SEISMIC_TOSS VITAL_THROW SUBMISSION')
 group('grapple','BIND WRAP CLAMP CONSTRICT VICE_GRIP')
 group('jump','JUMP_KICK HI_JUMP_KICK SKY_UPPERCUT SKY_ATTACK BODY_SLAM STOMP WATERFALL')
 group('rush','QUICK_ATTACK EXTREME_SPEED MACH_PUNCH FAKE_OUT AERIAL_ACE FAINT_ATTACK PURSUIT SHADOW_PUNCH VOLT_TACKLE')
 group('contact','TWINEEDLE NEEDLE_ARM BONE_CLUB LEECH_LIFE FLAME_WHEEL')
 group('ranged','DRAGON_RAGE STRING_SHOT POISON_STING ACID SLUDGE MUD_SLAP OCTAZOOKA AIR_CUTTER EGG_BOMB RAZOR_WIND SONIC_BOOM NIGHT_SHADE PSYWAVE COUNTER MIRROR_COAT')
 group('ground','EARTHQUAKE MAGNITUDE FISSURE SURF MUDDY_WATER ERUPTION EXPLOSION SELF_DESTRUCT')
 local contact={contact=true,slash=true,electric_contact=true}
 local ranged={stars=true,vortex=true,vines=true,powder=true,needles=true,sound=true,fire_stream=true,water_stream=true,wave=true,ice_beam=true,ice_storm=true,beam=true,bubbles=true,drain=true,leaves=true,orb=true,fire_ring=true,lightning=true,rocks=true,poison_orb=true,psychic=true,water_orb=true,spit=true,ice_shards=true}
 local charge={FLY=true,BOUNCE=true,DIG=true,DIVE=true,SKY_ATTACK=true,RAZOR_WIND=true,SOLAR_BEAM=true,SKULL_BASH=true}
 local byName={};for id,p in pairs(profiles) do byName[p.name:gsub('_','')]=id end
 function M.profile(id,move)
  local n=tonumber(id) or (move and tonumber(move.numId)) or byName[tostring(id or (move and move.id) or ''):upper():gsub('^MOVE_',''):gsub('[^A-Z0-9]','')]
  local p=profiles[n];if not p then return 'stationary',nil end
  local k=sets[p.name]
  if move and move.category=='status' and k~='air' and k~='burrow' and k~='grapple' and k~='ranged' and not ({LEECH_SEED=true,POISON_POWDER=true,STUN_SPORE=true,SLEEP_POWDER=true,SPORE=true,TOXIC=true,THUNDER_WAVE=true,GLARE=true,SMOKESCREEN=true,SAND_ATTACK=true})[p.name] then return 'stationary',p.name end
  return k or (contact[p.kind] and 'contact') or (ranged[p.kind] and 'ranged') or 'stationary',p.name
 end
 local function size(m)return clamp(tonumber(m and (m.bodyHeight or m.visualSize)) or 9,4,23)end
 local function unit(m,n,ar)
  local d=A.distance(m,n);if d<.01 then return ar.dx or 1,ar.dy or 0,0 end
  return (n.x-m.x)/d,(n.y-m.y)/d,d
 end
 local function legal(ar,m,p) return A.segment(m,p,function(x,y)return ar:inside(x,y)end) end
 local function back(ar,m,n,dist)
  local dx,dy=unit(m,n,ar)
  for _,f in ipairs({1,.72,.45,.22}) do
   for _,side in ipairs({0,1,-1}) do
    local p={x=m.x+(-dx-dy*side*.75)*dist*f,y=m.y+(-dy+dx*side*.75)*dist*f}
    if legal(ar,m,p) and A.distance(p,n)>A.distance(m,n)+.25 then return p end
   end
  end
 end
 -- Find a long, connected retreat, checking the whole route and other battlers.
 -- Prefer straight back; diagonal backsteps are allowed to avoid walls.
 local function longBack(s,m,n)
  local ar=s.arena;local dx,dy=unit(m,n,ar);local gap=A.distance(m,n)
  local desired=clamp(size(m)*2.5,32,48)
  local best,score
  for _,angle in ipairs({0,pi/6,-pi/6,pi/3,-pi/3}) do
   local ux=-dx*math.cos(angle)-dy*math.sin(angle)
   local uy=-dy*math.cos(angle)+dx*math.sin(angle)
   local prev=m
   for d=2,desired,2 do
    local q={x=m.x+ux*d,y=m.y+uy*d}
    if not legal(ar,prev,q) then break end
    local blocked=false
    for _,other in pairs(s.mons) do
     if other~=m and not other.fainted then
      local minGap=s.double and (ar.compact and 4 or 6) or (ar.compact and 5 or 8)
      if A.distance(q,other)<minGap and A.distance(q,other)<A.distance(prev,other) then blocked=true;break end
     end
    end
    if blocked then break end
    local gain=A.distance(q,n)-gap
    if gain>=2 then
     local value=gain+d*.15-math.abs(angle)*2
     if not score or value>score then best=q;score=value end
    end
    prev=q
   end
  end
  return best
 end
 local function approach(ar,m,n,reach,miss)
  local dx,dy,d=unit(m,n,ar)
  if d<=reach+.2 then return nil end
  for _,side in ipairs({0,1,-1}) do
   local shift=(miss and 3 or side*reach*.45)
   local p={x=n.x-dx*reach-dy*shift,y=n.y-dy*reach+dx*shift}
   if legal(ar,m,p) then return p end
  end
 end
 local function move(m,p,dt,speed,advance,setState,pose)
  if p and advance(m,p,dt,speed) then if not m.hit then setState(m,pose or 'run') end;return true end
  return false
 end
 local function pose(m,state,setState)if not m.hit and not m.fainted then setState(m,state)end end
 local function orbit(s,m,n,p,dt,advance,setState)
  local ar=s.arena;local center=n or ar.center;local radius=math.max(4,math.min(ar.span*.24, size(m)*1.2+5,22))
  p.angle=(p.angle or 0)+dt*(p.kind=='air' and 1.75 or 2.9)
  for _,k in ipairs({1,.7,.4}) do
   local q={x=center.x+math.cos(p.angle)*radius*k,y=center.y+math.sin(p.angle)*radius*k}
   if legal(ar,m,q) and move(m,q,dt,62,advance,setState,'run') then return end
  end
 end
 function M.begin(s,id,move,opts)
  local a=s.action;if not a then return end
  local m=s.mons[a.side];if not m then return end
  local kind,name=M.profile(id,move);a.motion=kind;a.moveName=name;a.turn=tonumber(opts and opts.moveTurn) or 0
  a.charge=charge[name] and a.turn==0 and not a.miss or false
  a.model=m;a.targetModel=s.mons[a.target];a.start={x=m.x,y=m.y};a.height=math.max(4,tonumber(m.bodyHeight) or size(m))*2
  a.fxDelay=0
  if kind=='air' or kind=='burrow' then
   local previous=m.specialPose
   if a.charge then
    m.specialPose={kind=kind,name=name,target=a.target,age=0,angle=math.atan2 and math.atan2(m.y-s.arena.center.y,m.x-s.arena.center.x) or 0,height=a.height}
    a.suppressFX=true
   else
    a.fromLift=previous and previous.height or a.height
    m.specialPose=nil;a.fxDelay=.22
   end
  elseif a.charge then a.suppressFX=true
  elseif kind=='ranged' and a.targetModel and a.targetModel~=m then
   a.retreat=longBack(s,m,a.targetModel)
   a.retreatReady=not a.retreat
   a.retreatElapsed=0
   -- The launcher waits for this prelude, then starts native animation and FX together.
  elseif kind=='contact' or kind=='grapple' or kind=='throw' or kind=='jump' or kind=='rush' then
   if a.targetModel and a.targetModel~=m then
    local gap=A.distance(m,a.targetModel)
    if gap<math.max(22,size(m)+size(a.targetModel)) and kind~='rush' then a.retreat=back(s.arena,m,a.targetModel,clamp(size(m)*.65,4,10)) end
    a.fxDelay=a.retreat and .32 or .14
   end
  end
 end
 -- Visual-only dodge, launched with native playback (after the ranged retreat).
 function M.prepareLaunch(s)
  local a=s.action;if not a then return end
  for i,d in pairs(s.dodges or {}) do
   if i==a.side or i==a.target then d.model.dodgeActive=nil;d.model.motionOffsetX=nil;d.model.motionOffsetY=nil;d.model.lift=0;s.dodges[i]=nil end
  end
 end
 function M.launch(s)
  local a=s.action;if not a or not a.miss or a.charge or a.suppressFX then return end
  local m,n=s.mons[a.side],s.mons[a.target]
  if not m or not n or m==n or n.fainted or n.specialPose or n.nativeVisible==false then return end
  local ar=s.arena;local dx,dy=unit(m,n,ar);local k=a.motion or 'stationary';local name=a.moveName
  local jump=k=='ground';local large=name=='FIRE_BLAST';local flying=(n.lift or 0)>2
  local impact=k=='ranged' and .44 or .35
  if name=='FIRE_BLAST' then impact=.60 elseif name=='SLUDGE_BOMB' then impact=.65
  elseif name=='FLAMETHROWER' or name=='HYPER_BEAM' or name=='ICE_BEAM' or name=='WATER_GUN' or name=='HYDRO_PUMP' then impact=.29
  elseif name=='THUNDER' or name=='THUNDERBOLT' then impact=.20 end
  local desired=clamp(size(n)*(.65)+(large and 6 or 2),5,20)
  local best
  if not jump then
   for _,scale in ipairs({1,.75,.5,.25}) do
    for _,sign in ipairs({-1,1}) do
     local q={x=n.x-dy*desired*scale*sign,y=n.y+dx*desired*scale*sign}
     if legal(ar,n,q) then
      local blocked=false
      for _,other in pairs(s.mons) do if other~=n and not other.fainted then
       local gap=ar.compact and 4 or 6;local start=A.distance(n,other)
       if not A.segment(n,q,function(x,y) local d=A.distance({x=x,y=y},other);return d>=math.min(gap,start)-.05 end) then blocked=true;break end
      end end
      if not blocked then best=q;break end
     end
    end
    if best then break end
   end
  end
  s.dodges=s.dodges or {}
  local delay=a.fxDelay or 0
  s.dodges[a.target]={model=n,serial=a.serial,t=0,dx=best and best.x-n.x or 0,dy=best and best.y-n.y or 0,begin=math.max(0,impact-.25)+delay,peak=impact+delay,hold=(k=='ranged' and .21 or .10),recover=.27,hop=jump and size(n)*.85 or not best and size(n)*.6 or large and size(n)*.33 or flying and size(n)*.18 or 0}
  n.dodgeActive=true
 end
 function M.dodgeStep(s,dt,phase,setState,choreo)
  for i,d in pairs(s.dodges or {}) do
   local n=s.mons[i];local a=s.action
   if not choreo or n~=d.model or n.fainted or n.hit or n.nativeVisible==false or n.specialPose or phase=='switching' or phase=='ending' or phase=='awarding' or phase=='shift_prompt' or (a and a.serial~=d.serial and (a.side==i or a.target==i)) then
    d.model.dodgeActive=nil;s.dodges[i]=nil
   else
    d.t=d.t+dt;local stop=d.peak+d.hold;local finish=stop+d.recover
    if d.t>=finish then n.dodgeActive=nil;s.dodges[i]=nil
    elseif d.t>=d.begin then
     local f=d.t<d.peak and ease((d.t-d.begin)/math.max(.01,d.peak-d.begin)) or d.t<=stop and 1 or 1-ease((d.t-stop)/d.recover)
     local x,y=d.dx*f,d.dy*f;local q={x=n.x+x,y=n.y+y}
     if legal(s.arena,n,q) then n.motionOffsetX=x;n.motionOffsetY=y end
     n.lift=(n.lift or 0)+d.hop*f;pose(n,'run',setState)
    end
   end
  end
 end
 function M.locked(m)return m and (m.specialPose~=nil or m.dodgeActive) end
 function M.finish(s,serial)
  local a=s.action;if not a or a.serial~=serial then return end
  if a.model and not a.charge and (a.motion=='air' or a.motion=='burrow') then a.model.specialPose=nil;a.model.motionVisible=nil;a.model.motionHidden=nil;a.model.lift=0 end
  if a.targetModel and a.motion=='throw' then a.targetModel.lift=0;a.targetModel.motionOffsetX=nil;a.targetModel.motionOffsetY=nil end
 end
 function M.clear(s)
  s.dodges=nil
  for _,m in pairs(s.mons) do m.dodgeActive=nil;m.specialPose=nil;m.motionVisible=nil;m.motionHidden=nil;m.burrowMarker=nil;m.motionOffsetX=nil;m.motionOffsetY=nil end
 end
 function M.step(s,dt,phase,setState,advance,choreo,nativeBattler)
  for i,m in pairs(s.mons) do
   m.motionVisible=nil;m.motionHidden=nil;m.burrowMarker=nil;m.motionOffsetX=nil;m.motionOffsetY=nil
   if m.fainted then m.specialPose=nil;m.lift=0 end
   if not choreo then m.specialPose=nil
   elseif m.specialPose then
    local p=m.specialPose;local a=s.action
    -- Engine resolves turns ahead of playback. Only reconcile at command boundary.
    local b=nativeBattler and nativeBattler(i)
    if phase=='command' and b and not b.semiInvulnerable and m.nativeVisible~=false then m.specialPose=nil
    elseif phase=='ending' or phase=='awarding' or phase=='switching' then m.specialPose=nil
    else
     p.age=p.age+dt
     local f=ease(p.age/.38);local n=s.mons[p.target]
     if n and n.fainted then n=nil end
     if p.kind=='air' then
      m.motionVisible=true;m.lift=p.height*f+math.sin(p.age*5)*.7*f;orbit(s,m,n,p,dt,advance,setState);pose(m,'run',setState)
     else
      m.lift=-size(m)*1.2*f;m.motionHidden=f>.85;m.motionVisible=not m.motionHidden;m.burrowMarker=p.name=='DIVE' and 'water' or 'soil'
      if f>.8 then orbit(s,m,n,p,dt,advance,setState) end
     end
    end
   end
  end
  local a=s.action
  if not choreo or not a or not a.active or not a.motion or a.charge then return end
  local m,n=s.mons[a.side],s.mons[a.target];if not m or m~=a.model or m.fainted or m.hit then return end
  local ar=s.arena;local t=a.time;local k=a.motion
  if k=='stationary' then return end
  if not n or n==m or n.fainted or n~=a.targetModel then pose(m,'attack',setState);return end
  local reach=math.max(ar.compact and 5 or 8,math.min(15,(size(m)+size(n))*.43))
  if k=='ranged' then
   if a.retreat and not a.retreatReady then
    a.retreatElapsed=(a.retreatElapsed or 0)+dt
    local d=A.distance(m,a.retreat)
    if d<=.8 or a.retreatElapsed>=.78 or not move(m,a.retreat,dt,185,advance,setState) then
     a.retreatReady=true;pose(m,'attack',setState)
    else pose(m,'run',setState) end
   else pose(m,'attack',setState) end
  elseif k=='ground' then pose(m,'attack',setState);m.pulse=math.max(0,1-t/.36)*.5
  elseif k=='air' or k=='burrow' then
   local f=ease(t/.48);m.motionVisible=true
   if k=='air' then m.lift=(a.fromLift or a.height)*(1-f);pose(m,'run',setState)
   else m.lift=-size(m)*1.2*(1-f)+math.sin(f*pi)*size(m)*.55;m.motionHidden=f<.3;m.burrowMarker=a.moveName=='DIVE' and 'water' or 'soil' end
   if not a.contacted then move(m,approach(ar,m,n,reach,a.miss),dt,160,advance,setState) end
   if t>.35 then pose(m,'attack',setState)end
  else
   local wind=a.retreat and .16 or .02
   if a.retreat and t<wind and not a.contacted then move(m,a.retreat,dt,115,advance,setState);pose(m,'run',setState);return end
   if not a.contacted and t<.5 then
    if move(m,approach(ar,m,n,reach,a.miss),dt,k=='rush' and 185 or 145,advance,setState) then pose(m,'run',setState)else pose(m,'attack',setState)end
   else pose(m,'attack',setState)end
   if k=='jump' and not a.contacted then m.lift=math.sin(clamp((t-wind)/.55,0,1)*pi)*size(m)*.65 end
   if k=='throw' and not a.miss and not a.contacted and not n.hit and not n.specialPose and A.distance(m,n)<=reach+2 then
    -- DX high arc adapted into 3D. Target lift only, not native damage or displacement.
    local q=clamp((t-math.max(wind,.12))/.68,0,1)
    local arc=math.sin(q*pi)
    n.lift=arc*math.max(size(m),size(n))*1.65
    local dx,dy=unit(n,m,ar);local shift=math.min(5,reach*.42)*arc
    local dest={x=n.x+dx*shift,y=n.y+dy*shift}
    if legal(ar,n,dest) then n.motionOffsetX=dx*shift;n.motionOffsetY=dy*shift end
    m.lift=math.sin(q*pi)*size(m)*.35
    if q>.05 and q<.95 then pose(m,'attack',setState) end
   end
  end
 end
 return M
end
