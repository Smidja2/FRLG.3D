-- Voxel Diorama (Gen 3): a 3D diorama overworld for FireRed, LeafGreen,
-- Ruby, Sapphire and Emerald.
--
-- The map is rebuilt as 4px voxels from the cart's own collision grid and
-- textured by the live flat render, so every tileset, animation, door and
-- weather effect carries over without per-map assets.

return function(mod)
  if mod.generation ~= nil and mod.generation ~= 3 then
    mod.log:warn("Voxel Diorama (Gen 3) only runs on Gen 3 games; nothing installed")
    return
  end

  local cache = {}
  local function use(name)
    local loaded = cache[name]
    if loaded ~= nil then return loaded end
    local path = "voxel/" .. name .. ".lua"
    local source = assert(mod:read(path), "missing " .. path)
    local chunk = assert(load(source, "@voxel_world_gen3/" .. path))
    loaded = chunk(use)
    cache[name] = loaded
    return loaded
  end

  local Bridge = use("bridge")
  use("story_events").install()
  mod.exports.storyEventVisual = use("story_events").current
  mod.exports.storyEventActor = use("story_events").actor
  mod.exports.storyMapKind = use("story_events").mapKind
  local Mobile = use("mobile_view")
  local battleTouch = Mobile.newGesture()
  local worldTouch = Mobile.newGesture({minPitch=-25,maxPitch=60,basePitch=18,minZoom=.45,maxZoom=2.5})
  Bridge.setGroundReader(function(path) return mod:read(path) end)
  local Mountain = use("mountain_asset")
  Mountain.setReader(function(path) return mod:read(path) end)
  use("scene").setMountainRenderer(Mountain)
  Bridge.setFoliageReader(function(path) return mod:read(path) end)
  
  -- actor_walk.lua returns a factory function, not a Walk table.
  -- Call it with the same module resolver before using .status/.install/.clearKeys.
  local ActorWalk = use("actor_walk")(use)
  Bridge.setMovementStatus(function() return ActorWalk.status() end)
  -- learned street-lamp tiles survive a restart (bridge.lua)
  if mod.cache then Bridge.setCache(mod.cache) end
  Bridge.setLogger(function(level, fmt, ...)
    local f = mod.log[level] or mod.log.info
    f(mod.log, fmt, ...)
  end)

  -- anything that stops the view on this device goes to the mod manager's
  -- error feed as well as the on-screen notice
  Bridge.setReporter(function(message)
    local ok, Runtime = pcall(require, "src.mods.Runtime")
    if ok and Runtime and Runtime.reportError then
      Runtime.reportError("voxel_world_gen3", message)
    end
  end)

  

  local liveGame
  local function sync(game)
    if game then liveGame = game end
    -- Fixed third-person profile; ignore stale saved values for removed options.
    if Bridge.level() ~= 2 then Bridge.setLevel(2) end
    local fog = mod.options:get("fogRange") or "normal"
    local dither = ({off=0,light=.35,medium=.7,strong=1})[mod.options:get("ditherLevel") or "medium"] or .7
    local daynight = mod.options:get("daynight") or "game"
    if daynight == "off" then daynight = "noon" end -- legacy selection
    local mobileDevice = Mobile.isMobile(liveGame)
    -- Mobile GPU post-process clipping: enforce OFF even for existing saves.
    -- Preserve the selected desktop strength; do not write back to options.
    if mobileDevice then dither = 0 end
    Bridge.configure({
      heightScale = 1,
      resolution = "auto",
      mobileDevice = mobileDevice,
      mobileFullView = mobileDevice,
      quality = mod.options:get("quality") or "auto",
      kantoMountains = true,
      groundReplacement = false,
      foliageReplacement = false,
      worldFiller = false,
      n64Fog = fog ~= "off",
      fogRange = fog,
      dither = dither > 0,
      ditherStrength = dither,
      crt = ({ off = 0, soft = 0.5, light = 1, medium = 1.5, strong = 2 })[mod.options:get("crt") or "light"] or 1,
      fireflyDensity = ({off=0,low=0.25,medium=0.5,high=1})[mod.options:get("fireflies") or "medium"] or 0.5,
      seaStrength = 1,
      lumps = false,
      shadows = false,
      sunShadows = false, -- Test50: off (cloud shadows are separate and stay)
      daynight = daynight,
      weather3d = false,
      breath = "off",
      blink = false,
      nightlights = true,
      reflect = false,
      sway = false,
      critters = mod.options:get("fireflies") ~= "off",
      smoke = false,
      footprints = false,
      clouds = false,
      waves = false,
      caveFx = false,
      falls = false,
      wholeMaps = true,
      nearMaps = true,
      prebuild = false,
      raisedGround = true,
      terraces = true,
      worldHeights = true,
      rockTops = true,
      windowLife = false,
      blur = true,
      roundTrees = true,
      treeStyle = "rounded",
      roofs = false,
      solid = 0,
      indoorZoom = "fit",
      indoorCamera = mod.options:get("indoorCamera") or "thirdperson",
      zoom = 1,
      revealActors = true,
      xray = false,
      silhouetteOpacity = 0,
      rate = "full",
      perf = false,
      yaw = 0,
      cameraMode = "free",
      -- While Free 3D is selected, AUTO and FREE both use the mouse heading.
      -- The avatar's left/right strafe must never rotate the camera.
      fortniteControls = true,
      cameraDistance = 100,
      cameraHeight = 70,
    })
  end

  local orbitYaw = 0
  local orbitPitch = 18
  local mouseCaptured = false
  local mouseHooksInstalled = false
  local battleCamera, battleDrag
  local function stopBattleDrag()
    if battleDrag then battleDrag=false;if love.mouse and love.mouse.setRelativeMode then pcall(love.mouse.setRelativeMode,false) end end
  end
  local function cameraActive()
    if battleCamera then return false end
    if Bridge.nativeControlsNow() or not Bridge.controlsReady() then return false end
    if Bridge.level() <= 0 then return false end
    local Field = require("src.core.game3.field")
    if not Field or not Field.running or Field.locked then return false end
    local RT = require("src.core.game3.runtime")
    return not (RT and RT.uiBusy and RT.uiBusy())
  end
  local function releaseMouse()
    mouseCaptured = false
    if love and love.mouse and love.mouse.setRelativeMode then pcall(love.mouse.setRelativeMode, false) end
  end
  -- Right analog stick shares the existing mouse/touch orbit, not the
  -- native movement direction. Poll SDL-mapped axes every input step so a
  -- held stick keeps turning even when no new axis events are emitted.
  local stickEvents = setmetatable({}, {__mode="k"})
  local stickFocused = true
  local function clearStick() stickEvents = setmetatable({}, {__mode="k"}) end
  local function noteStick(joystick, axis, value)
    if not stickFocused or not joystick or (axis ~= "rightx" and axis ~= "righty") then return end
    local a=stickEvents[joystick] or {x=0,y=0}
    local v=tonumber(value) or 0
    a[axis=="rightx" and "x" or "y"]=math.max(-1,math.min(1,v))
    stickEvents[joystick]=a
  end
  local function readStick()
    local x,y,best=0,0,0
    local polled={}
    local function take(a,b)
      a,b=tonumber(a) or 0,tonumber(b) or 0
      local m=a*a+b*b
      if m>best then x,y,best=a,b,m end
    end
    if love and love.joystick and love.joystick.getJoysticks then
      local ok,pads=pcall(love.joystick.getJoysticks)
      if ok and type(pads)=="table" then
        for _,pad in ipairs(pads) do
          if pad.getGamepadAxis then
            local ox,ax=pcall(pad.getGamepadAxis,pad,"rightx")
            local oy,ay=pcall(pad.getGamepadAxis,pad,"righty")
            if ox and oy and type(ax)=="number" and type(ay)=="number" then
              polled[pad]=true
              take(ax,ay)
            end
          end
        end
      end
    end
    -- Fallback for platform builds exposing mapped events but not polling.
    for pad,a in pairs(stickEvents) do
      local connected=true
      if pad.isConnected then local ok,v=pcall(pad.isConnected,pad); if ok then connected=v end end
      if not connected then stickEvents[pad]=nil
      elseif not polled[pad] then take(a.x,a.y) end
    end
    local magnitude=math.sqrt(x*x+y*y)
    local deadzone=.20
    if magnitude<=deadzone then return 0,0 end
    local strength=(math.min(magnitude,1)-deadzone)/(1-deadzone)
    return x/magnitude*strength,y/magnitude*strength
  end
  local function stepStick(game,dt)
    if not stickFocused or (game and game.input and game.input.captureArmed) then return end
    if not battleCamera and not cameraActive() then return end
    local x,y=readStick()
    if x==0 and y==0 then return end
    dt=math.max(0,math.min(.05,tonumber(dt) or 1/60))
    if battleCamera then
      battleCamera.yaw=((battleCamera.yaw or 0)-x*150*dt)%360
      battleCamera.pitch=math.max(14,math.min(80,(battleCamera.pitch or 37)+y*100*dt))
    else
      orbitYaw=(orbitYaw-x*150*dt)%360
      orbitPitch=math.max(-25,math.min(60,orbitPitch+y*100*dt))
      Bridge.setCameraOrbit(orbitYaw)
      Bridge.setCameraPitch(orbitPitch)
    end
  end
  local function installMouseHooks()
    if mouseHooksInstalled or not love then return end
    mouseHooksInstalled = true
    local oldMove, oldPress, oldWheel, oldKey, oldFocus, oldRelease = love.mousemoved, love.mousepressed, love.wheelmoved, love.keypressed, love.focus, love.mousereleased
    local oldAxis,oldRemoved=love.gamepadaxis,love.joystickremoved
    love.gamepadaxis=function(joystick,axis,value,...)
      noteStick(joystick,axis,value)
      if oldAxis then return oldAxis(joystick,axis,value,...) end
    end
    love.joystickremoved=function(joystick,...)
      if joystick then stickEvents[joystick]=nil end
      if oldRemoved then return oldRemoved(joystick,...) end
    end
    love.mousemoved = function(x,y,dx,dy,...)
      if select(1,...) == true then if oldMove then return oldMove(x,y,dx,dy,...) end; return end
      if battleCamera and battleDrag then
        battleCamera.yaw=((battleCamera.yaw or 0)-(dx or 0)*.25)%360
        battleCamera.pitch=math.max(14,math.min(80,(battleCamera.pitch or 37)+(dy or 0)*.20))
        return
      end
      if cameraActive() and mouseCaptured then
        orbitYaw = (orbitYaw - (dx or 0) * 0.18) % 360
        orbitPitch = math.max(-25, math.min(60, orbitPitch + (dy or 0) * 0.16))
        Bridge.setCameraOrbit(orbitYaw)
        Bridge.setCameraPitch(orbitPitch)
        return
      end
      if oldMove then return oldMove(x,y,dx,dy,...) end
    end
    love.mousepressed = function(x,y,button,...)
      if select(1,...) == true then if oldPress then return oldPress(x,y,button,...) end; return end
      if battleCamera and button==2 then
        if mouseCaptured then releaseMouse() end
        battleDrag=true
        if love.mouse and love.mouse.setRelativeMode then pcall(love.mouse.setRelativeMode,true) end
        return
      end
      if cameraActive() and button == 1 and not mouseCaptured then
        mouseCaptured = true
        if love.mouse and love.mouse.setRelativeMode then pcall(love.mouse.setRelativeMode,true) end
        return
      end
      if oldPress then return oldPress(x,y,button,...) end
    end
    love.mousereleased = function(x,y,button,...)
      if select(1,...) == true then if oldRelease then return oldRelease(x,y,button,...) end; return end
      if button==2 and battleDrag then stopBattleDrag();return end
      if oldRelease then return oldRelease(x,y,button,...) end
    end
    love.wheelmoved = function(x,y,...)
      if battleCamera then battleCamera.zoom=math.max(.55,math.min(1.9,(battleCamera.zoom or 1)*math.exp(-(y or 0)*.12)));return end
      -- Third-person wheel is exclusively the camera boom, even before
      -- pointer capture. Do not send it to the engine's map/scene zoom.
      if cameraActive() then
        if (y or 0) ~= 0 then Bridge.adjustCameraZoom(y) end
        return
      end
      if oldWheel then return oldWheel(x,y,...) end
    end
    love.keypressed = function(key,...)
      if key=="escape" and battleDrag then stopBattleDrag();return end
      if key == "escape" and mouseCaptured then releaseMouse(); return end
      if oldKey then return oldKey(key,...) end
    end
    love.focus = function(focused,...)
      stickFocused=focused~=false;clearStick()
      if not focused then battleTouch.clear();worldTouch.clear();stopBattleDrag();releaseMouse(); ActorWalk.clearKeys() end
      if oldFocus then return oldFocus(focused,...) end
    end
  end
  local installed, retryCount = false, 0
  local previousNative, resetInputPending
  local capturedKeys={}
  local function resetMovementInput(game)
    ActorWalk.clearKeys()
    worldTouch.clear()
    local inp=game and game.input
    if inp and inp.reset then pcall(inp.reset,inp) end
  end

  local function install()
    local okCall, ok, err = pcall(Bridge.install)
    if not okCall then ok, err = false, ok end
    if not ok then
      mod.log:warn("Voxel Diorama not installed: %s", tostring(err))
      return false
    end
    sync()
    local ferryOk,ferryErr=pcall(use('seagallop_cinematic').install,mod)
    if not ferryOk then mod.log:warn('3D ferry unavailable: %s',tostring(ferryErr)) end
    local moveOk, moveErr = ActorWalk.install(mod, Bridge)
    if not moveOk then mod.log:warn("Free 3D movement unavailable: %s", tostring(moveErr)) end
    return true
  end

  mod.events:on("game.ready", function()
    if not installed then
      installed = install()
      retryCount = 0
    end
  end)

  -- options can change from the menu at any time; re-read them once a frame
  -- (cheap: a handful of table reads) through the per-step input hook
  mod.hooks:wrap("input.step", function(next, game, dt)
    if not installed then
      retryCount = retryCount + 1
      if retryCount == 1 or retryCount % 60 == 0 then installed = install() end
    end
    sync(game)
    if installed then ActorWalk.ensure(mod, Bridge) end
    local native=Bridge.nativeControlsNow()
    -- Flush stale native D-pad state once at the control handoff, not every
    -- frame and not at normal outdoor route connections.
    if resetInputPending or (previousNative~=nil and previousNative~=native) then
      resetMovementInput(game);resetInputPending=false
    end
    previousNative=native
    installMouseHooks()
    if not cameraActive() then
      worldTouch.clear()
      if mouseCaptured then releaseMouse() end
    end
    if installed and not Bridge.preActive() then stepStick(game,dt) end
    -- PRE-BUILD AT START: while its screen is up the player's input is held
    -- (cleared before the game reads it, every step); a fresh press of B
    -- skips it.  (Only a fresh press: B held to run through a door must not.)
    if installed and Bridge.preActive() then
      local inp = game and game.input
      if inp then
        for _, btn in ipairs(inp.pressQueue or {}) do
          if btn == "b" then Bridge.preSkip() break end
        end
        if inp.reset then pcall(inp.reset, inp) end
      end
    end
    return next(game, dt)
  end)

  -- Some engine/platform builds route mapped events straight through the
  -- mod hook. Keep native controls and button rebinding fully intact.
  pcall(function()
    mod.hooks:wrap("input.gamepad", function(next,game,ev)
      if ev and ev.phase=="axis" then noteStick(ev.joystick,ev.axis,ev.value) end
      return next(game,ev)
    end)
  end)

  -- The native virtual controls get first refusal before input.pointer.
  -- Battle and field keep separate touch ownership and camera state.
  mod.hooks:wrap("input.pointer", function(next, game, ev)
    if ev and ev.source == "touch" then
      local w,h = love.graphics.getDimensions()
      if battleCamera then
        if battleTouch.event(battleCamera,ev,w,h) then return true end
      elseif cameraActive() then
        local cam={yaw=orbitYaw,pitch=orbitPitch,zoom=Bridge.cameraZoom()}
        if worldTouch.event(cam,ev,w,h) then
          orbitYaw,orbitPitch=cam.yaw,cam.pitch
          Bridge.setCameraOrbit(orbitYaw)
          Bridge.setCameraPitch(orbitPitch)
          Bridge.setCameraZoom(cam.zoom)
          return true
        end
      else
        worldTouch.clear()
      end
    end
    return next(game,ev)
  end)

  -- a new session: the next pre-build takes the neighbours along too
  mod.events:on("save.loaded", function() clearStick();worldTouch.clear();battleTouch.clear();ActorWalk.clearKeys();capturedKeys={};previousNative=nil;resetInputPending=true;Bridge.newSession() end)
  mod.events:on("save.created", function() clearStick();worldTouch.clear();battleTouch.clear();ActorWalk.clearKeys();capturedKeys={};previousNative=nil;resetInputPending=true;Bridge.newSession() end)
  mod.events:on("battle.ended", function() ActorWalk.clearKeys();resetInputPending=true end)

  mod.hooks:wrap("input.key", function(next, game, ev)
    if ev and (ev.phase == "pressed" or ev.phase == "released") then
      ActorWalk.keyEvent(ev.key, ev.phase == "pressed")
    end
    -- Prevent the native GBA D-pad from receiving WASD while the new
    -- controller is active; keys are captured by ActorWalk above.
    if ev then
      local k=ev.key
      local move=k=="w" or k=="a" or k=="s" or k=="d"
      local shift=k=="lshift" or k=="rshift"
      if move or shift then
        -- Release belongs to the same input owner as the corresponding press,
        -- even when a door, battle or script changed modes in the meantime.
        if ev.phase=="released" then
          local swallowed=capturedKeys[k];capturedKeys[k]=nil
          if swallowed then return true end
          return next(game,ev)
        elseif ev.phase=="pressed" then
          if capturedKeys[k]==nil then capturedKeys[k]=ActorWalk.shouldCapture() and (move or cameraActive()) or false end
          if capturedKeys[k] then return true end
        end
      end
    end
    return next(game, ev)
  end)

  mod.exports.version = "1.34.0-test37-native-building-exit"
  -- Read-only integration contract for the GLB player renderer. Zero disables
  -- its silhouette without changing normal actor rendering.
  mod.exports.playerSilhouetteOpacity = function() return 0 end
  mod.exports.setBattleCameraSession = function(camera)
    if camera ~= battleCamera then battleTouch.clear();worldTouch.clear() end
    if not camera then stopBattleDrag() end
    if camera and mouseCaptured then releaseMouse() end
    battleCamera=camera
  end
  mod.exports.setRanchOverworldDraw = function(fn) use("scene").ranchOverworldDraw = fn end
  mod.exports.setNPCActorDraw = function(fn)
    if type(fn)~="function" then return false end
    use("scene").npcActorDraw=fn
    return true
  end
  mod.exports.groundAt = Bridge.flyGroundAt
  mod.exports.setBattleView = Bridge.setBattleView
  mod.exports.battleTrainerCast = Bridge.battleTrainerCast
  mod.exports.renderBattleStage = Bridge.renderBattleStage
  mod.exports.stageReady = Bridge.stageReady
  mod.exports.battleGym = Bridge.battleGym
  mod.exports.battleMapName = Bridge.battleMapName
  mod.exports.battleInterior = Bridge.battleInterior
  mod.exports.isBattleStage = function() return Bridge.isBattleStage() end
  mod.exports.battleDrawError = Bridge.battleDrawError
  mod.exports.flyGroundAt = Bridge.flyGroundAt
  mod.exports.flyVisualReady = Bridge.flyVisualReady
  mod.exports.oakLabNow = Bridge.oakLabNow
  mod.exports.paintedLabNow = Bridge.paintedLabNow
  mod.exports.freeMovement = function() return ActorWalk.status() end
  mod.exports.actorWalk = function() return ActorWalk.status() end
  mod.exports.level = function() return Bridge.level() end
  -- read-only timings for tools/tests: { capture, render, mesh, avg } in ms
  mod.exports.stats = function()
    local st = Bridge._state
    return { capture = st.tCapture, render = st.tRender, mesh = st.tMesh,
             avg = st.avgMs, building = st.job ~= nil,
             groundW = st.bigW, groundH = st.bigH, renderW = st.rw, renderH = st.rh,
             verts = st.meshVerts, tris = st.meshTris,
             quality = Bridge.preset().name, half = st.halfNow == true,
             pre = st.pre and { kind = st.pre.kind, done = st.pre.done, total = st.pre.total } or nil,
             preLast = st.preLast, relights = st.relights or 0, relighting = st.ljob ~= nil,
             rests = st.jobRests or 0, started = st.jobsStarted, phase = st.phase, jobWork = st.job and st.job.work, jobFrames = st.job and st.job.frames }
  end
  mod.exports.setLevel = function(level)
    return Bridge.setLevel(2)
  end
end
