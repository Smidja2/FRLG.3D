-- Resolve the actual two map objects, not the two battle slots. FRLG pairs
-- (Twins, Crush Kin, Couples, etc.) can share ONE native trainer record.
local T={}
-- FRLG native trainer IDs (0.4.8 cartridge constants). Each rival encounter
-- has three parties, not three different map objects. Story actors can have
-- no object script at all (Pokemon Tower 2F is a map-triggered battle).
local story,groups={},{}
local function add(ids,gfx,model)
  local group=ids[1]
  for _,id in ipairs(ids) do story[id]={gfx=gfx,model=model};groups[id]=group end
end
for _,first in ipairs({326,329,332,426,429,432}) do add({first,first+1,first+2},72,'blue') end
add({435,436,437},72,'blue_champion')
add({438,439,440},72,'blue_champion')
add({739,740,741},72,'blue_champion')
add({348,349,350},87,'giovanni')
for _,v in ipairs({{410,735,77,'lorelei_compress_bottom_90_like_breathing'},{411,736,79,'bruno'},{412,737,75,'agatha_compress_bottom_90_like_breathing'},{413,738,74,'lance'}}) do add({v[1],v[2]},v[3],v[4]) end
for _,v in ipairs({{414,80,'brock'},{415,81,'misty'},{416,82,'surge'},{417,83,'erika'},{418,84,'koga'},{419,86,'blaine'},{420,85,'sabrina'}}) do add({v[1]},v[2],v[3]) end
local split={[31000]={owner='frlg_sevii_chronicles:ruby',model='brendan'},[31001]={owner='frlg_sevii_chronicles:sapphire',model='may'}}
function T.storyModel(id) local s=story[tonumber(id)] or split[tonumber(id)];return s and s.model end
local function gfx(e)
  local d=e.def or {};local raw=tonumber(e.graphicsId or e.graphics_id or e.gfxId or e.gfx_id)
  if raw and raw>=0 and raw<152 then return raw end
  return tonumber(e.resolvedGraphicsId or e.resolvedGfxId or d.graphicsId or d.graphics)
end
-- The first lab battle has exactly one native Blue actor. The starter
-- handoff may leave Oak or a ball selected in the script VM; don't use it
-- as the opponent before the battle state publishes the party ID.
function T.labRival(O,P)
  local found
  for _,lid in ipairs(O._order or {}) do
    local e=O.find(lid)
    if e and e~=P and not e.foreign and not e.foreignMap and e.visible~=false and not e.hidden and not e.invisible and type(e.px)=='number' and type(e.py)=='number' and gfx(e)==72 then
      if found and found~=e then return nil end
      found=e
    end
  end
  return found,found and tonumber(found.localId) or nil
