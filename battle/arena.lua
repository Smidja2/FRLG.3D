-- Pixel coordinates in the active map. One bounded scan per encounter.
local A={}
local sqrt,abs=math.sqrt,math.abs
function A.distance(a,b) return sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
function A.point(x,y) return {x=x,y=y} end
function A.lerp(a,b,t) return {x=a.x+(b.x-a.x)*t,y=a.y+(b.y-a.y)*t} end
function A.segment(a,b,legal)
  local n=math.max(1,math.ceil(A.distance(a,b)/2))
  for i=0,n do local p=A.lerp(a,b,i/n); if not legal(p.x,p.y) then return false end end
  return true
end
local function decorate(best,legal)
  best.center=A.lerp(best.left,best.right,.5)
  best.span=A.distance(best.left,best.right)
  -- V23: spread both Pokemon out, with a quarter-span buffer to each trainer.
  local inset=.25
  best.home={A.lerp(best.left,best.right,inset),A.lerp(best.left,best.right,1-inset)}
  best.legal=legal
  -- Search only a local strip connected to the encounter line. Every motion
  -- is swept independently so corners and irregular terrain cannot be cut.
  function best:inside(x,y)
    local rx,ry=x-self.center.x,y-self.center.y
    local along=rx*self.dx+ry*self.dy
    local across=-rx*self.dy+ry*self.dx
    return abs(along)<=self.span*.37 and abs(across)<=math.min(32,self.span*.32) and self.legal(x,y)
  end
  return best
end
function A.plan(origin,legal,preferred,maxDist,allowCompact,accept)
  if not legal(origin.x,origin.y) then return nil end
  local best,score,compact,compactScore
  for i=0,15 do
    local angle=i*math.pi/8; local dx,dy=math.cos(angle),math.sin(angle)
    local function reach(sign)
      local last=0
      for d=2,maxDist or 88,2 do
        if not legal(origin.x+dx*d*sign,origin.y+dy*d*sign) then break end
        last=d
      end
      return last
    end
    local l,r=reach(-1),reach(1)
    local s=l+r+math.min(l,r)*.8+(preferred and (dx*preferred.x+dy*preferred.y)*10 or 0)
    local function candidate() return {left=A.point(origin.x-dx*l,origin.y-dy*l),right=A.point(origin.x+dx*r,origin.y+dy*r),dx=dx,dy=dy} end
    if l>=12 and r>=12 and l+r>=36 then
      if not score or s>score then local c=decorate(candidate(),legal);if not accept or accept(c) then score=s;best=c end end
    elseif allowCompact and l+r>=16 and l>=2 and r>=2 then
      if not compactScore or s>compactScore then local c=candidate();c.compact=true;decorate(c,legal);if not accept or accept(c) then compactScore=s;compact=c end end
    end
  end
  best=best or compact
  if not best then return nil end
  return best
