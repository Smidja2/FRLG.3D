-- FRLG boot cinematics. Only replace drawing; native tasks, input and audio own timing.
local mod=...
local g=love.graphics
local mathpi=math.pi
local sin,cos,min,max=math.sin,math.cos,math.min,math.max
local function clamp(x,a,b) return max(a,min(b,x)) end
local function u16(s,i) local a,b=s:byte(i,i+1);return a+b*256 end
local function u32(s,i) local a,b,c,d=s:byte(i,i+3);return a+b*256+c*65536+d*16777216 end
local function s32(s,i) local n=u32(s,i);return (n>=2147483648 and n-4294967296 or n)/1e6 end
local function loadLocal(path,...)
  return assert((loadstring or load)(assert(mod:read(path)),'@'..path))(...)
end
local animator=loadLocal('assets/runtime/animation_engine.lua',mod,loadLocal)
local depthRenderer=loadLocal('selection/depth_models.lua')
local stage=loadLocal('selection/intro_stage.lua',mod,depthRenderer,loadLocal)
local labels=loadLocal('selection/scene_labels.lua',mod)
local models,rigs={},{}
local presentation=nil
local sceneHD
local function releaseRig(id)
  local r=rigs[id];if not r then return end
  for _,part in pairs(r.parts or {}) do if part.mesh and part.mesh.release then pcall(part.mesh.release,part.mesh) end end
  if r.rig and r.rig.release then pcall(r.rig.release,r.rig) end
  rigs[id]=nil
