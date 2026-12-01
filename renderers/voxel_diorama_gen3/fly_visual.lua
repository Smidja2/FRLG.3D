-- FireRed visual-only Fly ownership. Native effects own timing, warps and input.
local M={}
local function on(v) return v~=nil and v~=false and v~=0 end
function M.effect(FE)
  local last
  for _,a in ipairs(FE and FE._anims or {}) do
    if type(a)=='table' and (a.kind=='fly_out' or a.kind=='fly_in') then
      last=a
    end
  end
  return last -- newest effect owns the frame, even if its bird is hidden
end
function M.sample(state,e,playerVisible,ride,now)
  now=now or 0
  if not e then
    -- A departure effect can be removed a frame before the fade/warp.
    -- Hold the already-boarded state briefly rather than resurrect the
    -- ground model; bounded recovery if the native move was cancelled.
    if state.effect and state.effect.kind=='fly_out' and state.boarded
        and now-(state.lastSeen or now)<0.65 then
      return state,{foot=false,mount=false,rider=false}
    end
    return {},{foot=playerVisible and not on(ride),mount=false,rider=false}
  end
  if state.effect~=e then state={effect=e,boarded=false,landed=false} end
  state.lastSeen=now
  local bird=type(e.bird)=='table' and not e.bird.invisible and e.bird or nil
  local riding=on(ride)
  if e.kind=='fly_out' then
    -- Once boarded, never resurrect an on-foot avatar at the origin.
    -- A hidden player with a live bird is the native ride on older engines.
    if riding or (bird and not playerVisible) then state.boarded=true end
    return state,{foot=playerVisible and not state.boarded,
      mount=bird~=nil,rider=bird~=nil and state.boarded,bird=bird}
  end
  -- On arrival the native player is hidden/riding until dismount. Once
  -- visible again, keep it on the destination floor while the bird exits.
  if riding or not playerVisible then state.boarded=true end
  if playerVisible and not riding then
    if state.boarded or not bird then state.landed=true end
  end
  return state,{foot=playerVisible and (state.landed or not state.boarded) and not riding,
    mount=bird~=nil,rider=bird~=nil and not state.landed and (riding or not playerVisible),bird=bird}
end
return M
