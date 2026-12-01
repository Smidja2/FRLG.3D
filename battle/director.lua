-- Visual-only director, driven by native playback rather than precomputed HP.
-- FRLG resolves damage before playing the event queue. Do not use raw HP to
-- faint during an active move: the finishing strike must be shown first.
return function(A)
  local D={}
  local groups={
    dash='QUICK_ATTACK EXTREMESPEED MACH_PUNCH PURSUIT FEINT_ATTACK TACKLE TAKE_DOWN DOUBLE_EDGE BODY_SLAM HEADBUTT SLAM SKULL_BASH MEGAHORN ROLLOUT',
    contact='SCRATCH CUT SLASH FURY_SWIPES FURY_ATTACK PECK DRILL_PECK BITE CRUNCH LEECH_LIFE VICE_GRIP VISE_GRIP POISON_FANG STEEL_WING WING_ATTACK AERIAL_ACE LOW_KICK KARATE_CHOP CROSS_CHOP BRICK_BREAK MEGA_KICK MEGA_PUNCH FIRE_PUNCH ICE_PUNCH THUNDER_PUNCH SHADOW_PUNCH DIZZY_PUNCH DYNAMIC_PUNCH SKY_UPPERCUT DOUBLE_KICK DOUBLESLAP DOUBLE_SLAP COMET_PUNCH ARM_THRUST ROCK_SMASH IRON_TAIL METAL_CLAW CRUSH_CLAW FALSE_SWIPE',
    ground='EARTHQUAKE MAGNITUDE FISSURE ROCK_SLIDE',
    beam='HYPER_BEAM SOLAR_BEAM SOLARBEAM FLAMETHROWER WATER_GUN HYDRO_PUMP ICE_BEAM THUNDERBOLT THUNDER SHOCK_WAVE PSYBEAM PSYCHIC BUBBLE_BEAM BUBBLEBEAM AURORA_BEAM SIGNAL_BEAM DRAGON_BREATH DRAGONBREATH',
    ranged='ROCK_THROW ROCK_TOMB ROCK_BLAST RAZOR_LEAF BULLET_SEED PIN_MISSILE NEEDLE_ARM BONE_CLUB BONEMERANG BONE_RUSH SHADOW_BALL SLUDGE_BOMB SWIFT SONIC_BOOM SONICBOOM SEISMIC_TOSS NIGHT_SHADE DRAGON_RAGE SPIKE_CANNON EXPLOSION SELFDESTRUCT SELF_DESTRUCT',
    aerial='FLY BOUNCE DIVE DIG',
    heal='RECOVER SOFT_BOILED SOFTBOILED REST SYNTHESIS MORNING_SUN MOONLIGHT MILK_DRINK SLACK_OFF WISH',
    guard='PROTECT DETECT ENDURE REFLECT LIGHT_SCREEN SAFEGUARD MIST'
  }
  local names={};for kind,str in pairs(groups) do for name in str:gmatch('%S+') do names[name]=kind end end
  function D.classify(move)
    local id=tostring(move and (move.id or move.name) or ''):upper():gsub('[%s%-]+','_')
    return names[id] or (move and move.category=='status' and 'status') or (move and move.category=='special' and 'ranged') or 'contact'
  end
  function D.index(k) if k=='enemy' or k==1 then return 2 elseif k=='player' or k==0 then return 1 end end
  function D.begin(s,side,target,move,miss)
    if not side then return end
    s.serial=(s.serial or 0)+1;s.exchange=nil
    s.action={serial=s.serial,side=side,target=target or 3-side,kind=D.classify(move),time=0,active=true,miss=miss}
    return s.serial
  end
  function D.finish(s,serial)
    if s.action and s.action.serial==serial then s.action.active=false;s.action.ended=true end
  end
  function D.impact(s,side,amount,source)
    local m=s.mons[side];if not m or m.fainted then return end
    -- HP tween follows hitfx for the same hit. Do not replay that impact.
    if source=='hp' and m.lastImpactSource=='blink' and (s.t or 0)-(m.lastImpactAt or -10)<.85 then return end
    if source=='hp' and amount and amount<=0 then return end
    m.lastImpactAt=s.t or 0;m.lastImpactSource=source;m.hit={t=0,force=math.min(1.6,.65+(amount or 5)/25)}
    if s.action then s.action.contacted=true end
    s.exchange=nil
  end
  function D.faint(s,side)
    local m=s.mons[side];if not m or m.fainted then return end
    m.fainted=true;m.faintTime=0;m.hit=nil;m.lift=0;m.specialPose=nil;m.motionVisible=nil;m.motionHidden=nil;m.burrowMarker=nil;s.exchange=nil;s.action=nil
  end
  function D.resetModel(s,i,m)
    s.mons[i]=m;s.exchange=nil;s.action=nil
  end
  local function towards(m,n,d)
    local l=math.max(.01,A.distance(m,n));return {x=n.x+(m.x-n.x)*d/l,y=n.y+(m.y-n.y)*d/l}
  end
  local function retreat(m,n,d,ar)
    local l=A.distance(m,n);if l<.01 then return nil end
    local dx,dy=(m.x-n.x)/l,(m.y-n.y)/l
    for _,k in ipairs({1,.65,.3}) do
      local p={x=m.x+dx*d*k,y=m.y+dy*d*k}
      if A.segment(m,p,function(x,y)return ar:inside(x,y)end) then return p end
    end
  end
  -- Presentation hooks are authoritative. HP==0 is only a safety fallback in
  -- command/terminal phases when no finishing move is being presented.
  function D.step(s,dt,phase,shown,setState,advance,freeStep)
    local rawSet=setState
    setState=function(m,state,restart)
      if m.hit and state~='get_hit' and state~='faint' then return end
      rawSet(m,state,restart)
    end
    local a,b=s.mons[1],s.mons[2];local ar=s.arena
    if not a or not b then return end
    local action=s.action
    if action then action.time=action.time+dt end
    local safeFaint=phase=='command' or phase=='awarding' or phase=='ending' or phase=='shift_prompt' or phase=='switching'
    local visible={true,true}
    for i,m in ipairs(s.mons) do
      local p=shown(i) or {};visible[i]=p.visible~=false
      m.nativeVisible=visible[i]
      local hp=tonumber(m.mon and m.mon.hp)
      if safeFaint and hp and hp<=0 and not m.fainted and (phase=='command' or p.displayHp==nil or p.displayHp<=0) then D.faint(s,i) end
      m.awaitFaint=not m.fainted and hp and hp<=0 and p.displayHp~=nil and p.displayHp<=0
      m.lift=0;m.pulse=0
    end
    action=s.action
    if a.fainted or b.fainted then
      s.exchange=nil;s.action=nil
      for _,m in ipairs(s.mons) do
        if m.fainted then
          m.faintTime=(m.faintTime or 0)+dt
          setState(m,'faint')
        else m.hit=nil;setState(m,'idle') end
      end
    elseif phase=='command' and visible[1] and visible[2] and not a.hit and not b.hit then
      s.action=nil
      if not ar:inside(b.x,b.y) then
        advance(b,ar.home[2],dt,45,true);setState(a,'idle');setState(b,'run')
      else freeStep(s,dt,setState,advance) end
    elseif action and (phase=='animating' or phase=='actions' or phase=='preturn' or phase=='residuals') then
      local atk,def=s.mons[action.side],s.mons[action.target] or s.mons[3-action.side];local t=action.time
      setState(def,'idle')
      local reach=ar.compact and math.max(5.2,ar.span*.30) or 9
      if action.active and not action.contacted and visible[action.side] then
        if action.motion and action.motion~='stationary' then setState(atk,'attack')
        elseif action.motion=='stationary' then setState(atk,action.kind=='heal' and 'happy' or action.kind=='guard' and 'angry' or 'attack')
        elseif action.kind=='contact' or action.kind=='dash' then
          local d=A.distance(atk,def)
          if t<.36 and d>reach+.6 and advance(atk,towards(atk,def,reach),dt,action.kind=='dash' and 125 or 86) then setState(atk,'run')
          else setState(atk,'attack') end
        elseif action.kind=='aerial' then
          -- Small visual hop only; never leave the collision-safe floor strip.
          atk.lift=math.sin(math.min(1,t/.75)*math.pi)*(ar.compact and 1.5 or 5)
          setState(atk,'attack')
        elseif action.kind=='heal' then setState(atk,t<.18 and 'idle' or 'happy')
        elseif action.kind=='guard' then setState(atk,'angry')
        elseif action.kind=='status' then setState(atk,t<.15 and 'angry' or 'attack')
        elseif action.kind=='beam' then setState(atk,t<.22 and 'angry' or 'attack')
        elseif action.kind=='ground' then setState(atk,'attack');atk.pulse=math.max(0,1-t/.36)*.5
        else setState(atk,t<.10 and 'angry' or 'attack') end
      else setState(atk,'idle') end
      if not action.motion and action.miss and action.active and t>.16 and t<.42 then
        if not action.dodge then action.dodge=retreat(def,atk,ar.compact and 2 or 5,ar) end
        if action.dodge and advance(def,action.dodge,dt,28) then setState(def,'run') end
      end
    elseif phase=='intro' or phase=='startfx' then
      for i,m in ipairs(s.mons) do if visible[i] and advance(m,ar.home[i],dt,35,true) then setState(m,'run') else setState(m,'idle') end end
    else s.exchange=nil;for _,m in ipairs(s.mons) do setState(m,'idle') end end
    -- Reactions override both idle and attack. A second hit can restart the
    -- reaction; hitstop is local to the visual pose, never the engine clock.
    for i,m in ipairs(s.mons) do
      if m.hit and not m.fainted and not (a.fainted or b.fainted) then
        local h=m.hit;h.t=h.t+dt
        if not h.started then h.started=true;setState(m,'get_hit',true);h.target=retreat(m,s.mons[3-i],(ar.compact and 2.5 or 6)*h.force,ar) else setState(m,'get_hit') end
        if h.t>.045 and h.t<.23 and h.target then advance(m,h.target,dt,ar.compact and 16 or 38) end
        m.pulse=math.max(0,1-h.t/.18)
        if h.t>=.38 then m.hit=nil end
      elseif a.fainted or b.fainted then m.hit=nil end
      if m.awaitFaint and not m.hit and not m.fainted then setState(m,'get_hit') end
    end
  end
  function D.drawInfo(m)
    -- Keep the defeat pose briefly even when the native 2D sprite has sunk.
    if m.fainted then
      local t=m.faintTime or 0
      if t>=.52 then return false,0,0 end
      return true,math.max(.12,1-math.max(0,t-.24)/.28),0
    end
    if m.motionHidden or (m.nativeVisible==false and not m.motionVisible) then return false,0,0 end
    return true,1,m.lift or 0
  end
  return D
end
