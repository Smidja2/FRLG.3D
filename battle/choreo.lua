-- Cosmetic combat only. Private PRNG, no native battle RNG or HP changes.
return function(A)
  local Q={}
  local function rnd(s)
    s.rng=((s.rng or 1973)*48271)%2147483647
    return s.rng/2147483647
  end
  local function unit(a,b,ar)
    local d=A.distance(a,b)
    if d<.01 then return ar.dx,ar.dy,d end
    return (b.x-a.x)/d,(b.y-a.y)/d,d
  end
  local function point(m,x,y,d) return {x=m.x+x*d,y=m.y+y*d} end
  local function destination(ar,m,other,x,y,dist,minimum)
    for _,k in ipairs({1,.75,.5,.25}) do
      local p=point(m,x,y,dist*k)
      if A.distance(p,other)>=minimum and A.segment(m,p,function(u,v) return ar:inside(u,v) end) then return p end
    end
  end
  local function sideStep(s,m,other,dist,retreat)
    local ar=s.arena;local dx,dy=unit(m,other,ar)
    local sign=rnd(s)<.5 and -1 or 1
    local min=ar.compact and 5 or 8
    for _,n in ipairs({sign,-sign}) do
      local x,y=-dy*n,dx*n
      if retreat then x,y=x*.75-dx*.66,y*.75-dy*.66 end
      local p=destination(ar,m,other,x,y,dist,min)
      if p then return p end
    end
    if retreat then return destination(ar,m,other,-dx,-dy,dist,min) end
  end
  local function enter(c,stage,duration)
    c.stage=stage;c.t=0;c.duration=duration;c.target=nil;c.reacted=false;c.planned=nil;c.contact=false
  end
  function Q.step(s,dt,setState,advance)
    local ar=s.arena;local a,b=s.mons[1],s.mons[2]
    local compact=ar.compact
    local reach=compact and math.max(6,math.min(8,ar.span*.30)) or 11
    local min=compact and 5 or 8
    local travel=compact and math.min(5,ar.span*.20) or 13
    local c=s.exchange
    if not c then
      c={attacker=rnd(s)<.5 and 1 or 2,combo=0};s.exchange=c
      enter(c,'approach',.55+rnd(s)*.50)
    end
    local atk,def=s.mons[c.attacker],s.mons[3-c.attacker]
    local dx,dy,d=unit(atk,def,ar)
    c.t=c.t+dt
    local function moving(m,p,speed,otherwise)
      if p and advance(m,p,dt,speed) then setState(m,'run');return true end
      setState(m,otherwise or 'angry');return false
    end
    if c.stage=='approach' then
      setState(def,'angry')
      if d<=reach+1.2 then enter(c,'windup',.12+rnd(s)*.16);setState(atk,'angry')
      else
        local p=point(def,-dx,-dy,reach-.35)
        if not moving(atk,p,compact and 29 or 50) then
          if not c.target then c.target=sideStep(s,atk,def,travel,false) end
          moving(atk,c.target,compact and 20 or 33)
        end
        if c.t>=c.duration then
          if A.distance(atk,def)<=reach+1.2 then enter(c,'windup',.15) else enter(c,'reposition',.35+rnd(s)*.25) end
        end
      end
    elseif c.stage=='windup' then
      setState(atk,'angry');setState(def,'idle')
      if c.t>=c.duration then
        enter(c,'strike',.30+rnd(s)*.14)
        c.outcome=rnd(s)<.34 and 'dodge' or (rnd(s)<.20 and 'guard' or 'hit')
        if c.outcome=='dodge' then
          c.target=sideStep(s,def,atk,travel,true)
          if not c.target then c.outcome='guard' end
        elseif c.outcome=='hit' then c.target=destination(ar,def,atk,dx,dy,travel*.65,min) end
        setState(atk,'attack')
      end
    elseif c.stage=='strike' then
      setState(atk,'attack')
      if c.t<.10 then
        setState(def,'idle')
        if d>min+.45 then local p=point(def,-dx,-dy,min+.35);advance(atk,p,dt,compact and 15 or 34) end
      elseif c.outcome=='dodge' then moving(def,c.target,compact and 27 or 49,'angry')
      elseif c.outcome=='hit' then
        if not c.reacted then
          c.reacted=true;c.contact=A.distance(atk,def)<=reach+2
        end
        if c.contact then setState(def,'get_hit');if c.target then advance(def,c.target,dt,compact and 14 or 25) end
        else setState(def,'angry') end
      else setState(def,'angry') end
      if c.t>=c.duration then
        c.combo=(c.combo or 0)+1
        local chain=c.outcome=='hit' and c.combo<3 and rnd(s)<.47
        if chain then
          enter(c,'approach',.28+rnd(s)*.22)
        else
          c.combo=0
          local counter=c.outcome~='hit' or rnd(s)<.68
          if counter then c.attacker=3-c.attacker end
          if c.outcome=='dodge' and rnd(s)<.72 then enter(c,'approach',.45+rnd(s)*.4)
          else enter(c,'reposition',.22+rnd(s)*.45) end
        end
      end
    elseif c.stage=='reposition' then
      -- Give each pair breathing room between exchanges. Real move timing is untouched.
      local targetA,targetD=atk.home,def.home
      if not compact and targetA and targetD and A.distance(atk,def)<math.min(34,ar.span*.38) then
        c.resetSpacing=true
      end
      if c.resetSpacing and not compact and targetA and targetD then
        if not c.planned then c.duration=math.max(c.duration,.65);c.planned=true end
        moving(atk,targetA,48,'idle');moving(def,targetD,48,'idle')
      else
        setState(def,'idle')
        if not c.planned then c.target=sideStep(s,atk,def,travel*.7,true);c.planned=true end
        moving(atk,c.target,compact and 17 or 27,'idle')
      end
      if c.t>=c.duration then c.planned=nil;c.resetSpacing=nil;enter(c,'approach',.55+rnd(s)*.65) end
    end
  end
  return Q
end
