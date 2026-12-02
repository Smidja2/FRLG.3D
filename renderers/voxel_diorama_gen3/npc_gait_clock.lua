-- Visual-only NPC gait retiming. Keep a monotonic, per-actor clip phase
-- instead of multiplying the global clock on walk/run transitions.
local M={}
local clocks={}
local WALK_RATE,RUN_RATE=1.7,1.25
local function duration(rows,clip)
  for _,v in ipairs(rows or {}) do
    if v.name==clip and type(v.duration)=='number' and v.duration>0 then return v.duration end
  end
end
function M.reset() clocks={} end
function M.sample(a,clip,meta,fallback)
  local id=a.id
  local key=a.key or ''
  if not a.moving or a.pose or a.flying or key:find('cycling',1,true)
      or key:find('surf',1,true) or key:find('fishing',1,true)
      or key:find('pokemon_',1,true) or key:find('ranch_',1,true)
      or key=='snorlax' or not meta then
    clocks[id]=nil
    return fallback
  end
  local run=duration(meta.run,clip)
  local len=run or duration(meta.walk,clip)
  if not len then clocks[id]=nil;return fallback end
  local now=tonumber(a.t) or 0
  local rate=run and RUN_RATE or WALK_RATE
  local s=clocks[id]
  -- Old or discontinuous samples (map transition, off-screen actor, etc.)
  -- must never cause a large animation jump or a stale run state.
  if not s or s.key~=key or now<s.now or now-s.now>.25 then
    s={key=key,now=now,phase=0};clocks[id]=s
  else
    s.phase=(s.phase+(now-s.now)*rate/len)%1
    s.now=now
  end
  -- Use authored phase when transitioning walk/run, with 30Hz clip sampling.
  return math.floor(s.phase*len*30)/30
end
return M
