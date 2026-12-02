-- Render-only companion: follows a bounded history of legal player tiles.
-- Does not create solid objects, touch native collision, or control a battle.
local M={}
local function clean(s)return tostring(s or ''):upper():gsub('[^A-Z0-9]',''):gsub('^MAP','') end
local function outdoors(id,def)
 local g,n=tostring(id or ''):match('^(%d+)[:/,](%d+)$');g,n=tonumber(g),tonumber(n)
 if g then return (g==3 and ((n>=12 and n<=18) or (n>=45 and n<=49) or (n>=54 and n<=65))) or (g==1 and (n==97 or n==109 or n==121)) end
 return false
end
-- Only explicitly registered outdoor numeric maps; named-map fallback is
-- conservative (exact town or route, never interiors).
local names={ONEISLAND=true,TWOISLAND=true,THREEISLAND=true,FOURISLAND=true,FIVEISLAND=true,SIXISLAND=true,SEVENISLAND=true,ONEISLANDKINDLEROAD=true,ONEISLANDTREASUREBEACH=true,TWOISLANDCAPEBRINK=true,THREEISLANDBONDBRIDGE=true,THREEISLANDPORT=true,THREEISLANDBERRYFOREST=true,FIVEISLANDRESORTGORGEOUS=true,FIVEISLANDWATERLABYRINTH=true,FIVEISLANDMEADOW=true,FIVEISLANDMEMORIALPILLAR=true,SIXISLANDOUTCASTISLAND=true,SIXISLANDGREENPATH=true,SIXISLANDWATERPATH=true,SIXISLANDRUINVALLEY=true,SIXISLANDPATTERNBUSH=true,SEVENISLANDTRAINERTOWER=true,SEVENISLANDSEVAULTCANYONENTRANCE=true,SEVENISLANDSEVAULTCANYON=true,SEVENISLANDTANOBYRUINS=true,MTEMBEREXTERIOR=true}
local function isOutdoor(id,def)
 if tostring(id):match('^%d+[:/,]%d+$') then return outdoors(id,def) end
 return names[clean(def and (def.name or def.mapName) or id)] or names[clean(id)] or false
end
local function reset(s) s.path={};s.last=nil;s.walkers={};s.time=nil end
function M.new()local s={};reset(s);return s end
local function face(dx,dy,old)
 if math.abs(dx)+math.abs(dy)<.001 then return old or 'down' end
 if math.abs(dx)>math.abs(dy) then return dx>0 and 'right' or 'left' end
 return dy>0 and 'down' or 'up'
end
local function dist(a,b)return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
-- Tile centres make the route deterministic. On diagonal movement only
-- insert an intermediate cardinal tile if it is actually walkable.
local function append(s,x,y,legal)
 local prev=s.path[#s.path]
 if not legal(x,y) then reset(s);return end
 if prev and prev.x==x and prev.y==y then return end
 if prev then
  local dx,dy=x-prev.x,y-prev.y
  if math.abs(dx)>1 or math.abs(dy)>1 then reset(s)
  elseif dx~=0 and dy~=0 then
   if legal(x,prev.y) then s.path[#s.path+1]={x=x,y=prev.y}
   elseif legal(prev.x,y) then s.path[#s.path+1]={x=prev.x,y=y}
   else reset(s) end
  end
 end
 s.path[#s.path+1]={x=x,y=y}
 if #s.path>48 then reset(s);s.path[1]={x=x,y=y} end
end
local function walker(s,id,lag,dt,legal,player)
 local target=#s.path-lag;if target<1 then return nil end
 local w=s.walkers[id]
 if not w then local p=s.path[target];w={x=p.x,y=p.y,index=target,facing='down'};s.walkers[id]=w end
 local speed=math.max(3,math.min(7,(target-w.index)*1.5+3));local left=dt*speed;local moved=false
 while w.index<target and left>0 do
  local p=s.path[w.index+1];if not legal(p.x,p.y) then s.walkers[id]=nil;return nil end
  local d=dist(w,p)
  if d<.001 then w.index=w.index+1
  else local step=math.min(d,left);local dx,dy=p.x-w.x,p.y-w.y;w.facing=face(dx,dy,w.facing);w.x=w.x+dx*step/d;w.y=w.y+dy*step/d;left=left-step;moved=true;if step>=d-.0001 then w.index=w.index+1 end end
 end
 if not legal(math.floor(w.x+.5),math.floor(w.y+.5)) or dist(w,player)<1.15 or dist(w,player)>7 then s.walkers[id]=nil;return nil end
 return {x=w.x,y=w.y,facing=w.facing,moving=moved,running=moved and speed>=5}
end
function M.sample(s,env)
 if not env.allowed or not isOutdoor(env.map,env.def) or not env.x or not env.y then reset(s);s.map=nil;return end
 if s.map~=env.map or s.store~=env.store then reset(s);s.map=env.map;s.store=env.store end
 local dt=s.time and math.max(0,math.min(.08,env.now-s.time)) or 1/60;s.time=env.now
 append(s,env.x,env.y,env.legal)
 local a=walker(s,'human',2,dt,env.legal,env)
 local b=a and walker(s,'pokemon',4,dt,env.legal,env) or nil
 if a and b and dist(a,b)<1 then b=nil end
 -- Drop history all walkers have passed instead of forcing periodic resets.
 local first=math.max(0,#s.path-12)
 for _,w in pairs(s.walkers)do first=math.min(first,w.index-1)end
 if first>0 then for i=1,first do table.remove(s.path,1) end;for _,w in pairs(s.walkers)do w.index=w.index-first end end
 return a,b
end
M.isOutdoor=isOutdoor
return M
