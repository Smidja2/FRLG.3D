-- Visual camera boom only. No player or collision-state mutations.
local B = {}
function B.update(s, target, requested, t)
  local b=s.boom or target
  local dt=math.max(0, math.min(0.1,t-(s.time or t)))
  s.time=t
  if target < b then
    b=target
    s.clearSince=nil
  elseif target > b+0.35 then
    -- Do not extend while the wall probe keeps alternating at its boundary.
    if not s.clearSince then s.clearSince=t end
    if t-s.clearSince>=0.18 then
      b=math.min(target,b+(target-b)*(1-math.exp(-dt*7)))
    end
  else
    s.clearSince=nil
  end
  -- A user zoom-in is immediate; collision clearance is never exceeded.
  b=math.min(b,target,requested)
  s.boom=b
  return b
end
return B