end
local function staticModel(key)
  if models[key] then return models[key] end
  local b=assert(mod:read('assets/render/'..key..'_rest.bin'))
  local n,m=u32(b,1),u32(b,5)
  assert(n>0 and m>0 and m%3==0 and #b==8+n*24+m*2,'invalid model '..key)
  local base,faces={},{}
  local lo,hi=math.huge,-math.huge
  local lx,hx,lz,hz=math.huge,-math.huge,math.huge,-math.huge
  for j=1,n do
    local p={};for k=1,6 do p[k]=s32(b,9+(j-1)*24+(k-1)*4) end
    lo,hi=min(lo,p[2]),max(hi,p[2]);lx,hx=min(lx,p[1]),max(hx,p[1]);lz,hz=min(lz,p[3]),max(hz,p[3]);base[j]=p
  end
  for j=1,m,3 do
    local at=9+n*24+(j-1)*2
    local f={u16(b,at),u16(b,at+2),u16(b,at+4)}
    assert(f[1]>=1 and f[1]<=n and f[2]>=1 and f[2]<=n and f[3]>=1 and f[3]<=n)
    faces[#faces+1]=f
  end
  local tex=assert(mod.assets:image('assets/textures/'..key..'.png'))
  local mesh=g.newMesh(n,'triangles','dynamic');mesh:setTexture(tex)
  local model={base=base,faces=faces,mesh=mesh,tex=tex,low=lo,height=max(.001,hi-lo),cx=(lx+hx)/2,cz=(lz+hz)/2,key=key}
  models[key]=model;return model
end
local function ranch(id)
  if rigs[id] then return rigs[id] end
  local host=mod.find and mod.find('RANCH_FIRE_RED_MODELS');local api=host and host.exports and host.exports.ranch_models
  if not(api and type(api.newRig)=='function') then return end
  local b=api.newRig(id);if not(b and b.rig) then return end
  local r=b.rig
  local lo,hi=math.huge,-math.huge;local lx,hx,lz,hz=math.huge,-math.huge,math.huge,-math.huge
  for _,p in ipairs(r.parts or {}) do for _,v in ipairs(p.rows or {}) do
    lx,hx=min(lx,v[1]),max(hx,v[1]);lo,hi=min(lo,v[2]),max(hi,v[2]);lz,hz=min(lz,v[3]),max(hz,v[3])
  end end
  if hi<=lo then if r.release then pcall(r.release,r) end;return end
  local q={rig=r,model=b.model,parts={},low=lo,height=hi-lo,width=max(hx-lx,hz-lz),cx=(lx+hx)/2,cz=(lz+hz)/2}
  rigs[id]=q;return q
end
-- Perspective projection with a shared depth buffer for every material.
local function drawParts(parts,owner,x,y,h,yaw,alpha,fx,vertical,lean,groundPose)
  local c,s=cos(yaw),sin(yaw);local scale=h/owner.height
  local pitch=math.rad(7);local cp,sp=cos(pitch),sin(pitch)
  local distance=max(95,h*2.7)
  local floor=owner.low
  if groundPose then
    floor=math.huge
    for _,p in ipairs(parts) do for _,v in ipairs(p.pos or p.base) do floor=min(floor,v[2]) end end
    if floor==math.huge then floor=owner.low end
  end
  local shade=clamp(tonumber(fx and fx.y) or 0,0,16)/16
  local color=fx and fx.color or {0,0,0};local rgb={}
  for k=1,3 do rgb[k]=(tonumber(color[k]) or 0)/31 end
  local render={}
  for _,p in ipairs(parts) do
    local verts={};local mean=0
    for j,v in ipairs(p.pos or p.base) do
      local xx=(v[1]-owner.cx)*scale;local yy=(v[2]-floor)*scale*(vertical or 1);local zz=(v[3]-owner.cz)*scale
      local px=xx*c+zz*s+(lean or 0)*yy;local pz=-xx*s+zz*c
      local d=max(5,distance-pz*cp-yy*sp);local f=distance/d
      local uv=p.base[j];local l=clamp(.18+(uv[6] or 1)*.82,.22,1)
      verts[j]={x+px*f,y+(-yy*cp+pz*sp)*f,uv[4],uv[5],l*(1-shade)+rgb[1]*shade,l*(1-shade)+rgb[2]*shade,l*(1-shade)+rgb[3]*shade,1,d}
      mean=mean+d
    end
    render[#render+1]={key=p,verts=verts,faces=p.faces,tex=p.tex,translucent=p.translucent,depth=mean/max(1,#verts)}
  end
  return depthRenderer.draw(render,3,alpha,owner)
end
local function shadow(x,y,w,h,a)
  g.setColor(.12,.13,.17,a or .20);g.ellipse('fill',x,y,w,h)
  g.setColor(.12,.13,.17,(a or .20)*.48);g.ellipse('fill',x,y,w*.64,h*.64)
end
local function drawStatic(key,x,y,h,yaw,t,alpha,fx,vertical,lean)
  local m=staticModel(key);local pos
  if key=='oak' or key=='red' then
    local ok,v=pcall(animator.evaluate,key,'Breathing',t*(key=='oak' and .48 or .65));if ok and type(v)=='table' and #v==#m.base then pos=v end
  end
  m.pos=pos or m.base
  return drawParts({m},m,x,y,h,yaw,alpha,fx,vertical,lean,true)
end
local function drawPokemon(id,fallback,x,y,h,yaw,t,state,alpha,fx,vertical,lean)
  local ok,r=pcall(ranch,id)
  if ok and r then
    local success,drawn=pcall(function()
      if r.state~=state then r.rig:setState(state);r.state=state end
      local dt=r.last and clamp(t-r.last,0,.06) or 0;r.last=t
      r.rig:update(dt);r.rig:skin(0)
      local parts={}
      for j,p in ipairs(r.rig.parts or {}) do
        local rows=p.rows
        if rows and #rows>=3 and #rows%3==0 and p.texture then
          local m=r.parts[j]
          if not m or m.n~=#rows then
            if m and m.mesh.release then m.mesh:release() end
            local mesh=g.newMesh(#rows,'triangles','dynamic');local faces={};for i=1,#rows,3 do faces[#faces+1]={i,i+1,i+2} end
            m={mesh=mesh,faces=faces,n=#rows};r.parts[j]=m
          end
          m.base=rows;m.tex=p.texture;m.translucent=p.translucent==true;m.mesh:setTexture(p.texture);parts[#parts+1]=m
        end
      end
      return drawParts(parts,r,x,y,h,yaw,alpha,fx,vertical,lean,true)
    end)
    if success and drawn then return true end
  end
  if fallback then return drawStatic(fallback,x,y,h,yaw,t,alpha,fx,vertical,lean) end
  return false
end
-- Offscreen composition makes failure atomic: vanilla is drawn if any resource fails.
local canvas
local renderScale=3
local function renderLayer(fn,probeOnly)
  g.push('all')
  local ok,result=pcall(function()
    if not canvas then canvas=g.newCanvas(240*renderScale,160*renderScale,{format='rgba8',dpiscale=1});canvas:setFilter('linear','linear') end
    g.setCanvas(canvas);g.origin();g.scale(renderScale,renderScale);g.setScissor();g.setShader();g.setDepthMode();g.setBlendMode('alpha');g.clear(0,0,0,0)
    return fn()
  end)
  g.pop()
  if not ok or not result then return false end
  if probeOnly then return true end
  g.push('all');g.setShader();g.setColor(1,1,1,1);g.setBlendMode('alpha','premultiplied');g.draw(canvas,0,0,0,1/renderScale,1/renderScale);g.pop();return true
end
local function fadeFx(scene,slot) return scene.pal and scene.pal:fx(slot) end
local function sceneTime(scene) return (scene.frames or 0)/59.7275 end
local function isBall(scene,s)
  if not s.image then return false end
  -- Match only actual ball assets in the native Oak section, not other OAM.
  for name,img in pairs(scene.assets or {}) do
    if type(name)=='string' and img==s.image then
      local k=name:lower():gsub('[^a-z]','')
      if k:find('pokeball',1,true) or k=='ball' or k:match('^ball') then return true end
    end
  end
  return false
end
local function installOak()
  local Scene=require('src.ui.game3.new_game_scene');local Oam=require('src.core.game3.oam')
  if Scene._frlgIntro3d or type(Scene.drawPic)~='function' or type(Scene.drawSprites)~='function' then return end
  local pic,sprites=Scene.drawPic,Scene.drawSprites
  Scene.drawPic=function(self,...)
    local p=self.pic
    if self.section=='oak' and p and p.image and p.image==self.assets.oakSprite and not p.hidden and self.bgVisible[2] and not self.bg2Affine then
      local a=self.bld and self.bld.pic and self.bldAlpha
      -- Pic layer is the native fade's EVA contribution.
      local alpha=a and clamp((a.eva or 16)/16,0,1) or 1
      local x=120-(self.bg2X or 0);local _,height=p.image:getDimensions()
      local h=clamp(height*.86,48,84)
      if renderLayer(function()
        if alpha>=.99 and not stage.lab() then return false end
        local foot=min(112,16+height)
        shadow(x,foot,13,3,.30*alpha)
        return drawStatic('oak',x,foot,h,0,sceneTime(self),alpha,fadeFx(self,p.slot))
      end) then return end
    end
    return pic(self,...)
  end
  Scene.drawSprites=function(self,priority,...)
    if self.section~='oak' or not self.assets.nidoranFront or not Oam._buffer then return sprites(self,priority,...) end
    for _,s in ipairs(Oam._buffer) do
      if (s.oam.priority or 0)==priority then
        if s.image==self.assets.nidoranFront and not s.invisible then
          local q=clamp(tonumber(s.affineScale) or 1,0,1.8)
          local x=(s.x or 96)+(s.x2 or 0);local y=(s.y or 96)+(s.y2 or 0)
          if q>.02 then
            local h=25*q
            -- Share Oak's ground line; preserve native release/hop offsets.
            local _,oakHeight=self.assets.oakSprite:getDimensions()
            local floor=min(112,16+oakHeight)
            local foot=floor+min(0,tonumber(s.y2) or 0)
            if not renderLayer(function()
              if q>.30 then shadow(x,floor,8*q,2.5*q,.21*q) end
              return drawPokemon(29,'pokemon_nidoran_f',x,foot,h,0,sceneTime(self),'idle',1,s.fx)
            end) then Oam.flushOne(s) end
          end
        elseif isBall(self,s) and not s.invisible then
          local q=clamp(tonumber(s.affineScale) or 1,0,1.8)
          local x=(s.x or 120)+(s.x2 or 0);local y=(s.y or 96)+(s.y2 or 0)
          local h=clamp(tonumber(s.height) or 10,6,16)*q
          if q>.02 and not renderLayer(function()
            return drawStatic('pokeball',x,y+h*.5,h,sceneTime(self)*4,sceneTime(self),1,s.fx)
          end) then Oam.flushOne(s) end
        else Oam.flushOne(s) end
      end
    end
  end
  if type(Scene.draw)=='function' then
    local oldDraw=Scene.draw
    Scene.draw=function(self,...)
      presentation=nil
      local p=self.pic
      local stable=self.section=='oak' and not self.naming and p and p.image==self.assets.oakSprite and not p.hidden and self.bgVisible[2] and not self.bg2Affine and not(self.win and self.win.menu) and not(self.bld and (self.bld.pic or self.bld.bg0))
      if not stable then return oldDraw(self,...) end
      g.push('all')
      local ok=pcall(function()
        if not sceneHD then sceneHD=g.newCanvas(720,480,{format='rgba8',dpiscale=1});sceneHD:setFilter('linear','linear') end
        g.setCanvas(sceneHD);g.origin();g.scale(3,3);g.setScissor();g.setShader();g.setDepthMode();g.setBlendMode('alpha');g.clear(0,0,0,1)
        oldDraw(self)
      end)
      g.pop()
      if not ok then return oldDraw(self,...) end
      g.push('all');g.setShader();g.setColor(1,1,1,1);g.setBlendMode('alpha','premultiplied');g.draw(sceneHD,0,0,0,1/3,1/3);g.pop()
      presentation={owner=self,frame=self.frames,canvas=sceneHD,kind='oak'}
    end
  end
  Scene._frlgIntro3d=true
end
local function battlefield(t,close)
  return stage.forest()
end
local function movieDraw(self)
  local p=self.ptr;local cb=p and p.cb
  if self.blackout or self.isDone or self.phase~='intro' or not cb then return false end
  local close=cb=='Scene2';local entry=cb=='Scene3_Entrance';local fight=cb=='Scene3_Fight'
  if not(close or entry or fight) then return false end
  -- Both species must be available; never substitute the wrong monster for Gengar.
  if self._frlgMovieVanilla then return false end
  if not ranch(94) then self._frlgMovieVanilla=true;return false end
  local t=sceneTime(self)
  local state=p.state or 0
  local stamp=cb..':'..state
  if self._frlgBeat~=stamp then self._frlgBeat=stamp;self._frlgBeatStart=self.frames or 0 end
  if fight and state>=10 and state<=13 then
    self._frlgChargeStart=self._frlgChargeStart or (self.frames or 0)
  else self._frlgChargeStart=nil end
  local elapsed=max(0,(self.frames or 0)-(self._frlgBeatStart or 0))
  local function ease(q) q=clamp(q,0,1);return q*q*(3-2*q) end
  local function pulse(q) return sin(mathpi*clamp(q,0,1)) end
  local n=self.nido
  local gx,gy,nx,ny=62,114,177,119
  local gh,nh=53,37
  local ga,na='idle','idle';local nv,gv=1,1;local gl,nl=0,0
  local gyaw,nyaw=mathpi*.36,-mathpi*.37
  local ghup,nhup=0,0;local slash,impact=0,0;local camera=1;local cameraX=120
  if close then
    local q=ease(elapsed/28)
    camera=1.10+.17*q;cameraX=120+sin(t*.75)*6
    gyaw=mathpi*.27;nyaw=-mathpi*.29
    if state>=5 then camera=1.26+.10*q end
  elseif entry then
    local q=ease((p.timer or 0)/52)
    gx=62-100*(1-q);nx=177+94*(1-q);na='run';ga='walk'
    nhup=2*math.abs(sin(t*13))* (1-q);ghup=2*math.abs(sin(t*9))*(1-q)
  elseif fight then
    if n then nx=clamp((n.x or 177)+(n.x2 or 0),88,208);nhup=max(0,-(n.y2 or 0)) end
    if state==2 then na='angry';nv=1+.035*pulse(elapsed/30) end
    if state==3 then ga='angry';gx=gx-9*ease(elapsed/30);gl=-.07 end
    if state==4 then
      -- Wind-up, then cross the gap on the actual native attack beat.
      if elapsed<15 then gx=62-9*ease(elapsed/15);ga='angry';gl=-.10
      else local q=ease((elapsed-15)/15);gx=53+76*q;ghup=8*pulse(q);ga='attack';gl=.14;slash=ease((elapsed-24)/7) end
    end
    if state==5 then
      local q=ease(elapsed/16);gx=129-67*q;ga='attack';na='get_hit';nhup=max(nhup,7*pulse(elapsed/18));nv=1-.13*pulse(elapsed/20);impact=1-clamp(elapsed/12,0,1);slash=1-clamp(elapsed/9,0,1)
      camera=1+.07*impact;cameraX=140
    end
    if state==7 or state==8 then na='jump';nhup=max(nhup,6*pulse(elapsed/18));nl=-.04 end
    if state==9 then na='angry';nv=1-.16*ease(elapsed/20);nl=-.08 end
    if state>=10 and state<=12 then
      local charge=max(0,(self.frames or 0)-(self._frlgChargeStart or (self.frames or 0)))
      na=charge<22 and 'angry' or 'attack';nl=-.14
      nx=min(nx,177-61*ease((charge-22)/36));nhup=max(nhup,18*pulse((charge-22)/36))
      ga='angry';gx=62-8*ease(charge/60);camera=1+.12*ease(charge/42);cameraX=110
    end
    if state==13 then nx=min(nx,116);gx=54;na='attack';ga='angry';camera=1.12+1.0*ease((p.timer or elapsed)/8);cameraX=110 end
  end
  local function zoom(x,y,h) return 120+(x-cameraX)*camera,115+(y-115)*camera,h*camera end
  gx,gy,gh=zoom(gx,gy,gh);nx,ny,nh=zoom(nx,ny,nh)
  ghup,nhup=ghup*camera,nhup*camera
  local y0=self.win1 and self.win1.y0 or 0;local y1=self.win1 and self.win1.y1 or 160
  local shown=renderLayer(function()
    g.setColor(0,0,0,1);g.rectangle('fill',0,0,240,160);g.setScissor(0,max(0,y0)*renderScale,240*renderScale,max(0,min(160,y1)-max(0,y0))*renderScale)
    if fight and state>=14 then
      local fx=fadeFx(self,1);local f=state>=15 and 0 or 1-clamp(tonumber(fx and fx.y) or 0,0,16)/16
      g.setColor(f,f,f,1);g.rectangle('fill',0,0,240,160);g.setScissor();return true
    end
    if not battlefield(t,close) then return false end
    shadow(gx,gy,22*camera,5*camera,.40/(1+ghup*.04));shadow(nx,ny,18*camera,4*camera,.38/(1+nhup*.04))
    if not drawPokemon(94,nil,gx,gy-ghup,gh,gyaw,t,ga,1,nil,gv,gl) then return false end
    if not drawPokemon(33,'pokemon_nidorino',nx,ny-nhup,nh,nyaw,t,na,1,nil,nv,nl) then return false end
    if slash>0 then
      g.setLineWidth(1.5);g.setColor(.96,.90,1,.85*slash)
      for i=0,2 do g.line(nx-24+i*6,ny-37,nx-11+i*6,ny-16) end
    end
    if impact>0 then
      for i=0,7 do local a=i*mathpi/4;g.setColor(.84,.78,.55,.5*impact);g.circle('fill',nx+cos(a)*(8+15*(1-impact)),ny+sin(a)*5,1.5+i%2) end
    end
    local fx=fadeFx(self,1);local f=clamp(tonumber(fx and fx.y) or 0,0,16)/16
    if f>0 then local col=fx.color or {0,0,0};g.setColor((col[1] or 0)/31,(col[2] or 0)/31,(col[3] or 0)/31,f);g.rectangle('fill',0,0,240,160) end
    g.setScissor();return true
  end)
  if not shown then self._frlgMovieVanilla=true else presentation={owner=self,frame=self.frames,canvas=canvas,kind='movie'} end
  return shown
end
local function installMovie()
  local Movie=require('src.ui.game3.intro_movie')
  if Movie._frlgIntro3d or type(Movie.draw)~='function' then return end
  local draw=Movie.draw
  Movie.draw=function(self,...)
    presentation=nil
    local ok,shown=pcall(movieDraw,self)
    if ok and shown then return end
    if not ok then self._frlgMovieVanilla=true end
    return draw(self,...)
  end
  Movie._frlgIntro3d=true
end
-- Custom title presentation, leaving the host's save/menu, timer and RNG code intact.
-- National Pokédex through Generation III, independent of installed pack size.
local titlePool={}
for id=1,386 do titlePool[id]=id end
-- The native title's VBlank counter belongs to its animation state machine.
-- Never use it as an elapsed showcase clock: native resets/wraps must not
-- freeze the chosen species. Wall time is independent of draw/update cadence.
local function titleClock(T)
  local wall=love.timer and love.timer.getTime
  if type(wall)=='function' then
    local ok,t=pcall(wall)
    if ok and type(t)=='number' and t==t then
      if not T._frlgClockStart then T._frlgClockStart=t end
      return max(T._frlgClock or 0,(t-T._frlgClockStart)*59.7275)
    end
  end
  return T._frlgClock or 0
end
local function randomIndex(T,n)
  -- Isolated PRNG: do not reseed the game's RNG or affect encounters.
  if not T._frlgShuffleSeed then
    local epoch=0
    if os and type(os.time)=='function' then local ok,t=pcall(os.time);if ok and type(t)=='number' then epoch=t end end
    local fine=0
    if love.timer and type(love.timer.getTime)=='function' then local ok,t=pcall(love.timer.getTime);if ok and type(t)=='number' then fine=math.floor(t*1000000) end end
    local hex=tostring(T):match("0x(%x+)");local address=hex and tonumber(hex,16) or 0
    T._frlgShuffleSeed=(epoch+fine+address%2147483646)%2147483646+1
  end
  T._frlgShuffleSeed=(T._frlgShuffleSeed*48271)%2147483647
  return T._frlgShuffleSeed%n+1
end
local function nextTitleCandidate(T,old)
  local bag=T._frlgTitleBag
  if not bag or #bag==0 then
    bag={}
    for i,id in ipairs(titlePool) do bag[i]=id end
    for i=#bag,2,-1 do local j=randomIndex(T,i);bag[i],bag[j]=bag[j],bag[i] end
    -- Avoid an immediate repeat across shuffle boundaries.
    if bag[#bag]==old then bag[#bag],bag[1]=bag[1],bag[#bag] end
    T._frlgTitleBag=bag
  end
  return table.remove(bag)
end
local function apiAvailable(id)
  local host=mod.find and mod.find('RANCH_FIRE_RED_MODELS');local api=host and host.exports and host.exports.ranch_models
  return api and (not api.available or api.available(id))
end
local titleSize
local function chooseTitle(T,now)
  local old=T._frlgSpecies
  local host=mod.find and mod.find('RANCH_FIRE_RED_MODELS')
  if not(host and host.exports and host.exports.ranch_models) then return false end
  if T._frlgRetryAt and now<T._frlgRetryAt then return false end
  -- Keep work per frame bounded; absent models are skipped without loading the whole pack.
  for i=1,12 do
    local id=nextTitleCandidate(T,old)
    if id~=old then
      local ok,r=pcall(function() if apiAvailable(id) then return ranch(id) end end)
      if ok and r then
        -- Verify the model at the centre, not while only a sliver is visible
        -- at an edge. Never present the probe canvas to the game.
        local h=titleSize(id,r)
        local visible=renderLayer(function()
          return drawPokemon(id,nil,72,126,h,.20,now/59.7275,'idle',1)
        end,true)
        if visible then
          if old and old~=29 and old~=33 and old~=94 then releaseRig(old) end
          T._frlgSpecies=id;T._frlgBorn=now;T._frlgRetryAt=nil
          T._frlgEntering=old~=nil;T._frlgExitComplete=false;return true
        elseif id~=29 and id~=33 and id~=94 then releaseRig(id) end
      end
    end
  end
  T._frlgRetryAt=now+120
  return false
end
local function titleText(str,y,size,fill,extrude)
  if extrude then
    for i=5,1,-1 do g.setColor(.12,.23,.42,1);labels.draw(str,y+i*.66,120+i*.48) end
    g.setColor(.13,.28,.55,1)
    for _,o in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do labels.draw(str,y+o[2],120+o[1]) end
  end
  g.setColor(fill[1],fill[2],fill[3],fill[4] or 1);labels.draw(str,y,120)
end
-- Match the Ranch overworld scale, not a fixed screen height. The intro
-- runs before a save is loaded, so supplement the importer's missing
-- Kanto height fallbacks (decimetres), without changing the importer.
local titleHeightFallback={ [46]=3,[48]=10,[56]=5,[60]=6,[69]=7,[72]=9,[81]=3,[83]=8,[90]=3,[96]=10,[98]=4,[102]=4,[106]=15,[107]=14,[108]=12,[109]=6,[114]=10,[116]=4,[118]=6,[120]=8,[122]=13,[124]=14,[125]=11,[126]=13,[127]=15,[128]=14,[137]=8 }
titleSize=function(id,r)
  if not r or r.height<=0 then return 25,25 end
  local width=max(.01,r.width or r.height)
  local host=mod.find and mod.find('RANCH_FIRE_RED_MODELS')
  local api=host and host.exports and host.exports.ranch_models
  local model=r.model or {}
  local dm=titleHeightFallback[id]
  -- WorldScale uses ranchScale only when native height and its own table
  -- are unavailable. Supply a title-local proxy, never mutate the model.
  if dm then model=setmetatable({ranchScale=dm/10},{__index=model}) end
  local world
  if api and type(api.worldScale)=='function' then
    local ok,v=pcall(api.worldScale,id,model,r.height,width)
    if ok and type(v)=='number' and v>0 and v<math.huge then world=v end
  end
  if not world then
    local target=dm and (5.2+.67*dm) or 11
    if api and type(api.targetSize)=='function' then
      local ok,v=pcall(api.targetSize,id,model)
      if ok and type(v)=='number' and v>0 and v<math.huge then target=v end
    end
    world=target/r.height
  end
  -- Red is 65 logical pixels tall. Use a common 2.7 px/world-unit
  -- conversion, then fit exceptional giants uniformly in the title slot.
  local scale=min(world*2.7,60/r.height,74/width)
  return r.height*scale,width*scale
end
local function titleDraw(state,T,S)
  if not T.running then return false end
  local now=titleClock(T)
  if not T._frlgSpecies and not chooseTitle(T,now) then return false end
  local confirm=T.scene==S.CRY
  -- The initially displayed Pokémon starts at its showcase position. Entering
  -- native RUN must not replay that same Pokémon's entrance animation.
  if T.scene==S.RUN and not T._frlgRunStarted then
    T._frlgRunStarted=true;T._frlgBorn=now
  end
  -- Only switch after a complete offscreen exit has actually been drawn.
  if T.scene==S.RUN and T._frlgExitComplete then chooseTitle(T,now) end
  local id=T._frlgSpecies
  local age=max(0,now-(T._frlgBorn or now))
  local entry=T._frlgEntering and 42 or 0
  local exitAt=entry+184
  local exitDuration=60
  local px=72;local walking=false;local completed=false
  if T._frlgRunStarted then
    if age<entry then
      local q=clamp(age/entry,0,1);q=q*q*(3-2*q)
      px=-104+176*q;walking=true
    elseif age>=exitAt then
      local q=clamp((age-exitAt)/exitDuration,0,1)
      px=72+272*q;walking=true;completed=q>=1
    end
  end
  -- Native fade/cry stages may interrupt movement, but never restart it or
  -- teleport the current Pokémon back to the centre.
  if T.scene~=S.RUN then
    px=T._frlgShownX or 72;walking=false;completed=false
  end
  local t=now/59.7275
  local onScreen=px>-104 and px<344
  local ok=renderLayer(function()
    for i=0,39 do local f=i/39;g.setColor(.10+.25*f,.22+.32*f,.36+.27*f,1);g.rectangle('fill',0,i*4,240,4) end
    g.setColor(.31,.44,.36,1);g.rectangle('fill',0,117,240,43)
    g.setColor(.46,.59,.44,1);g.ellipse('fill',120,121,108,15)
    titleText('POKÉMON',7,27,{1,.83,.18,1},true)
    titleText(T.leafgreen and 'LEAFGREEN 3D' or 'FIRERED 3D',42,13,{.96,.97,1,1},true)
    local h,w=titleSize(id,rigs[id])
    shadow(163,126,17,4,.35)
    if onScreen then
      shadow(px,126,clamp(w*.34,3,23),clamp(w*.075,1.2,5),.32)
      -- A clipped edge is not a reason to reset the clock or flash the
      -- native title. The model already passed its centre visibility probe.
      drawPokemon(id,nil,px,126,h,.20+sin(t*.75)*.20,t,confirm and 'happy' or walking and 'walk' or 'idle',1)
    end
    if not drawStatic('red',163,126,65,-.10,t,1) then return false end
    if (T.scene==S.RUN and not T.pressStartHidden) or confirm then titleText('PRESS START',136,9,{1,1,1,1},false) end
    titleText('GAME FREAK  /  FRLG 3D',150,6,{.82,.88,.87,1},false)
    if (confirm and T.sceneState==2) or T.scene==S.RESTART then local fx=T.pal and T.pal:fx(0);local c=confirm and 1 or 0;g.setColor(c,c,c,clamp(tonumber(fx and fx.y) or 0,0,16)/16);g.rectangle('fill',0,0,240,160) end
    return true
  end)
  if ok then
    T._frlgShown=id;T._frlgShownX=px
    if completed then T._frlgExitComplete=true end
    presentation={owner=T,frame=T.vblanks,canvas=canvas,kind='title'}
  else T._frlgShown=nil end
  return ok
end
local function installTitle()
  local Title=require('src.ui.game3.title_screen');local Audio=require('src.core.game3.audio')
  if Title._frlgTitle3D or type(Title.draw)~='function' or type(Title.update)~='function' or not Title.SCENE then return end
  local S=Title.SCENE;local draw,update,leave=Title.draw,Title.update,Title.leave
  Title.draw=function(state,...)
    presentation=nil;local T=state.title
    if T then local ok,shown=pcall(titleDraw,state,T,S);if ok and shown then return end;T._frlgShown=nil end
    return draw(state,...)
  end
  Title.update=function(state,input,dt,...)
    local T=state.title;local id=T and T._frlgShown;local play=Audio.playCry
    if T and T.running then
      local step=tonumber(dt) or 1/59.7275
      -- Fallback for hosts without a monotonic timer; dt is in seconds.
      T._frlgClock=(T._frlgClock or 0)+clamp(step,0,.25)*59.7275
    end
    if not id or type(play)~='function' then return update(state,input,dt,...) end
    -- Native Cry phase makes the sound exactly once. Replace only that call, not other audio.
    Audio.playCry=function(species,...)
      if T.scene==S.CRY and species==(T.leafgreen and 3 or 6) then
        -- Ranch IDs are national; native FireRed cries use internal species IDs.
        -- Gen I/II share those IDs, but Gen III does not.
        if id<=251 then return play(id,...) end
        local ok,internal=pcall(function()
          local P=require('src.core.game3.pokemon')
          return P.speciesFromNational(id)
        end)
        if ok and type(internal)=='number' and internal>0 then return play(internal,...) end
        -- No valid mapping: preserve native cry rather than playing a wrong Hoenn cry.
      end
      return play(species,...)
    end
    local ok,result=pcall(update,state,input,dt,...);Audio.playCry=play
    if not ok then error(result,0) end
    return result
  end
  if type(leave)=='function' then Title.leave=function(state,...)
    local T=state.title;local id=T and T._frlgSpecies
    if id and id~=29 and id~=33 and id~=94 then releaseRig(id) end
    presentation=nil;return leave(state,...)
  end end
  Title._frlgTitle3D=true
end
-- Re-present only the matching boot scene at the HUD's actual display size.
-- This bypasses the 240x160 nearest-filter intermediate without changing field/UI dimensions.
local function installHD()
  if not(mod.hooks and mod.hooks.wrap) then return end
  mod.hooks:wrap('render.hud',function(next,game,viewport)
    local result=next(game,viewport)
    local p=presentation
    if not game or game.phase~='boot' or not game.boot then presentation=nil;return result end
    if not p then return result end
    local b=game.boot;local c=b.custom or b
    local owner,frame
    if p.kind=='title' then owner=c.title or b.title;frame=owner and owner.vblanks
    elseif p.kind=='movie' then owner=c.introMovie or b.introMovie;frame=owner and owner.frames
    else owner=c.newGame or b.newGame;frame=owner and owner.frames end
    if owner~=p.owner or frame~=p.frame or (p.kind=='oak' and owner._frlgSelect) then return result end
    g.push('all')
    local ok=pcall(function()
      local w,h=g.getDimensions();if type(viewport)=='table' then w=viewport.width or w;h=viewport.height or h end
      local k=min(w/240,h/160);local x,y=(w-240*k)/2,(h-160*k)/2
      if h>w and type(viewport)=='table' and (viewport.gameHeight or 0)>0 then k=min(w/240,viewport.gameHeight/160);x=(w-240*k)/2;y=max(0,min(h-160*k,(viewport.gameY or 0)+(viewport.gameHeight-160*k)/2)) end
      -- HUD runs after the native game frame, before the host touch overlay.
      -- In portrait the native compositor may center its low-res frame below
      -- the upper game slot. Mask it before re-presenting the HD frame; do
      -- not move the already-correct upper slot or touch the host controls.
      g.origin();g.setScissor();g.setShader();g.setDepthMode()
      if h>w then
        g.setBlendMode('alpha');g.setColor(0,0,0,1)
        g.rectangle('fill',0,0,w,h)
      end
      g.setBlendMode('alpha','premultiplied');g.setColor(1,1,1,1);g.draw(p.canvas,x,y,0,k/3,k/3)
    end)
    g.pop();return result
  end,950)
end
for _,fn in ipairs({installOak,installMovie,installTitle,installHD}) do local ok,err=pcall(fn);if not ok then mod.log:warn('FRLG intro visual fallback: %s',tostring(err)) end end
