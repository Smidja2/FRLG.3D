-- Stable collision-checked meeting sites, not formations spawned around player.
local M={}
function M.face(px,py,x,y)
 local dx,dy=x-px,y-py
 return math.abs(dx)>math.abs(dy) and (dx>0 and 3 or 2) or (dy>0 and 0 or 1)
end
function M.site(C,def,px,py,plan)
 local l=def and def.midLayout or {}
 local w,h=tonumber(l.trueWidth or l.width),tonumber(l.trueHeight or l.height)
 if not w or not h then
  w,h=0,0
  while w<512 and C.inBounds(w,py) do w=w+1 end
  while h<512 and C.inBounds(px,h) do h=h+1 end
 end
 if w<5 or h<5 or not C.inBounds(px,py) then return end
 -- Use a deterministic center-biased meeting point reachable on foot from the
 -- player's entry cell. No NPCs on warp cells or forced teleports.
 local q,head,seen={{px,py}},1,{};seen[py*1024+px]=true
 local best,score
 local cx,cy=math.floor(w/2),math.floor(h/2)
 while head<=#q and head<=16000 do
  local c=q[head];head=head+1;local x,y=c[1],c[2]
  local d=math.abs(x-cx)+math.abs(y-cy)
  if (not score or d<score) and (x~=px or y~=py) and not (C._warps and C._warps[y*1024+x]) then
   local spots=plan(x,y)
   if spots then
    local ok=true
    for _,s in ipairs(spots) do if s.x==px and s.y==py then ok=false end end
    if ok then best=spots;score=d;if d==0 then break end end
   end
  end
  for _,v in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
   local a,b=x+v[1],y+v[2];local k=b*1024+a
   if not seen[k] and C.inBounds(a,b) and C.isWalkable(a,b) and not (C._warps and C._warps[k]) then seen[k]=true;q[#q+1]={a,b} end
  end
 end
 return best
end
return M