end
-- Four distinct stations, on each side of the encounter axis. Try lateral
-- space first, then stagger along the axis in a narrow corridor.
function A.doubleHomes(ar)
  local base1,base2=ar.home[1],ar.home[2]
  local min=ar.compact and 5 or math.min(16,math.max(8,ar.span*.16))
  local function options(base,sign)
    local out={}
    for _,d in ipairs({14,12,10,8,6,5,4,3,2.5}) do
      for _,shift in ipairs({0,4,-4,8,-8}) do
        for _,ang in ipairs({0,math.pi/4,-math.pi/4,math.pi/2}) do
          local c={x=base.x+ar.dx*shift*sign,y=base.y+ar.dy*shift*sign}
          local dx=(-ar.dy*math.cos(ang)+ar.dx*math.sin(ang))*d
          local dy=(ar.dx*math.cos(ang)+ar.dy*math.sin(ang))*d
          local a,b={x=c.x+dx,y=c.y+dy},{x=c.x-dx,y=c.y-dy}
          if A.distance(a,b)>=min and ar:inside(a.x,a.y) and ar:inside(b.x,b.y)
             and A.segment(base,a,ar.legal) and A.segment(base,b,ar.legal) then out[#out+1]={a,b} end
        end
      end
    end
    return out
  end
  for _,l in ipairs(options(base1,-1)) do
    for _,r in ipairs(options(base2,1)) do
      if A.distance(l[1],r[1])>=min and A.distance(l[1],r[2])>=min and A.distance(l[2],r[1])>=min and A.distance(l[2],r[2])>=min then
        ar.home={l[1],r[1],l[2],r[2]}
        local second={x=ar.right.x-ar.dy*10,y=ar.right.y+ar.dx*10}
        ar.enemySecond=(ar.legal(second.x,second.y) and A.segment(ar.right,second,ar.legal)) and second or ar.right
        return true
      end
    end
  end
  return false
end
-- V23: spacious, balanced, local, wall-buffered formations. All coordinates are pixels.
-- A coarse connected search is followed by exact swept station checks.
function A.localPlan(origin,legal,terrain,preferred,enemy,enemyB,others,double,ground,lab)
  local function connected(start,limit)
    if not start then return function() return true end,{} end
    local seed=start
    if not legal(seed.x,seed.y) then
      seed={x=math.floor(start.x/16)*16+8,y=math.floor(start.y/16)*16+8}
      if not legal(seed.x,seed.y) then return function() return false end,{} end
    end
    local seen,q={},{}
    local function key(i,j) return i..':'..j end
    local function add(i,j,from)
      if seen[key(i,j)] or (i*i+j*j)*64>limit*limit then return end
      local p={x=seed.x+i*8,y=seed.y+j*8,i=i,j=j}
      if legal(p.x,p.y) and A.segment(from,p,legal) then seen[key(i,j)]=p;q[#q+1]=p end
    end
    add(0,0,seed)
    local k=1
    while k<=#q do local p=q[k];k=k+1
      add(p.i+1,p.j,p);add(p.i-1,p.j,p);add(p.i,p.j+1,p);add(p.i,p.j-1,p)
    end
    return function(p)
      if A.distance(start,p)<=limit and A.segment(seed,p,legal) then return true end
      if A.distance(start,p)>limit+8 then return false end
      local i,j=math.floor((p.x-seed.x)/8+.5),math.floor((p.y-seed.y)/8+.5)
      for u=-1,1 do for v=-1,1 do local n=seen[key(i+u,j+v)];if n and A.segment(n,p,legal) then return true end end end
      return false
    end,q
  end
  local function point(e) return e and {x=e.px+8,y=e.py+8} end
  local reachP,centers=connected(origin,88)
  local reachE=connected(point(enemy),112)
  local reachB=connected(point(enemyB),112)
  local function clear(p,r)
    if not legal(p.x,p.y) then return false end
    local z=ground and ground(p.x,p.y)
    for i=0,7 do
      local a=i*math.pi/4;local x,y=p.x+math.cos(a)*r,p.y+math.sin(a)*r
      if not terrain(x,y) then return false end
      -- Avoid abrupt height changes in the actual rendered floor as well.
      if z and math.abs((ground(x,y) or z)-z)>math.max(6,r*.65) then return false end
    end
    return true
  end
  local function zone(ar,p,pad)
    local x,y=p.x-ar.center.x,p.y-ar.center.y
    return abs(x*ar.dx+y*ar.dy)<=ar.span*.5+pad and abs(-x*ar.dy+y*ar.dx)<=math.min(32,ar.span*.32)+pad
  end
  local function outside(ar,enemyPos,enemyBPos)
    local moved,reserved={}, {ar.left,enemyPos or ar.right}
    if enemyBPos then reserved[#reserved+1]=enemyBPos end
    for _,e in ipairs(others) do if not zone(ar,point(e),10) then reserved[#reserved+1]=point(e) end end
    local function free(p,e)
      if zone(ar,p,12) or not clear(p,8) then return false end
      for _,v in ipairs(reserved) do if A.distance(p,v)<14 then return false end end
      return true
    end
    for _,e in ipairs(others) do
      local src=point(e)
      if zone(ar,src,10) then
        local dst
        for r=12,72,4 do
          for i=0,15 do local a=i*math.pi/8;local p={x=src.x+math.cos(a)*r,y=src.y+math.sin(a)*r}
            if free(p,e) and A.segment(src,p,legal) then dst=p;break end
          end
          if dst then break end
        end
        if not dst then return nil end
        reserved[#reserved+1]=dst;moved[#moved+1]={actor=e,pos=dst}
      end
    end
    return moved
  end
  -- Strong clearance first, then smaller safe formations for narrow routes.
  -- Do not fall back to an endpoint touching a blocked tile.
  for _,minimum in ipairs(lab and {80,64,56} or {64,44,36}) do
  for _,margin in ipairs(lab and {12,8} or {16,10,8}) do
    local candidates={}
    for _,c in ipairs(centers) do
      if A.distance(origin,c)<=(lab and 64 or 48) then
      for i=0,15 do
        local a=i*math.pi/8;local dx,dy=math.cos(a),math.sin(a)
        for _,span in ipairs({112,96,80,72,56,44,36,28,24}) do
          local l={x=c.x-dx*span/2,y=c.y-dy*span/2};local r={x=c.x+dx*span/2,y=c.y+dy*span/2}
          if span>=minimum and legal(l.x,l.y) and legal(r.x,r.y) then
            local score=span*.85-A.distance(origin,c)*(lab and .60 or 1.15)+(preferred and (dx*preferred.x+dy*preferred.y)*7 or 0)
            if lab then score=score+math.abs(dx)*8 end
            candidates[#candidates+1]={left=l,right=r,dx=dx,dy=dy,compact=span<64,score=score,clearance=margin}
          end
        end
      end
      end
    end
    table.sort(candidates,function(a,b) return a.score>b.score end)
    for _,raw in ipairs(candidates) do
      local ar=decorate(raw,legal)
      local labFeetOK=true
      if lab then
        -- Trainer meshes use native feet at tile centre +4 Y; reserve a
        -- real buffer measured from those feet, not just the tile centres.
        local lf={x=ar.left.x,y=ar.left.y+4}
        local rf={x=ar.right.x,y=ar.right.y+4}
        ar.home={A.lerp(ar.left,ar.right,.30),A.lerp(ar.left,ar.right,.70)}
        ar.compact=false
        local function projection(p) return (p.x-ar.center.x)*ar.dx+(p.y-ar.center.y)*ar.dy end
        local lo,hi=projection(lf)+12,projection(rf)-12
        function ar:inside(x,y)
          local along=projection({x=x,y=y})
          local across=-(x-self.center.x)*self.dy+(y-self.center.y)*self.dx
          return along>=lo and along<=hi and abs(across)<=math.min(18,self.span*.25) and self.legal(x,y)
        end
        labFeetOK=clear(lf,8) and clear(rf,8) and ar:inside(ar.home[1].x,ar.home[1].y) and ar:inside(ar.home[2].x,ar.home[2].y)
          and A.distance(lf,ar.home[1])>=12 and A.distance(rf,ar.home[2])>=12
          and A.distance(ar.home[1],ar.home[2])>=20
      end
      if labFeetOK and clear(ar.left,margin) and clear(ar.right,margin) and clear(ar.home[1],6) and clear(ar.home[2],6) and A.segment(ar.left,ar.right,legal) and reachP(ar.left) and reachE(ar.right) and (not double or A.doubleHomes(ar)) then
        local ep,bp=ar.right,nil
        if enemyB then
          for _,side in ipairs({12,-12,16,-16,20,-20}) do
            local q={x=ep.x-ar.dy*side,y=ep.y+ar.dx*side}
            if clear(q,margin) and reachB(q) then bp=q;break end
          end
        end
        if not enemyB or bp then
          local moved=outside(ar,ep,bp)
          if moved then return ar,enemy and ep or nil,bp,moved end
        end
      end
    end
  end
  end
end
return A
