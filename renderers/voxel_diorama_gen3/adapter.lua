-- Standalone RBY 3D NPC v25 compatibility for Voxel Diorama 1.33.16 / Test37 / Test40.
-- Uses only sanctioned Love graphics, engine-internals Game3 actor reads,
-- and the renderer's exported version/level. Does not read, copy or modify
-- the Voxel Diorama mod's files, shader, world mesh, camera, hooks or exporter.
-- No use of debug/ffi/package internals (blocked by the mod sandbox).
local mod = ...
local okGV,GV=pcall(require,'src.core.GameVersion')
local gameName=okGV and GV and type(GV.get)=='function' and GV.get() or nil
if tonumber(mod.generation)~=3
  and gameName~='firered' and gameName~='leafgreen' then return end
if gameName and gameName~='firered' and gameName~='leafgreen' then
  mod.log:warn('3D NPC FireRed adapter skipped: '..tostring(gameName))
  return
end



local function localModule(path,...)
  local src,err=mod:read(path)
  if not src then mod.log:warn('3D NPC resource unavailable: %s (%s)',path,tostring(err));return nil end
  local chunk,syntaxErr=(loadstring or load)(src,'@'..mod.path..'/'..path)
  if not chunk then mod.log:warn('3D NPC source invalid: '..tostring(syntaxErr));return nil end
  local ok,r=pcall(chunk,...)
  if not ok then mod.log:warn('3D NPC initialization error: '..tostring(r));return nil end
  return r
end
local npc=localModule('renderers/voxel_diorama_gen3/npc3d_core.lua')
if not npc then return end
local SCENE_FORMAT={
  {'VertexPosition','float',3},{'VertexTexCoord','float',2},
  {'BillOffset','float',2},{'VertexColor','byte',4}
}
local started,healthy=pcall(npc.init,mod,{FORMAT=SCENE_FORMAT})
if not started then
  mod.log:warn('3D NPC mesh support unavailable: '..tostring(healthy))
  return
end

local function option(k,default)
  local ok,v=pcall(mod.options.get,mod.options,k)
  if ok and v~=nil then return v end
  return default
end
local function engine(name)
  local ok,t=pcall(require,name)
  return ok and type(t)=='table' and t or nil
end
local Engine={get=engine}
local function mapId()
  local m=engine('src.core.game3.map')
  if not m then return 'unavailable' end
  -- FireRed's authoritative map key is Map.current.  The map definition
  -- often has no mapId field, and Map.world is a multi-map table, so the
  -- old fallback could return 'unavailable' across multiple Fly warps.
  if m.current~=nil then return tostring(m.current) end
  if m._announced~=nil then return tostring(m._announced) end
  if type(m.currentDef)=='function' then
    local ok,def=pcall(m.currentDef)
    if ok and type(def)=='table' then
      local mid=def.mapId or def.map_id or def.id or def.name or def.mapName
      if mid~=nil then return tostring(mid) end
    end
  end
  local world=m.world
  local val=world and (world.mapId or world.id or world.map_id)
    or m.mapId or m.map_id or m.currentMapId or m.current
  return val~=nil and tostring(val) or 'unavailable'
end

-- Compatibility is intentionally limited to known Diorama actor-mesh APIs.
-- Test40 uses the same Scene.setActors mesh and exports.level/freeMovement as Test37.
-- The Diorama mod itself is NEVER modified by this addon.
local function target()
  local t={exports=mod.exports}
  if not t or type(t.exports)~='table' or type(t.exports.level)~='function' then
    return nil
  end
  local version=tostring(t.exports.version or '')
  if version=='1.33.16' or version=='1.34.0-test37-native-building-exit'
    or version=='1.34.0-test40-isolated-actor' then
    return t
  end
  return nil
end
local cachedTarget=nil
local function active()
  if not cachedTarget then cachedTarget=target() end
  if not cachedTarget then return false end
  local ok,level=pcall(cachedTarget.exports.level)
  return ok and type(level)=='number' and level>0
end

