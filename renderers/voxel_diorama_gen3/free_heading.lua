-- FireRed Test40: 360-degree Red GLB heading, visual-only.
-- Test40's freeMovement() returns ACTUAL world-space dx/dy per tick.
-- The host sprite still uses four cardinal facings for gameplay and events.
-- Never change Player.facing, camera yaw, input, or engine movement here.
local Heading = {}
local current, lastTime = nil, nil
local pi = math.pi
local abs,atan,exp = math.abs,math.atan,math.exp
local atan2 = math.atan2
local function direction(dx,dy)
  -- The NPC mesh's existing yaw convention is:
  -- down=0, right=+pi/2, up=pi, left=-pi/2.
  -- atan2(dx,dy) gives EXACTLY that orientation for any travel angle.
  if atan2 then return atan2(dx,dy) end
  -- Lua runtimes without atan2: use one-argument atan with quadrants.
  if dy>0 then return atan(dx/dy) end
  if dy<0 then return atan(dx/dy)+(dx>=0 and pi or -pi) end
  if dx>0 then return pi/2 end
  if dx<0 then return -pi/2 end
  return nil
end
local function wrap(a) return (a+pi)%(2*pi)-pi end
function Heading.reset()
  current,lastTime=nil,nil
end
function Heading.sample(status,now)
  if type(status)~='table' or status.active~=true then
    Heading.reset()
    return nil -- native facing for scripts, Fly, cutscenes, original mode
  end
  now=tonumber(now) or 0
  local dx,dy=tonumber(status.dx) or 0,tonumber(status.dy) or 0
  -- Ignore numerical noise. When standing still, retain the last 3D
  -- orientation instead of snapping to a four-direction sprite heading.
  if dx*dx+dy*dy>0.0016 then
    local target=direction(tonumber(status.visualDX) or dx,tonumber(status.visualDY) or dy)
    if current==nil or lastTime==nil or now<=0 or lastTime<=0 then
      current=target
    else
      local dt=math.max(0,math.min(now-lastTime,0.15))
      -- Fast, shortest-arc turning (including +179 -> -179 degrees).
      -- Smooth ONLY the model; no movement acceleration or camera lag.
      local blend=1-exp(-dt*20)
      current=wrap(current+wrap(target-current)*blend)
    end
  end
  lastTime=now
  return current
end
return Heading
