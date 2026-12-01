-- Non-blocking battle cinematics. Native phases, visibility, cries, UI,
-- input and completion callbacks remain authoritative. Coordinates are pixels.
local C={}
local function clamp(t) return math.max(0,math.min(1,t)) end
local function smooth(t) t=clamp(t);return t*t*(3-2*t) end
local function lerp(a,b,t) return a+(b-a)*t end
local function intro(p) return p=='intro' or p=='startfx' end
local function snapshot(s) local c=s.camera;return {yaw=c.yaw,pitch=c.pitch,zoom=c.zoom,span=c.span} end
function C.skip(s)
 if s then s.cinematicSkipped=true;s.cinematic=nil end
end
function C.step(s,dt,phase,enabled)
 if not enabled then C.skip(s);return end
 if not intro(phase) then
  if s.cinematic or phase=='command' or phase=='actions' or phase=='animating' or phase=='switching' or phase=='ending' then s.introFinished=true end
  s.cinematic=nil;return
 end
 if s.cinematicSkipped or s.introFinished then s.cinematic=nil;return end
 if not s.hasDrawn then return end
 local c=s.cinematic
 if not c then c={t=0,base=snapshot(s)};s.cinematic=c end
 -- Yield immediately if the player has started orbiting or zooming.
 for _,k in ipairs({'yaw','pitch','zoom'}) do if s.camera[k]~=c.base[k] then C.skip(s);return end end
 c.t=math.min(3,c.t+math.max(0,dt or 0))
 if c.t>=3 then C.skip(s) end
end
function C.camera(s,phase,enabled)
 if not enabled or not intro(phase) or s.cinematicSkipped or s.introFinished then return s.camera end
 local c=s.cinematic
 if not c then c={t=0,base=snapshot(s)};s.cinematic=c end
 local b=c.base;local t=c.t;local wide=s.arena.compact and 1.12 or (s.double and 1.22 or 1.28)
 local angle=s.wild and 32 or 55
 local sweep=smooth(t/2.65);local blend=smooth((t-1.65)/1.35)
 return {yaw=b.yaw+angle*(1-sweep),pitch=lerp(lerp(47,30,sweep),b.pitch,blend),zoom=lerp(lerp(b.zoom*wide,b.zoom*.92,sweep),b.zoom,blend),span=b.span}
end
-- Native ending is the only eligible victory phase. Do not celebrate during
-- per-Pokemon EXP awards or the switch prompt. Require visible living player
-- and every occupied opposing slot to be defeated; never force a recall.
function C.victory(s,dt,phase,st,enabled,setState,shown)
 if not enabled or phase~='ending' or not st then return end
 local enemy=false;local alive=false
 for i=1,(s.double and 4 or 2) do
  local m=s.mons[i]
  if i%2==0 then
   local b=i==2 and st.enemy or (st.battlers and st.battlers[i-1])
   if b and b.mon and not (st.absent and st.absent[i-1]) then
    enemy=true;if not m or not m.fainted or (tonumber(m.faintTime) or 0)<.52 then return end
   elseif m then enemy=true;if not m.fainted then return end end
  elseif m and not m.fainted and (tonumber(m.mon and m.mon.hp) or 0)>0 then alive=true end
 end
 if not enemy or not alive then return end
 if not s.victory then s.victory={t=0} end
 local v=s.victory;v.t=v.t+math.max(0,dt or 0)
 if v.t>1.1 then return end
 for i,m in pairs(s.mons) do
  local p=shown(i) or {}
  if i%2==1 and not m.fainted and p.visible~=false and (tonumber(m.mon and m.mon.hp) or 0)>0 then
   -- Existing director requests idle each frame. Avoid restarting the Happy
   -- clip by applying this through the main pose guard as well.
   setState(m,'happy')
  end
 end
end
function C.celebrating(s,m,phase)
 if phase~='ending' or not s.victory or s.victory.t>=1.1 or m.fainted then return false end
 for i,v in pairs(s.mons) do if v==m then return i%2==1 end end
 return false
end
return C