-- Test40 owns the player controller. Read its public movement status ONLY;
-- do not replace Player.update, hook WASD, touch the mouse, or change warps.
-- P.moving stays false in continuous free walking. The actual dx/dy gives
-- both Red's Walk animation and his full 360-degree GLB model heading.
local function freeWalkStatus()
  local t=cachedTarget
  if not t or type(t.exports)~='table' then return nil end
  local fn=t.exports.freeMovement
  if type(fn)~='function' then return nil end
  local ok,s=pcall(fn)
  if not ok or type(s)~='table' or s.active~=true then return nil end
  -- Test40 exports dx/dy (actual travel), NOT a yaw field. Passing a
  -- nonexistent yaw used to leave every diagonal GLB at a cardinal angle.
  local dx,dy=tonumber(s.dx) or 0,tonumber(s.dy) or 0
  if s.wallContact and dx*dx+dy*dy<=0.0016 then dx,dy=0,0 end
  return {active=true,dx=dx,dy=dy,
    visualDX=tonumber(s.visualDX),visualDY=tonumber(s.visualDY)}
end


-- Repaired FireRed-specific sprite fallback for two special actors.
-- Native ROM sprite streaming may fail briefly, at which point Gen3's
-- gfx_ids fallback draws SPRITE_YOUNGSTER (including GFX 34 and 93).
-- Do not edit the host/mod files or touch the Gen1 renderer path.
local nativeFixInstalled=false
local function installNativeIdentityGuard()
  local Gfx=engine('src.core.game3.scripting.gfx_ids')
  if Gfx and type(Gfx.TO_SPRITE)=='table' then
    -- Correct static fallback for a lying old man when GLB is unavailable.
    -- The actual horizontal GLB still takes priority when it resolves.
    if Gfx.TO_SPRITE[34]==nil then Gfx.TO_SPRITE[34]='SPRITE_GRAMPS' end
  end
  local Ow=engine('src.core.game3.ow_sprites')
  if not Ow then return end
  if type(Ow.prefetch)=='function' then
    -- Sprite #93 is the actual TOWN MAP in Daisy's house. No human model.
    pcall(Ow.prefetch,93,0)
    pcall(Ow.prefetch,34,0)
  end
  if nativeFixInstalled or type(Ow.draw)~='function' then return end
  local previous=Ow.draw
  Ow.draw=function(gfx,...)
    local result=previous(gfx,...)
    if tonumber(gfx)==93 and result==false
      and type(Ow.ready)=='function' and Ow.ready() then
      -- Suppress only the placeholder YOUNGSTER while the correct native
      -- Town Map sprite streams. The original sprite draws once ready.
      if type(Ow.prefetch)=='function' then pcall(Ow.prefetch,93,0) end
      return true
    end
    return result
  end
  nativeFixInstalled=true
end
installNativeIdentityGuard()

