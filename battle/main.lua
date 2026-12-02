return function(mod, charactersReady)
  local always={enabled=true,fightChoreography=true,moveEffects=true,ballEffects=true,responsiveHUD=true}
  local function req(s) local ok,m=pcall(require,s);if ok then return m end end
  local function loadLocal(p) return assert((loadstring or load)(assert(mod:read('battle/'..p)), '@FRLG_OVERWORLD_BATTLE/'..p))() end
  local A=loadLocal('arena.lua')
  local Stage=loadLocal('stage.lua')(mod)
  local Q=loadLocal('choreo.lua')(A)
  local TrainerPair=loadLocal('trainer_pair.lua')
  local Director=loadLocal('director.lua')(A)
  local profiles=loadLocal('move_profiles.lua')
  local FX=loadLocal('move_fx.lua')(profiles)
  local BallFX=loadLocal('ball_fx.lua')
  local Cinematic=loadLocal('cinematic.lua')
  local function cinematicEnabled() return mod.options:get('battleCinematic')~='off' end
  local Motion=loadLocal('move_motion.lua')(A,profiles)
  local function enabled() return always.enabled~=false end
  
  local S=nil
  local installed=false
  local lastReport, pending = nil, nil
  local function report(msg)
    if lastReport~=msg then lastReport=msg;mod.log:warn('Overworld battle: %s',tostring(msg)) end
  end
  local unpack=table.unpack or unpack
  local P,Map,C,O,B,BB,D,R,FV,UI,Anim,Pk,Space,Family
  local lg=love.graphics
  local function host(id) local h=mod.find and mod.find(id);return h and h.exports end
  local function ranch() local h=host('RANCH_FIRE_RED_MODELS');return h and h.ranch_models end
  local function world() return mod.exports end
  local function release(m)
    if not m then return end
    for _,v in pairs(m.meshes or {}) do if v.release then pcall(v.release,v) end end
    if m.rig and m.rig.release then pcall(m.rig.release,m.rig) end
  end
  local function clear()
    if S then for _,m in pairs(S.mons or {}) do release(m) end;if S.fxMesh then pcall(S.fxMesh.release,S.fxMesh) end end
    local W=world();if W and W.setBattleCameraSession then W.setBattleCameraSession(nil) end
    S=nil
  end
  local function face(dx,dy) if math.abs(dx)>math.abs(dy) then return dx>0 and 'right' or 'left' end return dy>0 and 'down' or 'up' end
  local faces={up={x=0,y=-1},down={x=0,y=1},left={x=-1,y=0},right={x=1,y=0}}
  local function nat(m) return m and Pk.national(tonumber(m.species or m.speciesId)) end
  local function makeRig(mon,p)
    local id=nat(mon); local provider=ranch();if not id or not provider then return nil end
    local bundle=provider.newRig(id); if not bundle or not bundle.rig then return nil end
    local mn={math.huge,math.huge,math.huge};local mx={-math.huge,-math.huge,-math.huge}
    for _,part in ipairs(bundle.rig.parts or {}) do for _,v in ipairs(part.rows or {}) do for k=1,3 do mn[k]=math.min(mn[k],v[k]);mx[k]=math.max(mx[k],v[k]) end end end
    if mn[1]==math.huge then release(bundle);return nil end
    local model=bundle.model or {}; local height=math.max(.01,mx[2]-mn[2]);local width=math.max(.01,mx[1]-mn[1],mx[3]-mn[3]);
    -- Keep Ranch species scale independent of arena footprint. Compact arenas
    -- constrain positions and choreography, never the rig's size.
    local scale=provider.worldScale and provider.worldScale(id,model,height,width) or math.min(16/height,8/width)
    return {id=id,mon=mon,rig=bundle.rig,bodyHeight=height*scale,visualSize=provider.targetSize and provider.targetSize(id,model) or height*scale,meshes={},x=p.x,y=p.y,z=0,cx=(mn[1]+mx[1])/2,cz=(mn[3]+mx[3])/2,floor=mn[2],scale=scale,state='idle',yaw=0}
  end
  -- Borrow the engine-owned, ROM-derived party icon atlas. Never release it.
  local function makeIcon(mon,p)
    local icon=Pk.monIcon(mon)
    if not icon or not icon.image then return nil end
    return {id=nat(mon),mon=mon,icon=icon,meshes={},x=p.x,y=p.y,z=0,state='idle',yaw=0,clock=0}
  end
  local function makeModel(mon,p)
    if not S.iconsOnly then
      local ok,model=pcall(makeRig,mon,p)
      if ok and model then return model end
    end
    return makeIcon(mon,p)
  end
  local function setState(m,state,restart)
    if m.state~=state or restart then
      if m.rig then m.rig:setState(state) end
      m.state=state;m.clock=0
    end
  end
  local function presentation(i)
    if Anim and Anim.present then return Anim.present(i-1) end
  end
  local function battler(st,i)
    if not st then return nil end
    if i==1 then return st.player elseif i==2 then return st.enemy end
    return st.battlers and st.battlers[i-1]
  end
  local function slotCount(st) return st and st.double and 4 or 2 end
  local function eventIndex(key)
    if S and S.double and Anim and Anim.idOf then
      local id=Anim.idOf(key);if id~=nil then return id+1 end
    end
    return Director.index(key)
  end
  local function matchModels()
    local st=B.getState();if not st or st.safari or st.link then return false end
    if (st.double==true)~=S.double then return false end
    for i=1,slotCount(st) do
      local b=battler(st,i);local shown=presentation(i)
      if shown and shown.shown and shown.shown.mon then b=shown.shown end
      local old=S.mons[i]
      if not b or not b.mon or (st.absent and st.absent[i-1]) then
        -- Let a finishing faint remain visible until its short visual completes.
        if old and not old.fainted then release(old);S.mons[i]=nil end
      elseif not old or old.mon~=b.mon or old.id~=nat(b.mon) then
        local pos=S.arena.home[i];if not old and i==2 and S.wild and not S.arena.compact and always.fightChoreography~=false then pos=S.arena.right end
        local class
        if S.stage then pos,class=S.arena.spawn(i,nat(b.mon)) end
        local new=makeModel(b.mon,pos);if not new then return false end
        new.home=S.stage and pos or S.arena.home[i];new.locomotion=class
        if S.stage then new.baseLift=S.arena.altitude(new) end
        if S.double and new.scale and new.visualSize and new.visualSize>18 then new.scale=new.scale*.9;new.bodyHeight=new.bodyHeight*.9 end
        release(old);if old and not S.double then Director.resetModel(S,i,new) else S.mons[i]=new end
      end
    end
    return S.double and next(S.mons)~=nil or (S.mons[1]~=nil and S.mons[2]~=nil)
  end
  local function stagePlan(wild,double,trainerId,trainerIdB)
    local W=world();if not W or not W.renderBattleStage or not W.stageReady or not W.stageReady() then return nil,'stage renderer unavailable' end
    if not charactersReady then return nil,'character renderer unavailable' end
    if Family and Family.active then local f=Family.active();if not f or f.name~='frlg' then return nil,'not FRLG' end end
    local def=Map.currentDef();if not def then return nil,'map unavailable' end
    local wet=P.surfing or P.surf or P.fishing or (C.isWater and C.isWater(math.floor((P.px+8)/16),math.floor((P.py+8)/16)))
    local name=Stage.select(def,Map.current,wet,W.battleInterior and W.battleInterior(),W.oakLabNow and W.oakLabNow(),W.battleGym and W.battleGym(),W.battleMapName and W.battleMapName())
    local ar=Stage.arena(name,double);local enemy,id,enemyB
    if not wild then enemy,id,enemyB=TrainerPair.resolve(O,P,req('src.core.game3.trainer_sight'),Space,req('src.core.game3.vs_seeker_data'),req('src.core.game3.scripting.opcodes'),trainerId,trainerIdB,double) end
    if name=='Pokemon_Laboratory' and not wild and not double then
      local blue,bid=TrainerPair.labRival(O,P);if blue then enemy,id=blue,bid end
    end
    return {stage=name,arena=ar,enemy=enemy,enemyB=enemyB,enemyPos=ar.right,enemyBPos=enemyB and {x=ar.right.x,y=ar.right.y-16},trainerId=trainerId,trainerIdB=trainerIdB,double=double==true,map=Map.current,wild=wild,mons={},t=0,phaseTime=0,phase='',visual=false,
      camera={yaw=0,pitch=37,zoom=1,span=ar.span},rng=(math.floor(love.timer.getTime()*1000)%2147483646)+1}
  end
  local function overworldPlan(wild,double,trainerId,trainerIdB)
    local W=world();if not W or not W.flyGroundAt then return nil,'world height export missing' end
    if not W.setBattleView then return nil,'V22 Battle Bridge required' end
    if not W.flyVisualReady or not W.flyVisualReady() then return nil,'world renderer not ready' end
    if not charactersReady then return nil,'NPC mod inactive' end
    if Family and Family.active then local f=Family.active();if not f or f.name~='frlg' then return nil,'not FRLG' end end
    local lab=not wild and not double and W.oakLabNow and W.oakLabNow() or false
    local enemy,id,enemyB
    if not wild then
      enemy,id,enemyB=TrainerPair.resolve(O,P,req('src.core.game3.trainer_sight'),Space,req('src.core.game3.vs_seeker_data'),req('src.core.game3.scripting.opcodes'),trainerId,trainerIdB,double)
    end
    if lab then
      enemy,id=TrainerPair.labRival(O,P)
      if not enemy then return nil,'lab rival actor unavailable' end
    end
    if not wild and not enemy and trainerId then return nil,'trainer actor not available in overworld' end
    local origin={x=P.px+8,y=P.py+8};local elev=C.elevationAt(math.floor(origin.x/16),math.floor(origin.y/16))
    local def=Map.currentDef();local L=def and def.midLayout;if not L then return nil,'map layout unavailable' end
    local w,h=L.trueWidth or L.width,L.trueHeight or L.height
    local sight=req('src.core.game3.trainer_sight')
    local others,ignored={},{}
    if enemyB then ignored[#ignored+1]=enemyB end
    -- Only visible native trainers can be moved aside, never story props or ordinary NPCs.
    for _,lid in ipairs(O._order or {}) do
      local e=O.find(lid)
      if e and e~=P and e~=enemy and e~=enemyB and not e.foreign and not e.foreignMap and e.visible~=false and not e.hidden and not e.invisible and type(e.px)=='number' and type(e.py)=='number' and A.distance(origin,{x=e.px+8,y=e.py+8})<=144 then
        local ok,is=pcall(function() return sight and sight.isTrainerType and sight.isTrainerType(e) end)
        if ok and is then others[#others+1]=e;ignored[#ignored+1]=e end
      end
    end
    local tc,oc={},{}
    local function terrainTile(tx,ty)
      local key=tx..':'..ty
      if tc[key]~=nil then return tc[key] end
      local valid=tx>=0 and ty>=0 and tx<w and ty<h and C.isWalkable(tx,ty) and not C.isWater(tx,ty)
      if valid then
        local coll=C.cell(tx,ty);local beh=C.behavior(tx,ty);local el=C.elevationAt(tx,ty)
        valid=coll~=0x71 and coll~=0x72 and not C.isStepWarpBehavior(beh) and not C.isArrowWarpBehavior(beh) and not C.isWarpDoor(beh) and not C.isNonAnimDoor(beh)
        if elev and el and elev~=0 and elev~=15 and el~=0 and el~=15 and el~=elev then valid=false end
      end
      tc[key]=not not valid;return tc[key]
    end
    local function occupied(tx,ty)
      local key=tx..':'..ty;if oc[key]~=nil then return oc[key] end
      local saved={};for i,e in ipairs(ignored) do saved[i]=e.passable;e.passable=true end
      local ok,blocked=pcall(O.blocks,tx,ty,id,elev)
      for i,e in ipairs(ignored) do e.passable=saved[i] end
      if not ok then error(blocked,0) end
      oc[key]=not not blocked;return oc[key]
    end
    local footprint={{0,0},{4,0},{-4,0},{0,4},{0,-4},{3,3},{-3,-3},{3,-3},{-3,3}}
    local function terrain(x,y)
      for _,d in ipairs(footprint) do if not terrainTile(math.floor((x+d[1])/16),math.floor((y+d[2])/16)) then return false end end
      return true
    end
    local function legal(x,y)
      for _,d in ipairs(footprint) do
        local tx,ty=math.floor((x+d[1])/16),math.floor((y+d[2])/16)
        if not terrainTile(tx,ty) or occupied(tx,ty) then return false end
      end
      return true
    end
    local pref=faces[P.facing] or faces.down
    if enemy then local ep={x=enemy.px+8,y=enemy.py+8};local d=A.distance(origin,ep);if d>0 then pref={x=(ep.x-origin.x)/d,y=(ep.y-origin.y)/d} end end
    local arena,enemyPos,enemyBPos,bystanders=A.localPlan(origin,legal,terrain,pref,enemy,enemyB,others,double,W.flyGroundAt,lab)
    if not arena then return nil,'no local arena with safe trainer clearance' end
    return {arena=arena,lab=lab,bystanders=bystanders,enemy=enemy,enemyB=enemyB,enemyPos=enemyPos,enemyBPos=enemyBPos,trainerId=trainerId,trainerIdB=trainerIdB,double=double==true,map=Map.current,wild=wild,mons={},t=0,phaseTime=0,phase='',visual=false,
      camera={yaw=math.deg(math.atan2 and math.atan2(-arena.dy,arena.dx) or math.atan(-arena.dy,arena.dx)),pitch=37,zoom=1,span=arena.span},
      rng=(math.floor(love.timer.getTime()*1000)%2147483646)+1}
  end
  local function plan(wild,double,trainerId,trainerIdB)
    if mod.options:get('battleEnvironment')=='stage' then return stagePlan(wild,double,trainerId,trainerIdB) end
    local ok,s,why=pcall(overworldPlan,wild,double,trainerId,trainerIdB)
    if ok and s then return s end
    return stagePlan(wild,double,trainerId,trainerIdB)
  end
  local function advance(m,p,dt,speed,initial)
    local d=A.distance(m,p);if d<.18 then return false end
    local v=math.min(speed,math.max(5,d*8));local q=A.lerp(m,p,math.min(1,dt*v/d));local ar=S.arena
    for _,other in pairs(S.mons) do
      if other~=m and not other.fainted and A.distance(q,other)<(S.double and (ar.compact and 4 or 6) or (ar.compact and 5 or 8)) and A.distance(q,other)<A.distance(m,other) then return false end
    end
    if A.segment(m,q,function(x,y) if S.stage then return ar.allowed(m,x,y) end;if initial then return ar.legal(x,y) end return ar:inside(x,y) end) then m.x,m.y=q.x,q.y;return true end
    return false
  end
  -- Double battles use the native battler IDs 0..3, not the single duel's
  -- paired exchange logic. Move and hit timing still comes from native hooks.
  local Doubles=loadLocal('doubles.lua')(A,Director,Q)
  local function choreography(dt)
    if not matchModels() then S.failed=true;return end
    local s,ar=S,S.arena;local a,b=s.mons[1],s.mons[2];local st=B.getState();local phase=B._phase or ''
    dt=math.min(.08,math.max(0,dt or 0));s.t=s.t+dt
    if s.phase~=phase then s.phase=phase;s.phaseTime=0;s.exchange=nil else s.phaseTime=s.phaseTime+dt end
    Cinematic.step(s,dt,phase,cinematicEnabled())
    local choreo=not ar.compact and always.fightChoreography~=false
    local function stationary() return false end
    local function idleExchange(ss,_,set)
      ss.exchange=nil
      for _,m in pairs(ss.mons) do if not m.fainted and not m.hit then set(m,'idle') end end
    end
    local motion=choreo and advance or stationary
    local function freeMotion(ss,dd,set,adv)
      for _,m in pairs(ss.mons) do if Motion.locked(m) then idleExchange(ss,dd,set);return end end
      Q.step(ss,dd,set,adv)
    end
    local function basePose(m,state,restart)
      local a=s.action
      if choreo and state~='get_hit' and state~='faint' and not m.hit and (Motion.locked(m) or (a and a.active and a.motion and a.motion~='stationary' and a.model==m)) then return end
      if state=='idle' and cinematicEnabled() and Cinematic.celebrating(s,m,phase) then state='happy' end
      setState(m,state,restart)
    end
    local before={}
    if s.stage then for i,m in pairs(s.mons) do before[i]={x=m.x,y=m.y} end end
    if s.double then Doubles.step(s,dt,phase,presentation,basePose,motion,UI.targetCursor and UI.targetCursor(),choreo)
    else Director.step(s,dt,phase,presentation,basePose,motion,choreo and freeMotion or idleExchange) end
    Motion.step(s,dt,phase,setState,advance,choreo,function(i) return battler(st,i) end)
    if not choreo then
      s.exchange=nil;s.doubleExchanges=nil
      for _,m in pairs(s.mons) do m.lift=0 end
    end
    Motion.dodgeStep(s,dt,phase,setState,choreo)
    if s.stage then for i,m in pairs(s.mons) do local p=before[i];if p and not A.segment(p,m,function(x,y)return ar.allowed(m,x,y)end) then m.x,m.y=p.x,p.y end end end
    FX.step(s,dt)
    if always.ballEffects~=false then
      local sw=req('src.core.game3.battle.switch_seq');local step=sw and sw._steps and sw._steps[sw._i]
      local withdrawing
      if step and step.kind=='withdraw' then local d=step.data or {};withdrawing=eventIndex(d.id~=nil and d.id or d.side or 'player') end
      BallFX.step(s,dt,presentation,withdrawing,phase)
    else s.ballFX=nil end
    Cinematic.victory(s,dt,phase,st,cinematicEnabled(),setState,presentation)
    for i,m in pairs(s.mons) do
      local other=s.double and Doubles.opponent(s,i) or s.mons[3-i]
      if other then local dx,dy=other.x-m.x,other.y-m.y;local goal=math.atan2 and math.atan2(dx,dy) or math.atan(dx,dy);local delta=(goal-m.yaw+math.pi)%(2*math.pi)-math.pi;m.yaw=m.yaw+delta*math.min(1,dt*13) end
      if m.rig then m.rig:update(m.fainted and dt*1.8 or dt) else m.clock=m.clock+dt end
    end
  end
  local FORMAT={{'VertexPosition','float',3},{'VertexTexCoord','float',2},{'BillOffset','float',2},{'VertexColor','byte',4}}
  local white
  local function drawIcon(m,floor,send,draw,visualScale,rx,ry,tint)
    local icon=m.icon
    local w,h=icon.w or 32,icon.h or 32
    local iw,ih=icon.image:getDimensions()
    local frames=math.max(1,icon.frames or 1)
    local rate=m.state=='run' and 9 or m.state=='attack' and 8 or 3
    local frame=math.floor(m.clock*rate)%frames
    if m.state=='faint' then frame=0 end
    local size=16
    local bob=0
    if m.state=='run' then bob=math.abs(math.sin(m.clock*math.pi*rate))*.55 end
    if m.state=='attack' then bob=math.sin(math.min(1,m.clock/.32)*math.pi)*.8 end
    if m.state=='get_hit' then bob=math.sin(math.min(1,m.clock/.28)*math.pi)*.65 end
    local shade=m.state=='faint' and .55 or 1
    if m.state=='faint' then size=size*.85 end
    size=size*visualScale*(S.double and .8 or 1)
    shade=math.min(1,shade+(m.pulse or 0)*.3)
    local top=size+bob;local bottom=bob
    local u1,u2=0,w/iw
    local v1,v2=frame*h/ih,(frame+1)*h/ih
    local function v(x,y,u,vv) return {rx or m.x,ry or m.y,floor,u,vv,x,y,shade,shade*(1-(tint or 0)*.85),shade*(1-(tint or 0)*.72),1} end
    local a,b,c,d=v(-size/2,top,u1,v1),v(size/2,top,u2,v1),v(size/2,bottom,u2,v2),v(-size/2,bottom,u1,v2)
    local rows={a,b,c,a,c,d};local mesh=m.meshes[1]
    if not mesh then mesh=lg.newMesh(FORMAT,rows,'triangles','dynamic');m.meshes[1]=mesh else mesh:setVertices(rows) end
    send('uTex',icon.image);draw(mesh)
  end
  local function drawMons(shader,draw)
    local W=world();if not W or not W.flyGroundAt then return end
    local function send(k,v) if not shader.hasUniform or shader:hasUniform(k) then shader:send(k,v) end end
    lg.push('all')
    local ok,err=pcall(function()
      lg.setDepthMode('lequal',true);lg.setColor(1,1,1,1)
      send('uShift',{0,0});send('uTerrain',0);send('uLit',0);send('uActors',1);send('uEdge',0);send('uCutout',.12);send('uOrigin',{0,0});send('uSize',{1,1});send('uLocalUV',1)
      if not white then local data=love.image.newImageData(1,1);data:setPixel(0,0,1,1,1,1);white=lg.newImage(data) end
      for i=1,(S.double and 4 or 2) do local m=S.mons[i];if m then
        local p=presentation(i);if p then m.nativeVisible=p.visible~=false end
        local visible,visualScale,lift=Director.drawInfo(m)
        local tint=0
        if always.ballEffects~=false then local scale;scale,tint=BallFX.model(S,i,m,p);visualScale=visualScale*scale end
        if visible then
        local rx,ry=m.x+(m.motionOffsetX or 0),m.y+(m.motionOffsetY or 0)
        -- Cosmetic offsets may not move a model through the shore or off its
        -- legal battle strip. Keep the stable home on small islands.
        if S.arena.compact then rx,ry=m.home.x,m.home.y
        elseif not S.arena:inside(rx,ry) or not A.segment(m,{x=rx,y=ry},S.arena.legal) then rx,ry=m.x,m.y end
        if S.stage and not A.segment(m,{x=rx,y=ry},function(x,y) return S.arena.allowed(m,x,y) end) then rx,ry=m.x,m.y end
        local floor=W.flyGroundAt(rx,ry)+lift+(m.baseLift or 0);local cs,sn=math.cos(m.yaw),math.sin(m.yaw)
        if m.icon then drawIcon(m,floor,send,draw,visualScale,rx,ry,tint) else
        for pi,part in ipairs(m.rig.parts or {}) do
          local rows={};for i,v in ipairs(part.rows or {}) do local x,y=(v[1]-m.cx)*m.scale*visualScale,(v[3]-m.cz)*m.scale*visualScale;local shade=math.max(.55,math.min(1,(v[6] or 1)+(m.pulse or 0)*.35));rows[i]={rx+x*cs+y*sn,ry-x*sn+y*cs,floor+(v[2]-m.floor)*m.scale*visualScale,v[4] or 0,v[5] or 0,0,0,shade,shade*(1-tint*.85),shade*(1-tint*.72),1} end
          if #rows>0 then local mesh=m.meshes[pi];if not mesh or mesh:getVertexCount()~=#rows then if mesh then mesh:release() end;mesh=lg.newMesh(FORMAT,rows,'triangles','dynamic');m.meshes[pi]=mesh else mesh:setVertices(rows) end;send('uTex',part.texture or part.baseTexture or white);draw(mesh) end
        end
        end
        if S.double and UI.targetCursor and UI.targetCursor()==i-1 then
          -- A native target-selection cursor needs a visible 3D counterpart.
          local top=math.max(16,(m.bodyHeight or 16)*visualScale)+math.sin(S.t*8)*.7
          local function v(x,y) return {rx,ry,floor,0,0,x,y,1,.85,.15,1} end
          local rows={v(-3,top+4),v(3,top+4),v(0,top),v(-3,top+4),v(0,top+7),v(3,top+4)}
          local mark=m.meshes.marker
          if not mark then mark=lg.newMesh(FORMAT,rows,'triangles','dynamic');m.meshes.marker=mark else mark:setVertices(rows) end
          send('uTex',white);draw(mark)
        end
        end
        end
      end
      if always.moveEffects~=false or always.ballEffects~=false then
        local fxOk,fxErr=pcall(function()
          local rows=always.moveEffects~=false and FX.rows(S,W.flyGroundAt) or {}
          if always.ballEffects~=false then
            local ballRows=BallFX.rows(S,W.flyGroundAt,Director.drawInfo);for _,v in ipairs(ballRows) do rows[#rows+1]=v end
          end
          if #rows==0 then return end
          -- Reuse a capacity-sized mesh; grow only when effect complexity increases.
          local capacity=S.fxCapacity or 0
          if not S.fxMesh or capacity<#rows then
            if S.fxMesh then S.fxMesh:release();S.fxMesh=nil end
            capacity=256;while capacity<#rows do capacity=capacity*2 end
            S.fxMesh=lg.newMesh(FORMAT,capacity,'triangles','dynamic');S.fxCapacity=capacity
          end
          S.fxMesh:setVertices(rows,1,#rows);S.fxMesh:setDrawRange(1,#rows)
          lg.setDepthMode('lequal',false);send('uTex',white);send('uActors',0)
          draw(S.fxMesh)
        end)
        if not fxOk then report('3D move effects: '..tostring(fxErr)) end
        lg.setDepthMode('lequal',true);send('uActors',1)
      end
    end)
    pcall(function() send('uLocalUV' ,0);send('uTerrain',0);send('uLit',0);send('uActors',1);send('uEdge',0);send('uCutout',.5);send('uOrigin',{0,0}) end)
    lg.pop();if not ok then error(err,0) end
  end
  -- Render-only trainer heading. +Y is down; GLB yaw = atan2(dx,dy).
  -- Use actual model feet (native tile centre +4 Y), not the battle camera.
  local function trainerHeading(i,p,fallback,actor)
    local mon=S.mons[i]
    if S.double and (not mon or mon.fainted) then mon=S.mons[i<=2 and i+2 or i-2] end
    local h=S.trainerHeadings or {};S.trainerHeadings=h
    local dx,dy=fallback.x,fallback.y
    if mon then
      local tx=mon.x-(p.x+(actor and actor.raiseX or 0))
      local ty=mon.y-(p.y+4+(actor and actor.raiseY or 0))
      if tx*tx+ty*ty>.25 then dx,dy=tx,ty
      elseif h[i] then return h[i].yaw end
    end
    local goal=math.atan2 and math.atan2(dx,dy) or math.atan(dx,dy)
    local now=love.timer.getTime()
    local prev=h[i]
    local yaw=goal
    if prev then
      local dt=math.max(0,math.min(.1,now-prev.time))
      local delta=(goal-prev.yaw+math.pi)%(2*math.pi)-math.pi
      yaw=prev.yaw+delta*(1-math.exp(-dt*18))
    end
    h[i]={yaw=yaw,time=now}
    return yaw
  end
  local function temporaryActor(e,p,f,heading)
    if not e then return function() end end
    local keys={'px','py','cellX','cellY','facing','moving','targetX','targetY','_frlgBattleHeading','_frlgBattleStageLand','visible','hidden','invisible','surfing','surf','biking','fishing','jumping','raiseX','raiseY'};local old={};for _,k in ipairs(keys) do old[k]=e[k] end
    e.px=p.x-8;e.py=p.y-8;e.cellX=math.floor(p.x/16);e.cellY=math.floor(p.y/16);e.facing=f;e.moving=false;e.targetX=e.cellX;e.targetY=e.cellY;e._frlgBattleHeading=heading;if e==P and not (S and S.stage) and C.isWater and not C.isWater(e.cellX,e.cellY) then e.surfing=false;e.surf=false end;if e~=P then e.visible=true;e.hidden=false;e.invisible=false end
    if S and S.lab then e.raiseX=0;e.raiseY=0 end
    if S and S.stage then e._frlgBattleStageLand=true;e.surfing=false;e.surf=false;e.biking=false;e.fishing=false;e.jumping=false;e.raiseX=0;e.raiseY=0 end
    return function() for _,k in ipairs(keys) do e[k]=old[k] end end
  end
  local panel,quad
  local function fullscreen()
    local ph=B._phase
    if ph=='evolving' or ph=='pokedex_reg' or ph=='catch_dex_return' or ph=='catch_naming' then return true end
    for _,n in ipairs({'bag_menu','party_menu','summary_menu','help_system','pokedex','naming'}) do local m=req('src.ui.game3.'..n);if m and m.isOpen and m.isOpen() then return true end end
    return false
  end
  local function render(game,omniActive)
    local W=world();if not W or not W.setBattleView then return false,'V22 Battle Bridge required' end
    if not R.canvas then return false,'native UI canvas unavailable' end
    local cw,ch=R.canvas:getDimensions()
    if cw~=240 or ch~=160 then return false,'unexpected native UI size' end
    if not panel then panel=lg.newCanvas(240,160,{dpiscale=1});panel:setFilter('nearest','nearest');quad=lg.newQuad(0,112,240,48,240,160) end
    -- The native display has already drawn and flushed the battle UI. Do not
    -- run Battle.draw or flush its backgrounds a second time.
    lg.push('all');lg.setCanvas(panel);lg.origin();lg.setShader();lg.clear(0,0,0,0);lg.setColor(1,1,1,1);lg.setBlendMode('replace');lg.draw(R.canvas,0,0);lg.pop()
    local old={worldActive=R.worldActive,uiOpaque=R.uiOpaque,worldOverride=R.worldOverride,surroundState=R.surroundState,paperShade=R.paperShade}
    local ar=S.arena;local restoreP,restoreE,restoreE2;local restoreOthers={}
    local RT=req('src.core.game3.runtime');local session=RT and RT.getSession and RT.getSession()
    local sessionKeys={'x','y','map','facing'};local savedSession={}
    if session then for _,k in ipairs(sessionKeys) do savedSession[k]=session[k] end end
    local oam=req('src.core.game3.oam');local previousLayer
    local drew=false;local drawError;local oldForDraw
    lg.push('all')
    local ok,err=pcall(function()
      if W.setBattleCameraSession then W.setBattleCameraSession(S.camera) end
      local view={cast={},center=ar.center,camera=Cinematic.camera(S,B._phase,cinematicEnabled()),stage=S.stage and Stage.load(S.stage),ground=S.stage and ar.ground,draw=function(shader)
        local yes,why=pcall(drawMons,shader,lg.draw)
        if yes then drew=true else drawError=tostring(why) end
      end}
      W.setBattleView(view)
      R:beginWorldPass();local vw,vh=R:worldViewSize()
      if oam then oam.resetFrame();previousLayer=oam.setLayer('world') end
      local ph=trainerHeading(1,ar.left,{x=ar.dx,y=ar.dy},P)
      restoreP=temporaryActor(P,ar.left,face(math.sin(ph),math.cos(ph)),ph)
      if S.enemy then
        local pos=S.enemyPos or ar.right
        local eh=trainerHeading(2,pos,{x=-ar.dx,y=-ar.dy},S.enemy)
        restoreE=temporaryActor(S.enemy,pos,face(math.sin(eh),math.cos(eh)),eh)
      end
      if S.enemyB then
        local pos=S.enemyBPos or ar.right
        local eh=trainerHeading(4,pos,{x=-ar.dx,y=-ar.dy},S.enemyB)
        restoreE2=temporaryActor(S.enemyB,pos,face(math.sin(eh),math.cos(eh)),eh)
      end
      -- Direct render-only cast. Map-triggered opponents need not have an
      -- atlas sprite or object script. A portrait-only opponent is allowed
      -- on a separate stage, never inserted into the actual map.
      -- Battle.getState is authoritative once the native battle has begun.
      -- The setup snapshot can contain an older or missing scripted trainer ID.
      local live=B.getState()
      local function cast(e,pos,slot,tid)
        if not e and not (S.stage and tid) then return end
        local heading=e and e._frlgBattleHeading or trainerHeading(slot,pos,{x=-ar.dx,y=-ar.dy},nil)
        view.cast[#view.cast+1]={actor=e,slot=slot,trainerId=tid,model=TrainerPair.storyModel(tid),mapId=S.map or Map.current,
          x=pos.x+(e and e.raiseX or 0),y=pos.y+4+(e and e.raiseY or 0),heading=heading}
      end
      if not S.wild then
        cast(S.enemy,S.enemyPos or ar.right,2,(live and live.trainerId) or S.trainerId)
        if S.enemyB then cast(S.enemyB,S.enemyBPos or ar.right,4,(live and live.trainerIdB) or S.trainerIdB) end
      end
      for _,v in ipairs(S.bystanders or {}) do
        restoreOthers[#restoreOthers+1]=temporaryActor(v.actor,v.pos,v.actor.facing,nil)
      end
      lg.origin()
      if S.stage then
        local actors,objects={},{}
        local function actor(e)
          if not e then return end
          local x,y=e.px+8,e.py+12
          actors[#actors+1]={x=x,y=y,z=ar.ground(x,y),lr=1,lg=1,lb=1}
          if e~=P then objects[#objects+1]=e end
        end
        actor(P);actor(S.enemy);actor(S.enemyB)
        oldForDraw=O.forDraw;O.forDraw=function()return objects end
        local ok=W.renderBattleStage(R,view,actors)
        O.forDraw=oldForDraw;oldForDraw=nil
        if not ok then error(W.battleDrawError() or 'stage render failed',0) end
      else
        FV.draw(game,vw,vh,{exchangeCanvas=function(a,b) return R:exchangeWorldCanvas(a,b) end})
      end
      R:endWorldPass()
      if drawError then error(drawError,0) end
      local worldError=W.battleDrawError and W.battleDrawError()
      if worldError then error(worldError,0) end
      if not R.worldOverride then error('3D world pass unavailable',0) end
      if not drew and not S.hasDrawn then error('3D scene did not submit battle actors',0) end
      if drew then S.hasDrawn=true end
      -- The original renderer presents the completed world and transparent UI.
      R.uiOpaque=false;R.surroundState=false;R.paperShade=nil
      lg.setCanvas(R.canvas);lg.origin();lg.setShader();lg.setBlendMode('alpha');lg.clear(0,0,0,0);lg.setColor(1,1,1,1)
      if not omniActive then lg.draw(panel,quad,0,112) end
      local st=B.getState();local H=req('src.core.game3.battle.healthbox')
      if not omniActive and H and UI.statusHUDVisible() then
        if oam then oam.resetFrame();oam.setLayer('ui') end
        if st.double then
          for id=3,0,-1 do local b=battler(st,id+1);if b and not (st.absent and st.absent[id]) then H.draw(id,Anim.shownBattler(id,b),{st=st}) end end
        else H.draw('enemy',Anim.shownBattler('enemy',st.enemy),{});H.draw('player',Anim.shownBattler('player',st.player),{}) end
        if oam then oam.animateSprites('ui');oam.buildOamBuffer();oam.flush('ui') end
      end
    end)
    if oldForDraw then O.forDraw=oldForDraw end
    for i=#restoreOthers,1,-1 do restoreOthers[i]() end
    if restoreE2 then restoreE2() end;if restoreE then restoreE() end;if restoreP then restoreP() end
    if session then for _,k in ipairs(sessionKeys) do session[k]=savedSession[k] end end
    if oam then oam.setLayer(previousLayer) end
    pcall(W.setBattleView,nil);lg.pop()
    if not ok then
      if W.setBattleCameraSession then W.setBattleCameraSession(nil) end
      -- Restore the native UI exactly when the world pass cannot finish.
      R.worldActive=old.worldActive;R.uiOpaque=old.uiOpaque;R.worldOverride=old.worldOverride;R.surroundState=old.surroundState;R.paperShade=old.paperShade
      lg.push('all');lg.setCanvas(R.canvas);lg.origin();lg.setShader();lg.setBlendMode('replace');lg.setColor(1,1,1,1);lg.draw(panel,0,0);lg.pop()
      return false,tostring(err)
    end
    return true
  end
  local function install()
    if installed then return end
    P=req('src.core.game3.player');Map=req('src.core.game3.map');C=req('src.core.game3.collision');O=req('src.core.game3.objects');B=req('src.core.game3.battle');BB=req('src.core.game3.battle_bridge');D=req('src.core.game3.display');R=req('src.render.Renderer');FV=req('src.core.game3.field_view');UI=req('src.core.game3.battle.ui');Anim=req('src.core.game3.battle.anim');Pk=req('src.core.game3.pokemon');Space=req('src.core.game3.scripting.space');Family=req('src.import.gba.family')
    if not (P and Map and C and O and B and BB and D and R and FV and UI and Anim and Pk) then return end
    local start=BB.start;local present=D.present;local update=B.update
    local Moves=req('src.core.game3.battle.moves')
    local SceneGuard=loadLocal('scene_guard.lua')
    SceneGuard.install(req('src.core.game3.battle.anim_seq'),function()
      return S~=nil and B.isActive() and enabled() and
        (always.fightChoreography~=false or always.moveEffects~=false)
    end)
    local function safeVisual(fn,...)
      if not S then return end
      local ok,err=pcall(fn,S,...);if not ok then report('visual event: '..tostring(err)) end
    end
    -- Only the ranged visual wind-up is queued; native sequencer remains in its
    -- normal animation wait and receives the original callback exactly once.
    local rangedPending
    local nativeBusy=Anim.busy
    if nativeBusy then
      Anim.busy=function(...)
        if rangedPending and B.isActive() and B.getState()==rangedPending.state then return true end
        return nativeBusy(...)
      end
    end
    local function pumpRanged(dt)
      local q=rangedPending;if not q then return end
      if not B.isActive() or B.getState()~=q.state then rangedPending=nil;return end
      q.elapsed=q.elapsed+math.max(0,dt or 0)
      local a=q.battle.action
      if S~=q.battle or not a or a.serial~=q.serial or not a.active or a.retreatReady or always.fightChoreography==false or q.elapsed>=1.0 then
        rangedPending=nil
        if S==q.battle and a and a.serial==q.serial then a.retreatReady=true;a.time=0;a.fxDelay=0 end
        q.launch()
      end
    end
    if Anim.launchMove then
      local original=Anim.launchMove
      Anim.launchMove=function(id,opts)
        if not S then return original(id,opts) end
        opts=opts or {};local side=eventIndex(opts.attackerId or opts.attackerSide);local target=eventIndex(opts.targetId or opts.targetSide)
        local move; if Moves and Moves.get then local ok,v=pcall(Moves.get,id);if ok then move=v end end
        move=move or (S.queuedMove and S.queuedMove.move)
        local battle=S;local serial;local ok,err=pcall(function()serial=(battle.double and Doubles.begin or Director.begin)(battle,side,target,move,opts.miss);if serial and always.fightChoreography~=false then Motion.begin(battle,id,move,opts) end end)
        if not ok then report('move presentation: '..tostring(err)) end
        local copy={};for k,v in pairs(opts) do copy[k]=v end
        copy.onEnd=function(...)
          if S==battle and serial then safeVisual(Motion.finish,serial);safeVisual(Director.finish,serial);safeVisual(FX.finish,serial) end
          if opts.onEnd then return opts.onEnd(...) end
        end
        local function launch()
          if S==battle and serial then safeVisual(Motion.prepareLaunch) end
          if S==battle and always.moveEffects~=false and side then safeVisual(FX.begin,id,move,side,target,opts) end
          if S==battle and serial and always.fightChoreography~=false then safeVisual(Motion.launch) end
          return original(id,copy)
        end
        local a=battle.action
        if nativeBusy and ok and serial and a and a.serial==serial and a.motion=='ranged' and a.retreat and not a.charge and not a.retreatReady then
          if battle.moveFX and not (battle.moveFX.active and battle.moveFX.active.passThrough) then battle.moveFX.active=nil end
          rangedPending={battle=battle,state=B.getState(),serial=serial,elapsed=0,launch=launch}
          return true
        end
        return launch()
      end
    end
    -- Native intro, switch and generic send-out sequences share ballOpen.
    -- Never delay or replace the native animation or completion callback.
    if Anim.ballOpen then
      local original=Anim.ballOpen
      Anim.ballOpen=function(key,...)
        if S and always.ballEffects~=false then local i=eventIndex(key);if i then safeVisual(BallFX.open,i,cinematicEnabled() and not S.cinematicSkipped and (B._phase=='intro' or B._phase=='startfx')) end end
        return original(key,...)
      end
    end
    if Anim.blinkMon then
      local original=Anim.blinkMon
      Anim.blinkMon=function(key,opts)
        local i=eventIndex(key);if i then safeVisual(S and S.double and Doubles.impact or Director.impact,i,nil,'blink');safeVisual(FX.hit,i,'blink') end
        return original(key,opts)
      end
    end
    if Anim.tweenHp then
      local original=Anim.tweenHp
      Anim.tweenHp=function(key,from,to,max,opts)
        local i=eventIndex(key);local f,t=tonumber(from),tonumber(to)
        if i and f and t and f>t then safeVisual(S and S.double and Doubles.impact or Director.impact,i,f-t,'hp');safeVisual(FX.hit,i,'hp') end
        return original(key,from,to,max,opts)
      end
    end
    if Anim.faintMon then
      local original=Anim.faintMon
      Anim.faintMon=function(key,opts)
        local i=eventIndex(key or 'enemy');if i then safeVisual(S and S.double and Doubles.faint or Director.faint,i) end
        return original(key,opts)
      end
    end

    local nativeFlat=D.presentFlat;local nativeCanvas=D.presentCanvas
    local inPresent=false;local actualDisplay=false;local visualReason=nil
    local function labBattle()
      local W=world();return W and W.oakLabNow and W.oakLabNow() or false
    end
    local function nativeTowerWild(wild)
      if not wild then return false end
      local d=Map and Map.currentDef and Map.currentDef()
      local zone=mod.exports.storyMapKind and mod.exports.storyMapKind(Map.current,d)
      return zone=='ghost' or zone=='tower'
    end
    local function eligible(foe,opts)
      if nativeTowerWild(opts.wild) then return false end
      return enabled() and not (opts.link or opts.spectate or opts.autoFight or opts.headless or ((opts.firstBattle or opts.firstBattleKind) and not labBattle()) or opts.oldManTutorial or opts.tutorialKind or opts.safari or (foe and (foe.link or foe.oldManTutorial)))
    end
    local function tryPlan(wild,double,trainerId,trainerIdB)
      local ok,s,reason=pcall(plan,wild,double,trainerId,trainerIdB)
      if not ok then report('arena setup error: '..tostring(s));return false end
      if not s then report('arena deferred: '..tostring(reason));return false end
      S=s;lastReport=nil;mod.log:info('Overworld arena active (%s, %.1fpx)',wild and 'wild' or 'trainer',s.arena.span);return true
    end
    local function fromState()
      if not enabled() or not B.isActive() then return false end
      local st=B.getState();if not st or st.link or st.safari or nativeTowerWild(st.wild) then return false end
      local k=st.kinds or {}
      if ((k.firstBattle or st.firstBattle) and not labBattle()) or k.tutorial or k.link or k.safari then return false end
      if pending and pending.skip then return false end
      -- Prefer the encounter snapshot, but permit recovery after an ordinary
      -- native battle transition when the world wasn't ready at start.
      if pending and pending.map~=Map.current then return false end
      return tryPlan(st.wild==true,st.double==true,(pending and pending.trainerId) or st.trainerId,st.trainerIdB or (pending and pending.trainerIdB))
    end
    BB.start=function(owner,game,foe,opts)
      opts=opts or {};if B.isActive() then return start(owner,game,foe,opts) end
      clear();lastReport=nil
      pending={map=Map.current,skip=not eligible(foe,opts),trainerId=opts.trainerId or (foe and foe.trainerId),trainerIdB=opts.trainerIdB}
      if pending.skip or not tryPlan(opts.wild==true,not opts.wild and not not (opts.double or opts.twoOpponents or (foe and foe.doubleBattle)),pending.trainerId,pending.trainerIdB) then return start(owner,game,foe,opts) end
      local copy={};for k,v in pairs(opts) do copy[k]=v end;copy.fade=false
      local r1,r2=start(owner,game,foe,copy)
      if not r1 then clear();pending=nil end
      return r1,r2
    end
    mod.events:on('battle.started',function(e)
      if S and e and (e.double==true)~=S.double then clear() end
      local st=B.getState()
      if S and st and not S.wild and not S.hasDrawn and (not S.enemy or not S.trainerId) and st.trainerId then
        local ok,updated=pcall(plan,false,st.double==true,st.trainerId,st.trainerIdB)
        if ok and updated and (updated.enemy or updated.stage) then clear();S=updated end
      end
      if S and st and st.double and not S.wild and not S.hasDrawn and st.trainerIdB and not S.enemyB then
        local ok,updated=pcall(plan,false,true,st.trainerId or S.trainerId,st.trainerIdB)
        if ok and updated and updated.enemyB then clear();S=updated end
      end
      if not S and e and e.kind~='link' then fromState() end
    end)
    local function ensureModels()
      local ok,yes=pcall(matchModels)
      if ok and yes then return true end
      report('model setup: '..tostring(yes))
      -- Retry without Ranch rigs; ROM icons remain independently available.
      for _,m in pairs(S.mons) do release(m) end
      S.mons={};S.iconsOnly=true
      ok,yes=pcall(matchModels)
      if not ok or not yes then report('ROM icon setup: '..tostring(yes));return false end
      return true
    end
    local function ensureArena()
      if S then return Map.current==S.map end
      local now=love.timer.getTime()
      if not pending then pending={map=Map.current} end
      if not pending.lastTry or now-pending.lastTry>0.5 then pending.lastTry=now;fromState() end
      return S~=nil and Map.current==S.map
    end
    -- Own the actual Gen 3 Display.present entry during ordinary encounters.
    -- Capture the engine's genuine, fully composited 240x160 battle UI from
    -- presentFlat -> presentCanvas.  This path exists even when planesBroken
    -- is true; it does not depend on the original renderer calling endFrame.
    local function prepareNativeCanvas(game,canvas)
      if not R.canvas then R:init() end
      R:setUISize(240,160)
      local opts=(game and game.options) or {}
      R.uiCentered=opts.uiLayout~='dynamic';R.uiFill=false;R.uiWorldHold=false
      R.battleDim=nil;R.extendedWorldBand=false
      local Palette=req('src.render.PaletteFX')
      if Palette then
        if Palette.mode~='gbc' and Palette.setMode then Palette.setMode('gbc') end
        if Palette.setCustomRamp then pcall(Palette.setCustomRamp,nil) end
      end
      R:beginFrame(false)
      lg.push('all');lg.setCanvas(R.canvas);lg.origin();lg.setShader();lg.setColor(1,1,1,1);lg.setBlendMode('replace');lg.draw(canvas,0,0);lg.pop()
    end
    local Dock=loadLocal('dock.lua')
    local Omni=loadLocal('omni_compat.lua')(Dock)
    local function drawResult(game,canvas)
      prepareNativeCanvas(game,canvas)
      local omni=Omni.active(game,host('omni_ui')~=nil)
      local ok,why=render(game,omni~=nil)
      if not ok then return false,why end
      local runtime=req('src.mods.Runtime');local zones
      if runtime and runtime.wantsHook and runtime.wantsHook('render.zones') then
        zones=runtime.call('render.zones',function(_,z)return z end,game,nil)
      end
      local responsive=always.responsiveHUD~=false
      local function finish() R:endFrame(zones,nil,{generation=3}) end
      if omni then
        local state=B.getState()
        Omni.arm(omni,lg,responsive,state,UI,report,function()
          return enabled() and always.responsiveHUD~=false and B.isActive() and B.getState()==state and S~=nil and not fullscreen()
        end)
        finish()
      else
        Dock.present(R,lg,game,finish,responsive,B.getState(),Anim,UI)
      end
      return true
    end
    local function failure(reason)
      Omni.disarm()
      local W=world();if W and W.setBattleCameraSession then W.setBattleCameraSession(nil) end
      visualReason=tostring(reason or 'overworld presentation unavailable');report(visualReason)
      if S then
        if not S.stage then
          local ok,fallback=pcall(stagePlan,S.wild,S.double,S.trainerId,S.trainerIdB)
          if ok and fallback then
            local old=S;S=fallback;S.mons=old.mons;S.t=old.t;S.phase=old.phase;S.phaseTime=old.phaseTime
            S.cinematicSkipped=true;S.iconsOnly=old.iconsOnly
            for i,m in pairs(S.mons) do local p,class=S.arena.spawn(i,m.id);m.x,m.y=p.x,p.y;m.home=p;m.locomotion=class;m.baseLift=S.arena.altitude(m);m.motionOffsetX=0;m.motionOffsetY=0;m.lift=0;m.specialPose=nil end
            if old.fxMesh then pcall(old.fxMesh.release,old.fxMesh) end
            return
          end
        end
        if not S.iconsOnly then for _,m in pairs(S.mons) do release(m) end;S.mons={};S.iconsOnly=true end
        S.retryAt=love.timer.getTime()+.4
      end
    end
    D.present=function(game,w,h)
      if not inPresent then Omni.disarm() end
      if inPresent or not B.isActive() or not enabled() then
        if not B.isActive() or not enabled() then local W=world();if W and W.setBattleCameraSession then W.setBattleCameraSession(nil) end;actualDisplay=false;visualReason=nil end
        return present(game,w,h)
      end
      if nativeTowerWild(B.getState() and B.getState().wild) then actualDisplay=false;visualReason=nil;return present(game,w,h) end
      actualDisplay=true
      local ok,ready,why=pcall(function()
        if fullscreen() then local W=world();if W and W.setBattleCameraSession then W.setBattleCameraSession(nil) end;visualReason=nil;return false,'native full-screen menu' end
        if not ensureArena() then return false,lastReport or 'arena unavailable' end
        if S.retryAt and love.timer.getTime()<S.retryAt then return false,'retry pending' end
        if not next(S.mons) then
          if not ensureModels() then return false,lastReport or 'ROM icons unavailable' end
        end
        if not nativeFlat or not nativeCanvas then return false,'engine display API differs' end
        return true
      end)
      if not ok or not ready then
        if why~='native full-screen menu' and why~='retry pending' then failure(ok and why or ready) end
        return present(game,w,h)
      end
      inPresent=true
      local intercepted=false
      D.presentCanvas=function(g,canvas,ww,hh,worldActive)
        intercepted=true
        local ok,success,reason=pcall(drawResult,g,canvas)
        if ok and success then visualReason=nil;return true end
        failure(ok and reason or success)
        -- Native canvas was not edited: preserve the original battle if the
        -- GPU/bridge rejected this frame.  Avoid drawing the battle UI twice.
        lg.setCanvas();lg.setShader();lg.origin()
        return nativeCanvas(g,canvas,ww,hh,worldActive)
      end
      local success,result=pcall(nativeFlat,game,w,h)
      D.presentCanvas=nativeCanvas;inPresent=false
      if not success or not intercepted then
        failure(success and 'native canvas handoff not reached' or result)
        lg.setCanvas();lg.setShader();lg.origin()
        return present(game,w,h)
      end
      return result
    end
    -- A real failure is visible on either rendering path, after composition.
    -- Also covers another mod replacing Display.present after this one loaded.
    mod.hooks:wrap('render.hud',function(next,game,vp)
      local result=next(game,vp)
      if B.isActive() and enabled() and not nativeTowerWild(B.getState() and B.getState().wild) then
        local msg=visualReason
        if not actualDisplay then msg='native display hook not reached' end
        if msg then pcall(function()
          lg.push('all');lg.origin();lg.setShader();lg.setScissor()
          local x=vp and vp.gameX or 0;local y=vp and vp.gameY or 0
          local width=math.max(120,vp and vp.gameWidth or lg.getWidth())
          local str='OW battle V27: '..msg:sub(1,140)
          local f=lg.getFont();local _,lines=f:getWrap(str,width-8)
          local h=math.max(20,#lines*f:getHeight()+6)
          lg.setColor(0,0,0,.9);lg.rectangle('fill',x,y,width,h)
          lg.setColor(1,.82,.45,1);lg.printf(str,x+4,y+3,width-8,'left');lg.pop()
        end) end
      end
      return result
    end)
    B.update=function(dt,game)
      local r=update(dt,game)
      if S then
        if B.isActive() then
          if next(S.mons) then
            local ok,err=pcall(choreography,dt)
            if not ok or S.failed then
              report('animation retry: '..tostring(err));for _,m in pairs(S.mons) do release(m) end;S.mons={};S.iconsOnly=true;S.failed=false
            end
          end
        else clear();pending=nil end
      elseif not B.isActive() and pending and pending.map~=Map.current then pending=nil end
      pumpRanged(dt)
      return r
    end
    installed=true
    mod.log:info('FRLG overworld battle V27 direct Display.present handoff installed')
  end
  mod.events:on('game.ready',install)
  mod.events:on('battle.ended',function() clear();pending=nil;lastReport=nil end)
  mod.events:on('save.loaded',function() clear();pending=nil end)
  mod.events:on('save.created',function() clear();pending=nil end)
  -- Resolution events are metadata only. The native playback hooks above own timing.
  mod.events:on('battle.move_used',function(e) if S and e then S.queuedMove=e;S.exchange=nil end end)
  mod.hooks:wrap('input.step',function(next,game,dt)
    if not installed then install() end
    if S and B and B.isActive() and (B._phase=='intro' or B._phase=='startfx') then
      local inp=game and game.input
      for _,btn in ipairs(inp and inp.pressQueue or {}) do if btn=='a' then Cinematic.skip(S);break end end
    end
    return next(game,dt) -- do not consume the native confirm event
  end)
  install()
end