end
local function num(v) local n=tonumber(v);return n and n>0 and n or nil end
local function dist(a,b) return (a.px-b.px)^2+(a.py-b.py)^2 end
local function key(e) return e and (e.scriptKey or (e.def and e.def.scriptKey)) end
function T.resolve(O,P,sight,space,rematch,opcodes,tidA,tidB,double)
  local ctx=space and space.vm and space.vm.ctx
  local selectedId=ctx and (ctx.selectedLocalId or (ctx.specialVars and ctx.specialVars[0x800F]))
  local selected=selectedId and O.find(selectedId)
  tidA,tidB=num(tidA),num(tidB)
  local custom=split[tidA]
  if custom and not double and selected and selected.runtime==true and selected.owner==custom.owner and not selected.foreign and not selected.foreignMap and type(selected.px)=='number' and type(selected.py)=='number' then
    return selected,tonumber(selected.localId),nil
  end
  local scripts=space and space.bundle and space.bundle.scripts or {}
  local byAny=rematch and rematch.byAny or {}
  local function same(a,b)
    a,b=num(a),num(b)
    return a and b and (a==b or (groups[a] and groups[a]==groups[b]) or (byAny[a] and byAny[a]==byAny[b]))
  end
  local function usable(e) return e and e~=P and not e.foreign and not e.foreignMap and type(e.px)=='number' and type(e.py)=='number' end
  local function active(e) return usable(e) and e.visible~=false and not e.hidden and not e.invisible end
  local function direct(e)
    if not sight or not sight.getTrainerId then return nil end
    -- The native lookup caches its first ID on the input; never mutate the actor.
    local copy={};for k,v in pairs(e) do copy[k]=v end
    local ok,id=pcall(sight.getTrainerId,copy);return ok and num(id) or nil
  end
  -- Some partner scripts call or jump to the shared encounter script. Limit
  -- the graph traversal to script control flow (never arbitrary text pointers).
  local function scripted(e,tid)
    if not tid then return false end
    local d=direct(e)
    if d and same(d,tid) then return true end -- other branches may use a different party ID
    local seen={};local remaining=32
    local function walk(k,depth)
      if type(k)=='table' then k=k.listKey end
      if type(k)=='number' then k=opcodes and opcodes.key(k) or string.format('g3:%08x',k) end
      if not k or seen[k] or depth>5 or remaining<=0 then return false end
      seen[k]=true;remaining=remaining-1
      local rows=scripts[k];if type(rows)~='table' then return false end
      for _,r in ipairs(rows) do
        if r.op=='trainerbattle' or r.op=='dotrainerbattle' then
          if same(r.trainer or r[1],tid) then return true end
        elseif r.op=='goto' or r.op=='call' or r.op=='goto_if' or r.op=='call_if' then
          local conditional=r.op=='goto_if' or r.op=='call_if'
          if walk(r.target or r[conditional and 2 or 1],depth+1) then return true end
        end
      end
      return false
    end
    return walk(key(e),0)
  end
  local function best(tid,exclude,anchor,preferSelected,visibleOnly)
    local found,score
    local function consider(e)
      if not usable(e) or e==exclude or (visibleOnly and not active(e)) then return end
      local spec=story[tid];local g=gfx(e)
      if spec and g and g<152 and g~=spec.gfx then return end
      if not scripted(e,tid) then return end
      local d=dist(e,anchor)+(active(e) and 0 or 10000000)
      if preferSelected and e==selected then d=d-100000000 end
      if not score or d<score then found,score=e,d end
    end
    consider(selected)
    for _,lid in ipairs(O._order or {}) do consider(O.find(lid)) end
    return found
  end
  local a=tidA and best(tidA,nil,P,true,false) or nil
  local function storyActor(tid,exclude)
    local spec=story[tid];if not spec then return nil end
    local candidates={};local seen={}
    for _,lid in ipairs(O._order or {}) do
      local e=O.find(lid)
      if active(e) and e~=exclude and gfx(e)==spec.gfx and not seen[e] then
        local d=direct(e)
        if not d or same(d,tid) then candidates[#candidates+1]=e;seen[e]=true end
      end
    end
    -- Only the unique live named actor, never a random nearby civilian.
    if #candidates==1 then return candidates[1] end
    if #candidates>1 then for _,e in ipairs(candidates) do if e==selected then return e end end end
  end
  if not a and tidA then a=storyActor(tidA) end
  if not a and usable(selected) then
    if not tidA or (not story[tidA] and not direct(selected) and sight and sight.isTrainerType and sight.isTrainerType(selected)) then a=selected end
  end
  local b
  if double then
    if tidB and not same(tidA,tidB) then
      b=best(tidB,a,a or P,false,false) or storyActor(tidB,a)
    elseif a then
      -- Shared-record double. Only recruit a real visible matching actor;
      -- never grab the nearest unrelated NPC or duplicate a solo trainer.
      local shared=tidA or direct(a)
      b=shared and best(shared,a,a,false,true) or nil
      -- Same script is sufficient when the native trainer ID was unavailable.
      if not b and not shared and key(a) then
        local score
        for _,lid in ipairs(O._order or {}) do
          local e=O.find(lid)
          if e~=a and active(e) and key(e)==key(a) then
            local d=dist(e,a);if not score or d<score then b,score=e,d end
          end
        end
      end
    end
  end
  return a,a and tonumber(a.localId) or nil,b
end
-- Render-only placement. Try a direct sweep, then a bounded walkable-tile
-- route; a participant must never remain blocked by its own original cell.
function T.place(A,ar,legal,a,b)
  local function pos(e) return e and {x=e.px+8,y=e.py+8} end
  local pa,pb=pos(a),pos(b)
  if not pb then return pa and (A.segment(pa,ar.right,legal) and ar.right or pa),nil end
  local function reachable(start)
    if not start then return function() return true end end
    local seen=nil
    local function tile(x,y) return math.floor(x/16),math.floor(y/16) end
    local function center(x,y) return {x=x*16+8,y=y*16+8} end
    local function id(x,y) return x..':'..y end
    local function flood()
      seen={};local sx,sy=tile(start.x,start.y);local q={};local first=1
      local function add(x,y,from)
        if seen[id(x,y)] or math.abs(x-sx)>12 or math.abs(y-sy)>12 then return end
        local p=center(x,y)
        if legal(p.x,p.y) and A.segment(from,p,legal) then seen[id(x,y)]=true;q[#q+1]={x=x,y=y,p=p} end
      end
      for dx=-1,1 do for dy=-1,1 do add(sx+dx,sy+dy,start) end end
      while first<=#q and first<=625 do
        local c=q[first];first=first+1
        add(c.x+1,c.y,c.p);add(c.x-1,c.y,c.p);add(c.x,c.y+1,c.p);add(c.x,c.y-1,c.p)
      end
    end
    return function(p)
      if A.segment(start,p,legal) then return true end
      if not seen then flood() end
      local x,y=tile(p.x,p.y)
      return seen[id(x,y)] and A.segment(center(x,y),p,legal) or false
    end
  end
  local reachA,reachB=reachable(pa),reachable(pb)
  local candidates={}
  for _,inset in ipairs({0,6,12,18,-6,-12,24}) do
    for _,side in ipairs({0,7,-7,14,-14,21,-21,28,-28}) do
      local p={x=ar.right.x-ar.dx*inset-ar.dy*side,y=ar.right.y-ar.dy*inset+ar.dx*side}
      local along=(p.x-ar.center.x)*ar.dx+(p.y-ar.center.y)*ar.dy
      if along>=math.max(4,ar.span*.18) and legal(p.x,p.y) and A.distance(p,ar.left)>=12 then
        local near=false
        for _,h in ipairs(ar.home or {}) do if A.distance(p,h)<(ar.compact and 5 or 8) then near=true;break end end
        if not near then candidates[#candidates+1]={p=p,score=math.abs(inset)*.9+math.abs(side)*.45} end
      end
    end
  end
  local ca,cb={},{}
  for _,c in ipairs(candidates) do
    if reachA(c.p) then ca[#ca+1]=c end
    if reachB(c.p) then cb[#cb+1]=c end
  end
  local bestA,bestB,score
  for _,x in ipairs(ca) do for _,y in ipairs(cb) do
    local sep=A.distance(x.p,y.p)
    if sep>=(ar.compact and 9 or 12) then
      local cost=x.score+y.score+math.abs(sep-14)*.35
      if not score or cost<score then bestA,bestB,score=x.p,y.p,cost end
    end
  end end
  if bestB then return pa and bestA or nil,bestB end
  -- Tight arena: keep an actor in place if it has no collision-safe station.
  -- Still relocate the other if possible; never overlap the two trainers.
  bestA=pa;bestB=pb
  for _,x in ipairs(ca) do if A.distance(x.p,pb)>=10 then bestA=x.p;break end end
  for _,y in ipairs(cb) do if not bestA or A.distance(y.p,bestA)>=10 then bestB=y.p;break end end
  return bestA,bestB
end
return T