-- FireRed Fly bird is rendered by field_effects.drawFront (not by the
-- ordinary NPC atlas). Only replace that one visual draw. Every native fly
-- effect, its timers, callbacks, P.flyRide, and warp logic remain untouched.
-- Temporarily remove only the bird pointer for drawFront, restoring it
-- immediately even on errors. No global suppression of other field effects.
local flyGuardInstalled=false
local function installFlyGuard()
  if flyGuardInstalled then return end
  local FX=engine('src.core.game3.field_effects')
  if not FX or type(FX.drawFront)~='function' then return end
  local unpackArgs=table.unpack or unpack
  local function canOwn()
    if not active() or not npc.enabled() then return false end
    local exports=cachedTarget and cachedTarget.exports
    if exports and type(exports.flyVisualReady)=='function' then
      local ok,ready=pcall(exports.flyVisualReady)
      if not ok or not ready then return false end
    end
    return npc.canReplaceNativeFly(Engine)
  end
  -- FieldView invokes behind, front and actor collection on separate
  -- capture passes. Mask exactly the native Fly bird in all three, not
  -- any decorative Pidgeot, Surf effect, timing or gameplay object.
  for _,name in ipairs({'drawFront','drawBehind','collectActors'}) do
    local previous=FX[name]
    if type(previous)=='function' then
      local method=name
      FX[method]=function(...)
        if not canOwn() then return previous(...) end
        local saved={}
        local list=method=='collectActors' and select(1,...) or nil
        local n0=type(list)=='table' and #list or 0
        for _,a in ipairs(FX._anims or {}) do
          if (a.kind=='fly_out' or a.kind=='fly_in') and type(a.bird)=='table' then
            saved[#saved+1]={a=a,bird=a.bird,invisible=a.bird.invisible}
            a.bird.invisible=true
            if method=='drawFront' then a.bird=nil end
          end
        end
        if #saved==0 then return previous(...) end
        local result={pcall(previous,...)}
        for _,row in ipairs(saved) do
          row.a.bird=row.bird;row.bird.invisible=row.invisible
        end
        if not result[1] then error(result[2],0) end
        if type(list)=='table' then
          for i=#list,n0+1,-1 do
            local entry=list[i]
            if type(entry)=='table' then
              local hide=entry.kind=='fly_out' or entry.kind=='fly_in'
              for _,row in ipairs(saved) do
                if entry==row.bird or entry.bird==row.bird or entry.actor==row.bird then hide=true end
              end
              if hide then table.remove(list,i) end
            end
          end
        end
        return unpackArgs(result,2)
      end
    end
  end
  flyGuardInstalled=true
  mod.log:info('FireRed GLB Fly: one visual owner across native capture passes')
end

-- v38: Surf's "Pokemon" is a separate field effect drawn BEHIND the
-- player during the host's first ground capture, not an actor billboard.
-- Suppress only the sprite draw when our matching 3D Surf mount is ready;
-- leave bobbing, Surf state, water ripples, grass and other FX untouched.
local surfGuardInstalled=false
local function installSurfGuard()
  if surfGuardInstalled then return end
  local FX=engine('src.core.game3.field_effects')
  if not FX or type(FX.drawSurfBlob)~='function' then return end
  local previous=FX.drawSurfBlob
  FX.drawSurfBlob=function(...)
    if active() and npc.enabled() then
      local ok,replace=pcall(npc.canReplaceNativeSurf,Engine)
      if ok and replace then return true end
    end
    return previous(...)
  end
  surfGuardInstalled=true
  mod.log:info('FireRed 3D Surf: native 2D blob hidden only when 3D mount is available')
end

-- LOVE Mesh vertices from Diorama Scene.setActors have 11 values:
-- { worldX, worldY, worldZ, atlasU, atlasV, billboardX, billboardY,
--   lightR, lightG, lightB, flags }.
-- Only the 160x96 actor slots use an X offset of -48 and the ~80-pixel
-- positive Y offset; terrain, foot shadows and other effects never do.
local abs=math.abs
local function vertex(mesh,i)
  local ok,a,b,c,d,e,f,g,h,j,k,l=pcall(mesh.getVertex,mesh,i)
  if not ok then return nil end
  if type(a)=='table' then return a end
  return {a,b,c,d,e,f,g,h,j,k,l}
end
local function actorMesh(drawable)
  if not drawable or type(drawable.typeOf)~='function' then return false end
  local ok,m=pcall(drawable.typeOf,drawable,'Mesh')
  if not ok or not m or type(drawable.getVertex)~='function' then return false end
  local v=vertex(drawable,1)
  return v and type(v[6])=='number' and type(v[7])=='number'
    and abs(v[6]+48)<0.1 and v[7]>65 and v[7]<90
end
local function actorGroups(mesh)
  local range=0
  if type(mesh.getDrawRange)=='function' then
    local ok,first,count=pcall(mesh.getDrawRange,mesh)
    if ok and first and count then range=math.floor(count/6)*4 end
  end
  if range==0 then
    local ok,n=pcall(mesh.getVertexCount,mesh)
    if not ok then return {} end
    range=n
  end
  local ok,capacity=pcall(mesh.getVertexCount,mesh)
  if not ok then return {} end
  range=math.min(range,capacity,12000)
  local groups,current={},nil
  for idx=1,range-3,4 do
    local v=vertex(mesh,idx)
    if v and type(v[1])=='number' and type(v[2])=='number'
      and type(v[3])=='number' and type(v[4])=='number'
      and type(v[5])=='number' and abs((v[6] or 0)+48)<0.1 then
      -- Consecutive depth layers of the same actor share world X,Z,atlas;
      -- world Y increases by 1/3px per layer. A new group is a new actor.
      local layer=current and abs(v[1]-current.x)<0.03
        and abs(v[3]-current.z)<0.03
        and abs(v[4]-current.sx)<0.03
        and abs(v[5]-current.sy)<0.03
        and v[2]>=current.y-0.05 and v[2]-current.y<0.45
      if not layer then
        current={x=v[1],y=v[2],z=v[3],sx=v[4],sy=v[5],
          lr=v[8],lg=v[9],lb=v[10],faces={}}
        groups[#groups+1]=current
      end
      current.y=v[2]
      current.faces[#current.faces+1]=idx
    end
  end
  return groups
end
local function maskModelled(mesh,groups)
  local saved={}
  local count=0
  for _,g in ipairs(groups) do
    if g.hideNativeSprite or g.npc3d then
      -- v31: hide positively matched 2D character billboards EVEN when
      -- their GLB is out of range, missing or not yet rendered. This is
      -- independent of whether g.npc3d exists. Leave props and effects.
      -- We save *every* vertex before masking and always restore it after
      -- Diorama has drawn this pass. v16 left 1e6 positions in the reusable
      -- mesh, causing cross-map/room model swaps after warps and stairs.
      for _,i in ipairs(g.faces) do
        for j=i,i+3 do
          local v=vertex(mesh,j)
          if v then
            saved[#saved+1]={i=j,values=v}
            local masked={}
            for k=1,#v do masked[k]=v[k] end
            masked[1],masked[2],masked[3]=1000000,1000000,-10000
            mesh:setVertex(j,masked)
          end
        end
      end
      count=count+1
    end
  end
  return count,saved
end
local function restoreModelled(mesh,saved)
  for _,v in ipairs(saved) do mesh:setVertex(v.i,v.values) end
end

local warned,failures=false,0
-- Diorama may reuse actor meshes over rooms/floors. No persistent vertex
-- modification or draw-pass cache is permitted on this adapter.
local wrapped=false
local oldDraw,drawProxy
local inserting=false
local function shaderForDiorama()
  if not love or not love.graphics or type(love.graphics.getShader)~='function' then return nil end
  local sh=love.graphics.getShader()
  if not sh or type(sh.hasUniform)~='function' or type(sh.send)~='function' then return nil end
  local ok,v,p,a,f,r=pcall(function()
    return sh:hasUniform('uView'),sh:hasUniform('uProj'),sh:hasUniform('uActors'),
      sh:hasUniform('uFog'),sh:hasUniform('uFogRange')
  end)
  -- Do not render 3D characters through a shader that cannot apply the
  -- Diorama's actual fog. Test40 provides both fog uniforms.
  if ok and v and p and a and f and r then return sh end
  return nil
end
local function drawModels(shader, reflection)
  local function send(name,...)
    -- Use the scene's *already active* shader and view/projection uniforms.
    -- No independent camera, ground renderer or world override is created.
    shader:send(name,...)
  end
  -- Test40 renders terrain, characters, reflections and FX with ONE mutable
  -- Shader object. NPC.draw sets shader uniforms and LOVE graphics state.
  -- Save/restore the graphics state, and restore the host's actor-pass
  -- uniforms. In particular, never send uFog or uFogRange: Test40 owns both.
  local gfx=love.graphics
  local pushed=false
  if type(gfx.push)=='function' and type(gfx.pop)=='function' then
    local okPush=pcall(gfx.push,'all')
    pushed=okPush
  end
  -- Test44 advertises the silhouette uniform. Old voxel builds still
  -- render the same 3D NPCs normally, without attempting a sprite X-ray.
  local has3DSilhouette=false
  if type(shader.hasUniform)=='function' then
    local okSil,hasSil=pcall(shader.hasUniform,shader,'uSilhouette')
    has3DSilhouette=okSil and hasSil==true
  end
  -- Always show the live player's 3D silhouette when occluded, never in reflections.
  local enable=not reflection and has3DSilhouette
  local ok,err=pcall(npc.draw,send,option('render_style','n64'),enable,0.40)
  -- These are the actor-pass values in Test40 Scene.render immediately
  -- before drawMesh('actors'). Scene itself rebinds uTex/uSize for every
  -- later pass; the NPC addon cannot read shader uniform values in LOVE 11.
  -- Restore even when a model fails so subsequent draws don't inherit
  -- the NPC cutout or lighting mode.
  local restored,restoreErr=pcall(function()
    if has3DSilhouette then send('uSilhouette',{0,0,0,0}) end
    send('uTerrain',0)
    send('uLit',0)
    send('uActors',1)
    send('uEdge',0)
    send('uCutout',0.5)
    send('uOrigin',{0,0})
  end)
  if pushed then
    local okPop,popErr=pcall(gfx.pop)
    if not okPop and failures<3 then
      failures=failures+1
      mod.log:warn('3D NPC graphics state restore failed: '..tostring(popErr))
    end
  end
  if not restored and failures<3 then
    failures=failures+1
    mod.log:warn('3D NPC actor shader restore failed: '..tostring(restoreErr))
  end
  if not ok and failures<3 then
    failures=failures+1
    mod.log:warn('3D NPC GLB draw failed; other renderers unchanged: '..tostring(err))
  end
end

-- v33: Strict 3D-only mode. Do not decide whether to draw a native actor
-- billboard based on NPC identity, proximity, or GLB render success.
-- The host shader discards every 2D actor fragment for this ONE draw call.
-- NPC.draw subsequently sets uCutout=0.12 for real GLB triangles.
-- This also suppresses sprite-only props/effects using the actor atlas;
-- it does not suppress the terrain, HUD, or separate OAM overlay pass.
-- No per-vertex mesh mutation is needed, so cross-map mesh reuse is safe.
local function drawWithoutNativeActors(shader,drawable,...)
  if not shader then return nil end -- never fall back to sprite-only draw
  local okSet,errSet=pcall(shader.send,shader,'uCutout',2.0)
  if not okSet then
    if failures<3 then
      failures=failures+1
      mod.log:warn('3D-only sprite cutoff unavailable: '..tostring(errSet))
    end
    return nil -- avoid accidentally drawing the old sprite
  end
  local okRender,result=pcall(oldDraw,drawable,...)
  -- Scene.render's actor pass always uses 0.5, including reflections.
  -- Restore even when native drawing raises an error.
  local okRestore,restoreErr=pcall(shader.send,shader,'uCutout',0.5)
  if not okRestore and failures<3 then
    failures=failures+1
    mod.log:warn('3D-only sprite cutoff restore failed: '..tostring(restoreErr))
  end
  if not okRender then error(result,0) end
  return result
end

local function actorConfig()
  local dist=option('npc_draw_distance','12')
  local ex=cachedTarget and cachedTarget.exports or {}
  return {npc3d=true,npcShading=option('render_style','n64'),
    playerModelScale=tonumber(option('player_model_scale','1.0')) or 1,
    npcModelScale=tonumber(option('npc_model_scale','1.0')) or 1,
    npcDrawDistance=(ex.isBattleStage and ex.isBattleStage()) and -1 or (dist=='off' and -1 or (tonumber(dist) or 12)),
    battleTrainerCast=ex.battleTrainerCast and ex.battleTrainerCast() or nil,
    freeWalk=not (ex.isBattleStage and ex.isBattleStage()) and freeWalkStatus() or nil,playerGroundAt=ex.groundAt or ex.flyGroundAt,
    flyGroundAt=ex.flyGroundAt,paintedLab=not (ex.isBattleStage and ex.isBattleStage()) and ex.paintedLabNow and ex.paintedLabNow() or false}
end

-- New Clean World contract: actual captured actors, explicit pass ownership.
-- A single preparation per Scene.render; reflection and main use the same pose.
local directOwner,preparedFrame,preparedOK=nil,nil,false
local function directActors(shader,actors,pass,frame)
  if not active() then return false end
  if not npc.enabled() then return true end
  if preparedFrame~=frame then
    preparedFrame=frame
    local good,err=pcall(npc.prepare,actors,nil,{mapId=mapId()},actorConfig(),Engine,16,4)
    preparedOK=good
    if not good and failures<3 then failures=failures+1;mod.log:warn('Explicit actor preparation failed: '..tostring(err)) end
  end
  if preparedOK then
    inserting=true
    local good,err=pcall(drawModels,shader,pass=='reflection')
    inserting=false
    if not good and failures<3 then failures=failures+1;mod.log:warn('Explicit actor render failed: '..tostring(err)) end
  end
  return true -- exactly one owner; do not submit a second native actor mesh
end
local function installDirect()
  local t=target()
  local ex=t and t.exports
  if not ex or type(ex.setNPCActorDraw)~='function' then return false end
  if directOwner==ex then return true end
  local ok,accepted=pcall(ex.setNPCActorDraw,directActors)
  if ok and accepted==true then
    cachedTarget=t;directOwner=ex;preparedFrame=nil;preparedOK=false
    mod.log:info('FRLG NPC: explicit Clean World actor handoff active')
    return true
  end
  return false
end

local function installProxy()
  if wrapped then return end
  if not love or not love.graphics or type(love.graphics.draw)~='function' then return end
  if not (love.graphics.getShader and love.graphics.newMesh) then return end
  oldDraw=love.graphics.draw
  drawProxy=function(drawable,...)
    if inserting or not active() or directOwner then
      return oldDraw(drawable,...)
    end
    if not actorMesh(drawable) then
      return oldDraw(drawable,...)
    end
    local strict=true
    if not npc.enabled() and not strict then
      return oldDraw(drawable,...)
    end
    local shader=shaderForDiorama()
    if not shader then
      -- A temporarily unavailable shader must never resurrect 2D actors.
      if strict then return nil end
      return oldDraw(drawable,...)
    end
    local okGroups,groups=pcall(actorGroups,drawable)
    if not okGroups then
      if failures<3 then mod.log:warn('NPC group probe failed: '..tostring(groups)) end
      failures=failures+1
      if strict then return drawWithoutNativeActors(shader,drawable,...) end
      return oldDraw(drawable,...)
    end
    if #groups==0 then
      if strict then return drawWithoutNativeActors(shader,drawable,...) end
      return oldDraw(drawable,...)
    end
    local prepared=false
    if npc.enabled() then
      local cfg=actorConfig()
      local mid=mapId()
      local good,err=pcall(npc.prepare,groups,nil,{mapId=mid},cfg,Engine,16,4)
      if not good then
        if failures<3 then mod.log:warn('NPC prepare failed; native 2D actors stay hidden: '..tostring(err)) end
        failures=failures+1
      else
        prepared=true
      end
    end
    local result
    if strict then
      -- Suppress EVERY native 2D actor, including unknown, distant,
      -- connected-map, missing-asset, and unmatched sprites. The GLB pass
      -- below is independent of this cutoff.
      result=drawWithoutNativeActors(shader,drawable,...)
    else
      -- Optional legacy mode: only matched character sprites are masked.
      if not prepared then return oldDraw(drawable,...) end
      local okHide,hidden,saved=pcall(maskModelled,drawable,groups)
      if not okHide then
        if failures<3 then mod.log:warn('NPC mask failed: '..tostring(hidden)) end
        failures=failures+1
        return oldDraw(drawable,...)
      end
      local okRender,drawResult=pcall(oldDraw,drawable,...)
      local okRestore,restoreErr=pcall(restoreModelled,drawable,saved or {})
      if not okRestore then mod.log:warn('NPC mesh restore failed: '..tostring(restoreErr)) end
      if not okRender then error(drawResult,0) end
      result=drawResult
    end
    if prepared and npc.enabled() then
      local mode='lequal'
      if type(love.graphics.getDepthMode)=='function' then
        local ok,m=pcall(love.graphics.getDepthMode)
        if ok and m then mode=m end
      end
      if mode=='lequal' then
        inserting=true
        local okDraw,drawErr=pcall(drawModels,shader)
        inserting=false
        if not okDraw and failures<3 then
          failures=failures+1
          mod.log:warn('NPC draw failure; native 2D actors stay hidden: '..tostring(drawErr))
        end
      end
    end
    return result
  end
  love.graphics.draw=drawProxy
  wrapped=true
  mod.log:info('RBY 3D NPC v41: warp-safe player anchor, single avatar and NPC-only silhouettes')
end
installDirect()
installProxy()
installFlyGuard()
installSurfGuard()
if mod.events and type(mod.events.on)=='function' then
  mod.events:on('mods.loaded',function() installNativeIdentityGuard(); installDirect(); installProxy(); installFlyGuard(); installSurfGuard() end)
  local function onMapChanged()
    -- FireRed re-creates the live EventObjects on Fly/warp/reload.  Drop
    -- stale actor associations immediately, while retaining shared textures.
    if type(npc.invalidateMap)=='function' then npc.invalidateMap() end
    preparedFrame=nil;preparedOK=false
  end
  mod.events:on('map.exited',onMapChanged)
  mod.events:on('map.entered',onMapChanged)
  mod.events:on('map.reloaded',onMapChanged)
  mod.events:on('game.ready',function()
    onMapChanged()
    installDirect()
    installProxy()
    installFlyGuard()
    installSurfGuard()
    if not target() and not warned then
      warned=true
      mod.log:warn('FireRed 3D NPC needs Diorama 1.33.16, Test37 or Test40; sprites remain native until a supported renderer is enabled.')
    end
  end)
end

return true
