-- Four-slot visual director. Native battle engine remains authoritative.
return function(A,D,Q)
  local M={}
  local function live(m) return m and not m.fainted and m.nativeVisible~=false end
  function M.opponent(s,i)
    local a=s.action
    if a and a.side==i and a.target~=i and live(s.mons[a.target]) then return s.mons[a.target] end
    local partner=s.cosmeticOpponents and s.cosmeticOpponents[i]
    if partner and live(s.mons[partner]) then return s.mons[partner] end
    local m=s.mons[i];local best,dist
    for k,n in pairs(s.mons) do
      if k%2~=i%2 and live(n) then local d=A.distance(m,n);if not dist or d<dist then best,dist=n,d end end
    end
    return best
  end
  function M.begin(s,i,target,move,miss)
    if not i or not s.mons[i] then return nil end
    local t=target and s.mons[target] or M.opponent(s,i)
    if not target then for k,m in pairs(s.mons) do if m==t then target=k;break end end end
    s.serial=(s.serial or 0)+1;s.action={serial=s.serial,side=i,target=target or i,kind=D.classify(move),time=0,active=true,miss=miss}
    return s.serial
  end
  function M.step(s,dt,phase,shown,setState,advance,cursor,choreo)
    local action=s.action;local ar=s.arena
    if action then action.time=action.time+dt end
    local safe=phase=='command' or phase=='awarding' or phase=='ending' or phase=='shift_prompt' or phase=='switching'
    if phase=='command' then s.action=nil;action=nil end
    for i=1,4 do local m=s.mons[i];if m then
      local p=shown(i) or {};m.nativeVisible=p.visible~=false;m.lift=0;m.pulse=0
      local hp=tonumber(m.mon and m.mon.hp)
      if safe and hp and hp<=0 and not m.fainted and (phase=='command' or not p.displayHp or p.displayHp<=0) then
        -- Do not cancel another living battler's action when a partner faints.
        m.fainted=true;m.faintTime=0;m.hit=nil
      end
      if m.fainted then m.faintTime=(m.faintTime or 0)+dt;setState(m,'faint')
      elseif m.hit then
        local h=m.hit;h.t=h.t+dt
        if not h.started then h.started=true;setState(m,'get_hit',true) else setState(m,'get_hit') end
        m.pulse=math.max(0,1-h.t/.24)
        if h.t>=.38 then m.hit=nil end
      elseif action and action.active and action.side==i and live(m) then
        local n=s.mons[action.target];local t=action.time
        if action.motion and action.motion~='stationary' then setState(m,'attack')
        elseif action.motion=='stationary' then setState(m,action.kind=='heal' and 'happy' or action.kind=='guard' and 'angry' or 'attack')
        elseif (action.kind=='contact' or action.kind=='dash') and live(n) and n~=m and not action.contacted then
          local d=A.distance(m,n);local reach=ar.compact and 5 or 8
          local goal=A.lerp(m,n,math.max(0,1-reach/math.max(.01,d)))
          if t<.35 and d>reach+.5 and advance(m,goal,dt,action.kind=='dash' and 105 or 75) then setState(m,'run') else setState(m,'attack') end
        elseif action.kind=='aerial' then m.lift=math.sin(math.min(1,t/.75)*math.pi)*(ar.compact and 1.5 or 4);setState(m,'attack')
        elseif action.kind=='heal' then setState(m,'happy')
        elseif action.kind=='guard' then setState(m,'angry')
        else setState(m,'attack') end
      elseif phase=='command' and choreo and live(m) then
        -- The pair director owns the pose; do not restart idle before every strike.
      else setState(m,'idle') end
    end end
    -- Independent exchanges for 1v2 and 3v4 (native slots 0v1, 2v3).
    -- If a partner faints, pair remaining opponents without animating a mon twice.
    if phase=='command' and choreo then
      s.doubleExchanges=s.doubleExchanges or {}
      local used={}
      s.cosmeticOpponents={}
      local pairsToRun={}
      local function ready(i) return live(s.mons[i]) and not s.mons[i].hit and not s.mons[i].specialPose and not s.mons[i].dodgeActive and not used[i] end
      local function add(i,j)
        if ready(i) and ready(j) then used[i]=true;used[j]=true;pairsToRun[#pairsToRun+1]={i,j} end
      end
      add(1,2);add(3,4);add(1,4);add(3,2)
      local keep={}
      for _,pair in ipairs(pairsToRun) do
        local i,j=pair[1],pair[2];local key=i..':'..j
        local a,b=s.mons[i],s.mons[j]
        local sub=s.doubleExchanges[key]
        if not sub or sub.mons[1]~=a or sub.mons[2]~=b then
          sub={arena=ar,mons={a,b},rng=((s.rng or 1973)+i*97+j*31)%2147483646+1}
          s.doubleExchanges[key]=sub
        end
        keep[key]=true
        s.cosmeticOpponents[i]=j;s.cosmeticOpponents[j]=i
        Q.step(sub,dt,setState,advance)
      end
      for i=1,4 do local m=s.mons[i];if live(m) and not used[i] and not m.hit then setState(m,'idle') end end
      for key in pairs(s.doubleExchanges) do if not keep[key] then s.doubleExchanges[key]=nil end end
    else s.doubleExchanges=nil;s.cosmeticOpponents=nil end
  end
  function M.impact(s,i,amount,source)
    local a=s.action;local previous=a and a.contacted
    D.impact(s,i,amount,source)
    -- Spread/secondary effects should not stop a dash toward a different target.
    if a and a.target~=i then a.contacted=previous end
  end
  function M.faint(s,i)
    local m=s.mons[i];if m and not m.fainted then m.fainted=true;m.faintTime=0;m.hit=nil;m.lift=0;m.specialPose=nil;m.motionVisible=nil;m.motionHidden=nil;m.burrowMarker=nil end
    if s.action and s.action.side==i then s.action=nil end
  end
  return M
end
