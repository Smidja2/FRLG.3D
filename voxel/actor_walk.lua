-- Test33: an independent actor controller with one authoritative update.
-- Unlike Tests 28-31, no movement happens in input.step or Field.update.
-- Gen3 Field.update calls Player.update once each field tick. This mod
-- replaces that SINGLE method with a continuous controller when enabled.
-- Native Player.update remains available for scripts and original mode.
return function(use)
  local Engine=use("engine")
  local Controller=use("actor_controller")
  local Region=use("region")
  local OutdoorWarps=use("outdoor_warps")
  local Gates=use("gate_warps")
  local NativeWarpIndex=use("native_warp_index")
  local Sevii=use("sevii_region")
  local Signs=use("signposts")
  local Interaction=use("native_interaction_index")
  local Landmarks=use("landmarks")
  local Walk={installed=false,active=false,reason="WAITING FOR PLAYER",ticks=0,cells=0,
    h=0,v=0,dx=0,dy=0,x=0,y=0}
  local keys={}
  local P,C,F,RT,original,driver,modRef,bridgeRef
  local pos,lastX,lastY,lastMap
  local blockedSpecialTick=-100
  local seamHold
  local function get(name)
    local path="src.core.game3."..name
    local result=Engine.get(path)
    if result then return result end
    local ok,late=pcall(require,path)
    return ok and type(late)=="table" and late or nil
  end
  local function physical(k)
    if love and love.keyboard and love.keyboard.isDown then
      local ok,value=pcall(love.keyboard.isDown,k)
      if ok and type(value)=="boolean" then return value end
    end
    -- Mod key hooks are an independent source when the host captures keys.
    return keys[k]==true
  end
  function Walk.keyEvent(k,pressed)
    if type(k)=="string" then keys[k]=pressed==true end
  end
  function Walk.clearKeys()
    for k in pairs(keys) do keys[k]=nil end
  end
  local function enabled()
    if not modRef or not bridgeRef then return false end
    if bridgeRef.nativeControlsNow() or not bridgeRef.controlsReady() then return false end
    return bridgeRef.level()>0
  end
  function Walk.shouldCapture() return enabled() and F and F.running and not F.locked end
  local function cyclingFree()
    if not (P and P.biking and F and F.running and not F.locked and not F._holdInput and enabled()) then return false end
    if P._scriptedStep or P.jumping or P.action or P.dismounting or P.fishing or P.spinning then return false end
    local M=get("map")
    local def=M and M.currentDef and M.currentDef()
    return def and Region.nameForLayout(def.midLayout)=="Route17"
  end
  local nativeForced,forcedWrapper
  local function installCyclingGuard()
    if type(F.forcedMovementPending)~="function" or F.forcedMovementPending==forcedWrapper then return end
    nativeForced=F.forcedMovementPending
    forcedWrapper=function(...)
      if cyclingFree() then return false end
      return nativeForced(...)
    end
    F.forcedMovementPending=forcedWrapper
  end

  local function busy()
    if not F or not F.running or F.locked or F._holdInput
        or (F.forcedMovementPending and F.forcedMovementPending()) then return true end
    if P.moving or P.jumping or P.action or P.fishing or P._scriptedStep
       or P.boulderPush or (P.fieldMoveAnim or 0)>0 or P.spinning
       or P.surfHopping or P.dismounting then return true end
    -- P.biking is the persistent mounted-bike mode, not a one-frame
    -- interaction. Blocking it here makes the free controller surrender
    -- movement every tick for as long as the player is riding.
    local warp=get("warp")
    if warp and warp.isBusy and warp.isBusy() then return true end
    local fade=Engine.get("src.ui.game3.fade")
    if fade and fade.lockInput then return true end
    if RT and RT.uiBusy and RT.uiBusy() then return true end
    local events=get("step_events")
    if events and events.busy and events.busy() then return true end
    local space=get("scripting.space")
    if space and (space._pendingOnFrame or
      (space.vm and space.vm.isRunning and space.vm:isRunning())) then return true end
    return false
  end
  local function adopt()
    pos=Controller.new(P.px+8,P.py+8)
    lastX,lastY=P.px,P.py
  end
  local function drop(snap)
    if snap and pos and P and not P.moving then
      P.px,P.py=P.cellX*16,P.cellY*16
      P.targetX,P.targetY=P.cellX,P.cellY
      P.running=false
      P.animPaused=true
    end
    pos,lastX,lastY=nil,nil,nil
    Walk.active=false
  end
  local function direction(dx,dy)
    if math.abs(dx)>math.abs(dy) then return dx>=0 and "right" or "left" end
    return dy>=0 and "down" or "up"
  end
  -- Only a real connected-map edge qualifies; never adjust a door, ledge,
  -- scripted movement or teleport. The native step retains collision authority.
  local function connectedTarget(cx,cy)
    local M=get("map")
    if not M then return nil end
    local def=M.currentDef and M.currentDef()
    local L=def and def.midLayout
    local w,h=L and (L.trueWidth or L.width),L and (L.trueHeight or L.height)
    if not (w and h) or (cx>=0 and cy>=0 and cx<w and cy<h) then return nil end
    for _,e in ipairs(M.world or {}) do
      local l=e.def and e.def.midLayout
      local ew,eh=l and (l.trueWidth or l.width),l and (l.trueHeight or l.height)
      local x,y=cx-(e.ox or 0),cy-(e.oy or 0)
      if tostring(e.id)~=tostring(M.current) and ew and eh and x>=0 and y>=0 and x<ew and y<eh then
        return e,x,y
      end
    end
  end
  local function holdNativeSeam()
    local h=seamHold
    if not h then return end
    local M=get("map")
    if not M or F.locked then seamHold=nil;return end
    local current=tostring(M.current)
    if current==h.map then
      if not P.moving then seamHold=nil;return end
      -- Native interpolation starts at the cell centre. Remap its remaining
      -- travel onto the actual continuous approach, rather than clamping
      -- the first half of the native step (which produces a visible pause).
      if h.dir=="right" or h.dir=="left" then
        local t=math.max(0,math.min(1,(P.px-h.baseX)/h.stepX))
        P.px=h.x+(h.baseX+h.stepX-h.x)*t
        P.py=h.y
      else
        local t=math.max(0,math.min(1,(P.py-h.baseY)/h.stepY))
        P.py=h.y+(h.baseY+h.stepY-h.y)*t
        P.px=h.x
      end
    elseif current==h.dest then
      -- Keep the lateral fractional coordinate when the native engine
      -- rebases the player into the destination map's local coordinates.
      if P.cellX==h.nx and P.cellY==h.ny and not P.moving then
        if h.stepX~=0 then P.py=h.y-h.oy*16 else P.px=h.x-h.ox*16 end
        lastX,lastY=P.px,P.py
      end
      seamHold=nil
    else seamHold=nil end
  end
  local function arrival(game,cx,cy)
    if cx==P.cellX and cy==P.cellY then return false end
    local session=RT and RT.getSession and RT.getSession()
    local mapBefore=session and session.map
    local keepX,keepY=pos.x-8,pos.y-8
    local connection,nx,ny=connectedTarget(cx,cy)
    local frames,animPending=P.stepFrames,P.animPending
    P.prevCellX,P.prevCellY=P.cellX,P.cellY
    P.targetX,P.targetY=cx,cy
    P.stepSerial=(P.stepSerial or 0)+1
    P.moving=true
    P.progress=0
    P.stepFrames=1
    P.animPending=false
    -- Calls Gen3's REAL finishStep, with all encounters, warps, scripts.
    P.tick(game)
    Walk.cells=Walk.cells+1
    if not P.moving then
      P.stepFrames=frames
      P.animPending=animPending
    end
    local after=RT and RT.getSession and RT.getSession()
    local warp=get("warp")
    if connection and after and after.map~=mapBefore and not P.moving and not P._scriptedStep
       and not (warp and warp.isBusy and warp.isBusy()) and not F.locked and F.running
       and P.cellX==nx and P.cellY==ny then
      P.px=keepX-(connection.ox or 0)*16
      P.py=keepY-(connection.oy or 0)*16
      lastMap=after.map
      drop(false)
      return true
    end
    if (after and after.map~=mapBefore) or P.moving or P._scriptedStep
       or (warp and warp.isBusy and warp.isBusy()) or F.locked or not F.running then
      drop(false)
      return true
    end
    P.px,P.py=keepX,keepY
    lastX,lastY=keepX,keepY
    return false
  end
  local function special(game,dir,seam)
    local ox,oy=P.px,P.py
    local bx,by=P.cellX*16,P.cellY*16
    local sx=(dir=="right" and 16 or dir=="left" and -16 or 0)
    local sy=(dir=="down" and 16 or dir=="up" and -16 or 0)
    local connection,nx,ny
    local M=get("map")
    local oldMap=M and tostring(M.current)
    if seam then connection,nx,ny=connectedTarget(P.cellX+sx/16,P.cellY+sy/16) end
    P.px,P.py=bx,by
    P.targetX,P.targetY=P.cellX,P.cellY
    P.turnTimer=0
    P.turnArmed=false
    P.facing,P.moveDir=dir,dir
    local result=P.tryMove(dir,game,false,nil)
    if connection and (P.moving or (M and tostring(M.current)~=oldMap)) then
      seamHold={map=oldMap,dest=tostring(connection.id),x=ox,y=oy,dir=dir,
        baseX=bx,baseY=by,stepX=sx,stepY=sy,ox=connection.ox or 0,oy=connection.oy or 0,nx=nx,ny=ny}
      holdNativeSeam()
    end
    local warp=get("warp")
    if (M and tostring(M.current)~=oldMap) or P.moving or P.action or P.boulderPush or F.locked
       or (warp and warp.isBusy and warp.isBusy())
       or (result and result~="bump" and result~="turned" and result~="blocked") then
      drop(false)
      return result
    end
    P.px,P.py=ox,oy
    lastX,lastY=ox,oy
    return result
  end
  -- Align native interaction facing even when standing still or looking diagonally.
  -- Do not execute scripts, teleport, or extend native interaction reach.
  local function interactionFacing()
    if not enabled() or not P or not P.cellX or not P.cellY then return end
    local gym=bridgeRef.gymNow and bridgeRef.gymNow()
    if gym and (gym.asset=="celadon_department_elevator" or gym.asset=="silph_co_elevator") and F and F.running and not F.locked and not F._holdInput then
      local h,v=Controller.axes(physical("w"),physical("a"),physical("s"),physical("d"))
      if h==0 and v==0 then
        local d=nil
        if P.cellX==1 and P.cellY==2 then d="left"
        elseif gym.asset=="celadon_department_elevator" and P.cellX==3 and P.cellY==1 then d="right" end
        if d then P.facing,P.moveDir=d,d;P.turnArmed=false;P.turnTimer=0;return end
      end
    end
    if busy() then return end
    local h,v=Controller.axes(physical("w"),physical("a"),physical("s"),physical("d"))
    if h~=0 or v~=0 then return end
    local fx,fy=Controller.worldVector(0,1,bridgeRef.cameraYaw())
    local dir=direction(fx,fy)
    local O=get("objects");local best=-math.huge
    local candidates={}
    local function candidate(dx,dy,priority)
      if math.abs(dx)+math.abs(dy)~=1 then return end
      local d=direction(dx,dy);local score=dx*fx+dy*fy+(priority or 0)
      if not candidates[d] or score>candidates[d] then candidates[d]=score end
    end
    local px,py=(P.px or P.cellX*16)+8,(P.py or P.cellY*16)+8
    if O and type(O.forDraw)=="function" then
      local ok,list=pcall(O.forDraw)
      if ok and type(list)=="table" then for _,o in ipairs(list) do
        if o~=P and not o.foreign and not o.foreignMap and not o.hidden and not o.invisible and o.visible~=false then
          local x,y=tonumber(o.cellX),tonumber(o.cellY)
          if x and y then
            local dx,dy=x-P.cellX,y-P.cellY
            if math.abs(dx)+math.abs(dy)==1 then
              local vx,vy=(tonumber(o.px) or x*16)+8-px,(tonumber(o.py) or y*16)+8-py
              local len=math.sqrt(vx*vx+vy*vy)
              local score=len>.01 and (vx*fx+vy*fy)/len or 0
              candidate(dx,dy,0.15)
            end
          end
        end
      end end
    end
    local M=get("map");local def=M and M.currentDef and M.currentDef();local L=def and def.midLayout
    if L then
      local bg=Interaction.cells(L,M.current)
      for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
        local x,y=P.cellX+d[1],P.cellY+d[2]
        if x>=0 and y>=0 and bg[y*1024+x]~=nil then candidate(d[1],d[2],0) end
      end
      -- Elevator panels are original ROM background scripts, not NPCs.
      local g=bridgeRef.gymNow and bridgeRef.gymNow()
      if g and (g.asset=="celadon_department_elevator" or g.asset=="silph_co_elevator") then
        candidate(-P.cellX,2-P.cellY,4)
        if g.asset=="celadon_department_elevator" then candidate(4-P.cellX,1-P.cellY,4) end
      end
    end
    for d,score in pairs(candidates) do if score>best then best=score;dir=d end end
    P.facing,P.moveDir=dir,dir
  end
  -- Continuous movement is safe only on ordinary water. Keep native
  -- Player.tryMove in charge of dismount, connections, currents and warps.
  -- C.isWater(cx,cy) is verified against the bundled 0.4.8 Android engine.
  local function ordinarySurfTile(x,y)
    if not (C.inBounds and C.isWater and C.behavior and C.inBounds(x,y) and C.isWater(x,y)) then return false end
    local b=C.behavior(x,y)
    if b==nil then return false end
    if C.isWarpMetatileBehavior and C.isWarpMetatileBehavior(b) then return false end
    if C._warps and C._warps[y*1024+x] then return false end
    local forced=get("forced_movement")
    if not (forced and forced.isForcedMovementTile) then return false end
    return not forced.isForcedMovementTile(b)
  end
  local function tick(game,input)
    Walk.ticks=Walk.ticks+1
    if not enabled() then
      if pos then
        local cinematic=bridgeRef.cinematicInteriorNow and bridgeRef.cinematicInteriorNow()
        drop((cinematic and not busy()) or (not bridgeRef.nativeControlsNow() and bridgeRef.controlsReady()))
      end
      seamHold=nil
      Walk.reason="ORIGINAL MODE"
      return original(game,input)
    end
    if busy() then
      if pos then drop(false) end
      Walk.reason="NATIVE EVENT / SCRIPT"
      -- Native player animates scripted steps but receives no walking input.
      local result=original(game,nil)
      holdNativeSeam()
      return result
    end
    if seamHold then holdNativeSeam();seamHold=nil end
    local session=RT and RT.getSession and RT.getSession()
    local mapId=(session and session.map) or C._mapId
    if mapId~=lastMap then lastMap=mapId;drop(false) end
    -- Only exceptional water tiles fall back to native cardinal movement.
    -- Ordinary water uses the same continuous camera-relative controller as land.
    local freeSurf=P.surfing and not P.underwater and ordinarySurfTile(P.cellX,P.cellY)
    if P.surfing and not P.underwater and not freeSurf then
      if pos then drop(true) end
      Walk.active=false
      Walk.reason="NATIVE SURF STEPS"
      Walk.dx,Walk.dy=0,0
      Walk.visualDX,Walk.visualDY=nil,nil
      Walk.wallContact=false
      local h,v=Controller.axes(physical("w"),physical("a"),physical("s"),physical("d"))
      if h==0 and v==0 and input and input.isDown then
        h,v=Controller.axes(input:isDown("up"),input:isDown("left"),
                            input:isDown("down"),input:isDown("right"))
      end
      Walk.h,Walk.v=h,v
      Walk.yaw=bridgeRef.cameraYaw()
      Walk.x,Walk.y=P.px,P.py
      -- Native update advances idle animation and field state without raw
      -- directional input; the only new move below uses the camera vector.
      original(game,nil)
      if busy() or not P.surfing or P.underwater or (h==0 and v==0) then return end
      local dx,dy=Controller.worldVector(h,v,Walk.yaw)
      local dir=direction(dx,dy)
      P.turnTimer=0
      P.turnArmed=false
      P.facing,P.moveDir=dir,dir
      P.tryMove(dir,game,false,nil)
      -- Native movement/animation is advanced by the busy branch above on
      -- subsequent ticks. Once Surf ends, adopt the new native land position.
      return
    end
    if not pos or math.abs(P.px-(lastX or P.px))>0.04
       or math.abs(P.py-(lastY or P.py))>0.04 then adopt() end
    Walk.active=true
    Walk.reason=freeSurf and "FREE SURF" or "ACTIVE"
    -- The original tile walker is NEVER called while active. Only its
    -- animation/elevation tick is preserved.
    P.tick(game)
    local h,v=Controller.axes(physical("w"),physical("a"),physical("s"),physical("d"))
    -- Gamepad can still drive free movement; physical keyboard takes priority.
    if h==0 and v==0 and input and input.isDown then
      h,v=Controller.axes(input:isDown("up"),input:isDown("left"),
                           input:isDown("down"),input:isDown("right"))
    end
    Walk.h,Walk.v=h,v
    Walk.yaw=bridgeRef.cameraYaw()
    Walk.dx,Walk.dy=0,0
    Walk.visualDX,Walk.visualDY=nil,nil
    Walk.wallContact=false
    if h==0 and v==0 then
      interactionFacing()
      P.running=false
      P.animPaused=true
      Walk.x,Walk.y=P.px,P.py
      return
    end
    local yaw=bridgeRef.cameraYaw()
    Walk.yaw=yaw
    local dx,dy=Controller.worldVector(h,v,yaw)
    -- Heading is camera forward; A/D strafe and S backpedal must not turn it.
    local forwardX,forwardY=Controller.worldVector(0,1,yaw)
    local faceDir=direction(forwardX,forwardY)
    local run=(physical("lshift") or physical("rshift") or
      (input and input.isDown and input:isDown("b")))
       and P.canDash and P.canDash()
    local speed=run and 2 or 1
    -- Bike remains under the independent camera-relative controller;
    -- native scripts, dismounts and warps still use the normal busy() gate.
    if P.biking then speed=2.2 end
    if P.surfing or P.underwater then speed=freeSurf and 2 or 1 end
    -- FireRed's indoor EXIT MAT is not an ordinary step warp. Its native
    -- Player.tryMove("down") checks Collision.isExitWarp at the CURRENT cell
    -- *before* crossing into the next tile. Our fractional actor's arrival()
    -- uses Player.tick/finishStep, which deliberately skips door-exit warps.
    -- When movement is toward map south, delegate just this transition to
    -- the native door state machine. This is based on the world-space vector
    -- (not the camera heading or which WASD key was pressed).
    -- Native doorway entry is proactive, not dependent on a collision bump.
    -- Gatehouse/walk-in warps may be passable rather than isDoorWarp tiles.
    -- Verified ROM coordinates only augment the native check; tryMove still
    -- decides entry, facing, elevation, scripts, animation and destination.
    local map=get("map")
    local def=map and map.currentDef and map.currentDef()
    local L=def and def.midLayout
    local name=L and Region.nameForLayout(L)
    if not name and L and Signs.fullSaffron(L) then name="SaffronCity" end
    if not name and L and Landmarks.name then name=Landmarks.name(L) end
    local events=name and OutdoorWarps[name]
    local gates=name and Gates[name]
    -- Custom 3D interiors use the exact same native warp events as 2D.
    -- A synthetic finishStep is insufficient for directional stair warps,
    -- non-animated doors and arrow exits: tryMove must see the current
    -- and destination cells BEFORE the fractional controller crosses them.
    -- Use the live collision warp index (including dynamically changed maps),
    -- never the visual GLB or a hard-coded destination. Scope this handoff
    -- to custom rooms/caves/forest/Safari; preserve outdoor seam movement.
    local customWarpZone=(bridgeRef.customInteriorNow and bridgeRef.customInteriorNow())
      or (def and bridgeRef.caveSpec and bridgeRef.caveSpec(def,map.current))
    local shipWarpZone=name=="VermilionCity" or name=="SSAnne_Exterior"
    local seviiWarpZone=L and Sevii.nameForLayout(L)~=nil
    local nativeWarpZone=customWarpZone or shipWarpZone or seviiWarpZone
    local function nativeWarpAt(tx,ty)
      if not nativeWarpZone or not L then return false end
      if shipWarpZone and not customWarpZone then
        if name=="VermilionCity" then return ty==34 and tx>=22 and tx<=24 and L:midAt(tx,ty)==747+tx-22 end
        local mid=({[5*1024+31]=774,[5*1024+32]=767,[5*1024+33]=775,[14*1024+32]=737,[15*1024+33]=800})[ty*1024+tx]
        return mid~=nil and L:midAt(tx,ty)==mid
      end
      local w,h=L.trueWidth or L.width,L.trueHeight or L.height
      if not w or not h or tx<0 or ty<0 or tx>=w or ty>=h then return false end
      if type(C._warps)=="table" and C._warps[ty*1024+tx] then return true end
      if NativeWarpIndex.at(L,map and map.current,tx,ty) then return true end
      -- Residential layout may be altered by a native story event. A matched
      -- ROM-verified room supplies only the original warp cell and metatile.
      -- The ordinary native tryMove still owns destination and permission.
      local spec=def and bridgeRef.caveSpec and bridgeRef.caveSpec(def,map.current)
      local mid=spec and spec.residential and spec.warpCells and spec.warpCells[ty*1024+tx]
      if mid~=nil and L:midAt(tx,ty)==mid then return true end
      -- Fall back to the live event bundle if a host does not expose the
      -- collision index. Events are read-only; the engine still owns gates.
      local space=get("scripting.space")
      local es=space and space.bundle and space.bundle.events
      local ev=es and (es[space.mapId] or es[map.current])
      local ws=ev and (ev.warps or ev.warpEvents)
      if type(ws)=="table" then
        for _,e in pairs(ws) do
          if type(e)=="table" and tonumber(e.x or e.cellX or e[1])==tx and tonumber(e.y or e.z or e.cellY or e[2])==ty then return true end
        end
      end
      -- Some hosts expose only behavior predicates. Do not infer a warp
      -- from geometry, collision, or an elevation change.
      if C.isDoorWarp and C.isDoorWarp(game,tx,ty) then return true end
      local b=C.behavior and C.behavior(tx,ty)
      if b==nil then return false end
      return (C.isStepWarpBehavior and C.isStepWarpBehavior(b))
        or (C.isArrowWarpBehavior and C.isArrowWarpBehavior(b))
        or (C.isWarpDoor and C.isWarpDoor(b))
        or (C.isNonAnimDoor and C.isNonAnimDoor(b)) or false
    end
    local function gateAt(tx,ty)
      local rec=gates and gates[tx..":"..ty]
      if not rec or not L or type(L.midAt)~="function" then return nil end
      local w,h=L.trueWidth or L.width,L.trueHeight or L.height
      if not w or not h or tx<0 or ty<0 or tx>=w or ty>=h then return nil end
      if L:midAt(tx,ty)==rec[1] then return rec end
    end
    -- Arrow warps are activated by walking out of the CURRENT warp cell.
    -- A gatehouse may first require a native step onto that cell. Keep the
    -- entire approach in the native state machine, with map-relative facing.
    -- No artificial warp destination, collision bypass, or elevation override.
    local cx,cy=P.cellX,P.cellY
    local ux,uy=pos.x-cx*16,pos.y-cy*16
    local dir=direction(dx,dy)
    local ax=dir=="right" and 1 or dir=="left" and -1 or 0
    local ay=dir=="down" and 1 or dir=="up" and -1 or 0
    local here=gateAt(cx,cy)
    local ahead=gateAt(cx+ax,cy+ay)
    local reach=ax==1 and 16-ux or ax==-1 and ux or ay==1 and 16-uy or uy
    -- Directional stair/exit tiles fire when moving OFF the current cell;
    -- regular stairs, doors and teleporters may fire when moving ONTO one.
    -- On either side, let the native player perform the real cardinal step.
    -- Camera yaw still determines the requested world direction.
    if nativeWarpZone then
      local function nativeWarpStep(d)
        special(game,d)
        Walk.reason=seviiWarpZone and "NATIVE SEVII WARP" or "NATIVE INTERIOR WARP"
        Walk.dx,Walk.dy=0,0
      end
      if nativeWarpAt(cx,cy) then
        nativeWarpStep(dir)
        return
      end
      local function nearWarp(d,x,y,r)
        return r>=-0.1 and r<=Controller.RADIUS+speed+0.1
          and nativeWarpAt(cx+x,cy+y)
      end
      local xdir=dx>0 and "right" or "left"
      local ydir=dy>0 and "down" or "up"
      local nearX=math.abs(dx)>0.20 and nearWarp(xdir,dx>0 and 1 or -1,0,dx>0 and 16-ux or ux)
      local nearY=math.abs(dy)>0.20 and nearWarp(ydir,0,dy>0 and 1 or -1,dy>0 and 16-uy or uy)
      if nearX or nearY then
        nativeWarpStep(nearX and (not nearY or math.abs(dx)>=math.abs(dy)) and xdir or ydir)
        return
      end
    end
    local function gateStep(d)
      blockedSpecialTick=Walk.ticks
      special(game,d)
      Walk.reason="NATIVE GATEHOUSE"
    end
    if here and here[3]==dir and (here[2]>=0x62 and here[2]<=0x65 or here[4]) then
      -- Route 12 has a second event on a plain, non-warp metatile. Use the
      -- adjacent real arrow tile with an ordinary collision-checked step.
      gateStep(here[4] or dir)
      return
    end
    if ahead and ahead[3]==dir and reach<=Controller.RADIUS+speed+0.1 then
      gateStep(ahead[4] or dir)
      return
    end
    if dy > 0.20 and C.isExitWarp and C.isExitWarp(game,P.cellX,P.cellY) then
      local result=special(game,"down")
      if not pos or result=="exit_door" then
        Walk.reason="NATIVE BUILDING EXIT"
        return
      end
    end
    local function isWarp(tx,ty)
      if C.isDoorWarp and C.isDoorWarp(game,tx,ty) then return true end
      local rec=events and events[tx..":"..ty]
      if not rec or not L or type(L.midAt)~="function" then return false end
      local w,h=L.trueWidth or L.width,L.trueHeight or L.height
      if tx<0 or ty<0 or tx>=w or ty>=h then return false end
      local ok,mid=pcall(L.midAt,L,tx,ty)
      return ok and mid==rec[1]
    end
    local function tryApproach(ax,ay,dir,reach,lateral)
      if reach>Controller.RADIUS+speed+0.1 or reach< -0.1 or lateral>=8 then return false end
      if not isWarp(P.cellX+ax,P.cellY+ay) then return false end
      blockedSpecialTick=Walk.ticks
      special(game,dir)
      if not pos then Walk.reason="NATIVE ENTRANCE";return true end
      return false
    end
    if Walk.ticks-blockedSpecialTick>8 then
      local cx,cy=P.cellX,P.cellY
      local ux,uy=pos.x-cx*16,pos.y-cy*16
      local function horizontal()
        if math.abs(dx)<0.20 then return false end
        return dx>0 and tryApproach(1,0,"right",16-ux,math.abs(uy-8)) or dx<0 and tryApproach(-1,0,"left",ux,math.abs(uy-8))
      end
      local function vertical()
        if math.abs(dy)<0.20 then return false end
        return dy>0 and tryApproach(0,1,"down",16-uy,math.abs(ux-8)) or dy<0 and tryApproach(0,-1,"up",uy,math.abs(ux-8))
      end
      if math.abs(dx)>=math.abs(dy) then
        if horizontal() or (Walk.ticks~=blockedSpecialTick and vertical()) then return end
      else
        if vertical() or (Walk.ticks~=blockedSpecialTick and horizontal()) then return end
      end
    end
    local function enter(cx,cy,fx,fy,dir)
      if cx==fx and cy==fy then return true end
      if freeSurf then
        if not C.inBounds(cx,cy) then return false,"bounds" end
        if not ordinarySurfTile(cx,cy) then return false,"surf_native" end
      end
      return C.canEnter(game,cx,cy,{fromX=fx,fromY=fy,dir=dir,
        elevation=P.currentElevation,surfing=P.surfing or P.underwater})
    end
    local lastDir=direction(dx,dy)
    local function crossed(cx,cy)
      if cx==P.cellX and cy==P.cellY then return false end
      local travel=direction(cx-P.cellX,cy-P.cellY)
      -- Defensive interception for a diagonal corner crossing. Never synthesize
      -- finishStep on a warp even if the early cardinal proximity check missed.
      if nativeWarpZone and nativeWarpAt(cx,cy) then
        special(game,travel)
        if pos then pos.x,pos.y=P.px+8,P.py+8 end
        Walk.reason=seviiWarpZone and "NATIVE SEVII WARP" or "NATIVE INTERIOR WARP"
        return true
      end
      P.facing,P.moveDir=(gateAt(cx,cy) and travel or faceDir),travel
      local stopped=arrival(game,cx,cy)
      if freeSurf and not stopped and (busy() or not P.surfing) then drop(false);return true end
      return stopped
    end
    local mx,my,hitX,hitY,interrupted=Controller.move(pos,dx*speed,dy*speed,enter,crossed,nil,freeSurf)
    Walk.dx,Walk.dy=mx,my
    Walk.wallContact=(hitX~=nil or hitY~=nil)
    if Walk.wallContact then
      -- Facing uses the requested direction while sliding; footsteps still
      -- use actual displacement. A blocked actor never walks in place.
      if mx*mx+my*my>0.0016 then Walk.visualDX,Walk.visualDY=dx,dy end
    end
    if interrupted then return end
    P.px,P.py=pos.x-8,pos.y-8
    lastX,lastY=P.px,P.py
    Walk.x,Walk.y=P.px,P.py
    if math.abs(mx)>0.001 or math.abs(my)>0.001 then
      -- Sprite orientation is NOT the travel vector: A/D are true strafes.
      P.facing,P.moveDir=faceDir,direction(mx,my)
      P.turnArmed=false
      P.turnTimer=0
      P.walkInPlace=false
      P.animInPlace=nil
      P.running=run==true
      P.animClock=(P.animClock or 0)+1
      P.animCmd=math.floor(Walk.ticks/(run and 3 or 6))%4
      P.animPaused=false
    else
      P.running=false
      P.animPaused=true
    end
    local why,dir
    if hitX and (not hitY or math.abs(dx)>=math.abs(dy)) then
      why,dir=hitX,(dx>0 and "right" or "left")
    elseif hitY then
      why,dir=hitY,(dy>0 and "down" or "up")
    end
    if why and dir and Walk.ticks-blockedSpecialTick>8 then
      local ledge=C.ledgeLanding and C.ledgeLanding(game,P.cellX,P.cellY,dir)
      local tx=P.cellX+(dir=="right" and 1 or dir=="left" and -1 or 0)
      local ty=P.cellY+(dir=="down" and 1 or dir=="up" and -1 or 0)
      local door=C.isDoorWarp and C.isDoorWarp(game,tx,ty)
      if freeSurf and why=="surf_native" then
        -- A radius probe can hit a neighbouring bank without the intended
        -- centre tile being a bank. Do not snap in that case.
        local water=C.isWater(tx,ty)
        local canLand=not water and C.isSurfDismount and C.isSurfDismount(tx,ty,P.currentElevation)
        local specialWater=water and not ordinarySurfTile(tx,ty)
        local allowed=(canLand or specialWater) and C.canEnter(game,tx,ty,{fromX=P.cellX,fromY=P.cellY,dir=dir,elevation=P.currentElevation,surfing=true})
        if allowed or door then
          blockedSpecialTick=Walk.ticks
          special(game,dir)
          Walk.reason="NATIVE SURF TRANSITION"
        end
      elseif (ledge and not freeSurf) or why=="bounds" or door then
        blockedSpecialTick=Walk.ticks
        special(game,dir,why=="bounds" and not ledge and not door and connectedTarget(tx,ty)~=nil)
      end
    end
  end
  function Walk.install(mod,bridge)
    modRef,bridgeRef=mod,bridge
    if Walk.installed then return true end
    P,C,F,RT=get("player"),get("collision"),get("field"),get("runtime")
    if not (P and C and F and P.update and P.tick and P.tryMove and C.canEnter) then
      Walk.reason="PLAYER / COLLISION UNAVAILABLE"
      return false,Walk.reason
    end
    installCyclingGuard()
    -- Field handles the native confirm button; refresh facing BEFORE that tick.
    if type(F.update)=="function" then
      local originalFieldUpdate=F.update
      F.update=function(...) interactionFacing();return originalFieldUpdate(...) end
    end
    original=P.update
    driver=function(game,input) return tick(game,input) end
    P.update=driver
    Walk.installed=true
    Walk.reason="DIRECT PLAYER CONTROLLER INSTALLED"
    return true
  end
  function Walk.ensure(mod,bridge)
    if not Walk.installed then return Walk.install(mod,bridge) end
    if P.update~=driver then
      -- Another mod may have replaced Player.update. Restore the direct
      -- controller; never chain two independent walkers in free mode.
      P.update=driver
      Walk.reason="REINSTALLED PLAYER CONTROLLER"
    end
    return true
  end
  function Walk.status()
    return {installed=Walk.installed,active=Walk.active,reason=Walk.reason,
      ticks=Walk.ticks,cells=Walk.cells,h=Walk.h,v=Walk.v,
      dx=Walk.dx,dy=Walk.dy,visualDX=Walk.visualDX,visualDY=Walk.visualDY,wallContact=Walk.wallContact,
      x=Walk.x,y=Walk.y,yaw=Walk.yaw or 0}
  end
  return Walk
end
