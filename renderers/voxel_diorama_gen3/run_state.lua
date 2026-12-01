-- FireRed Test40: detect the existing authored Run animation, visual-only.
-- Test40's freeMovement() exposes ACTUAL world-space displacement per tick.
-- Normal walking moves 1 px/tick; sprinting moves 2 px/tick. This module
-- does not change movement speed, keyboard input, camera, or Player flags.
local RunState={}
local SPRINT_MIN_SQ=1.35*1.35
function RunState.isRunning(isPlayer,actor,freeWalk,isMoving)
  if not actor or not isMoving or actor.jumping==true
      or actor.biking==true or actor.surfing==true or actor.surf==true
      or actor.underwater==true or actor.fishing==true then
    return false
  end
  -- Keep native run events for NPCs and normal tile-based movement.
  if actor.running==true or actor.run==true then return true end
  -- FireRed's four-direction state is not authoritative for Test40 free walk.
  -- Only Red/Green's 3D visual can infer sprint from the exported vector.
  if isPlayer and type(freeWalk)=='table' and freeWalk.active==true then
    local dx=tonumber(freeWalk.dx) or 0
    local dy=tonumber(freeWalk.dy) or 0
    return dx*dx+dy*dy>SPRINT_MIN_SQ
  end
  return false
end
return RunState
