-- Mobile-only landscape presentation and independent battle touch orbit.
local M = {}
function M.isMobile(game)
  -- love.system is intentionally unavailable in the mod sandbox. The native
  -- TouchControls singleton is also available before input.step supplies game.
  local tc=game and game.touchControls
  if tc and tc.active==true then return true end
  local ok,native=pcall(require,"src.core.TouchControls")
  if ok and native and native.active==true then return true end
  -- Engine's own platform query runs outside the restricted mod sandbox.
  -- This still works if the Android touch overlay is disabled or not initialized.
  local okF,f=pcall(require,"src.core.FaithfulRes")
  if okF and f and type(f.fixedDisplay)=="function" then
    local yes, mobile=pcall(f.fixedDisplay)
    if yes and mobile==true then return true end
  end
  local yes,name=pcall(function() return love.system.getOS() end)
  return yes and (name=="Android" or name=="iOS") or false
end
function M.fullscreen(enabled, w, h)
  return enabled == true and type(w)=='number' and type(h)=='number' and w>h and h>0
end
-- Read the OS-window metrics recorded by GameViewport.begin, never the
-- dimensions of a reduced game capture. Fall back to the live graphics API.
function M.windowMetrics(enabled, viewport)
  if enabled ~= true then return nil end
  local g=love.graphics
  local w,h=g.getDimensions()
  local pw,ph=w,h
  if g.getPixelDimensions then pw,ph=g.getPixelDimensions() end
  local full=viewport and viewport.full
  if full and type(full.width)=="number" and type(full.height)=="number"
     and type(full.pixelWidth)=="number" and type(full.pixelHeight)=="number"
     and full.width>0 and full.height>0 then
    w,h,pw,ph=full.width,full.height,full.pixelWidth,full.pixelHeight
  end
  if not M.fullscreen(enabled,w,h) or not pw or not ph or pw<1 or ph<1 then return nil end
  return {w=w,h=h,pw=math.floor(pw),ph=math.floor(ph),dx=pw/w,dy=ph/h}
end
function M.metrics(enabled, viewport)
  -- Outside a 3D pass, a viewport owner keeps its original layout.
  if viewport and viewport.active and viewport.active() then return nil end
  return M.windowMetrics(enabled,viewport)
end
-- A mobile 3D world explicitly opts out of a shortened capture. Otherwise
-- GameViewport.finish clears the real display and blits only the old small
-- rectangle, even if Renderer.endFrame was told to fill its own target.
-- Called before beginWorldPass binds its world canvas. The engine
-- setTarget() binds viewport.canvas even when frameActive is false, so
-- detach and release that canvas as well as clearing its active flag.
function M.openWorldViewport(enabled, viewport, metrics)
  local m=metrics or M.windowMetrics(enabled,viewport)
  if not m or not viewport or type(viewport.active)~="function" or not viewport.active() then return false end
  -- Only touch the verified GameViewport API/storage shape (0.4.8).
  if type(viewport.full)~="table" or type(viewport.rect)~="table" or viewport.frameActive~=true then return false end
  local old=viewport.canvas
  love.graphics.setCanvas()
  viewport.rect={x=0,y=0,width=m.w,height=m.h}
  viewport.frameActive=false
  viewport.canvas=nil
  if old and old.release then old:release() end
  return true
end
-- Scope the touch-skin viewport to the outdoor display only. The actual
-- touch controls render after Display.present and see the original skin.
-- A layout mod may already have requested a reduced GameViewport capture;
-- detach it before the native frame is allocated, not at final presentation.
function M.outdoorFrame(viewport,skin,m,present,game,...)
  local g=love.graphics
  local skinViewport=skin and skin.viewport
  local args={...}
  local n=select("#",...)
  local ok,result
  local function run()
    if type(skinViewport)=="function" then skin.viewport=function() return nil end end
    M.openWorldViewport(true,viewport,m)
    -- Even if the engine has no active capture, keep its input rectangle
    -- consistent with this frame's full-screen presentation.
    if viewport and type(viewport.rect)=="table" then
      viewport.rect={x=0,y=0,width=m.w,height=m.h}
    end
    g.setCanvas();g.origin();g.setScissor()
    return present(game,m.w,m.h,unpack(args,1,n))
  end
  result={pcall(run)}
  if type(skinViewport)=="function" then skin.viewport=skinViewport end
  if not result[1] then error(result[2],0) end
  table.remove(result,1)
  return unpack(result)
end
function M.fullRects(r,m)
  if not m then return r end
  if r.pw==m.pw and r.ph==m.ph and r.vux==0 and r.vuy==0
      and r.vuw==m.w and r.vuh==m.h then return r end
  local oldw,oldh=r.pw or m.pw,r.ph or m.ph
  local olddx,olddy=r.dpiX or m.dx,r.dpiY or m.dy
  local oldvx,oldvy=r.vx or 0,r.vy or 0
  local function x(v) return v and (v*olddx-oldvx+(m.pw-oldw)/2)/m.dx end
  local function y(v) return v and (v*olddy-oldvy+(m.ph-oldh)/2)/m.dy end
  for _,k in ipairs({"ox","uox","splitUox"}) do r[k]=x(r[k]) end
  for _,k in ipairs({"oy","uoy"}) do r[k]=y(r[k]) end
  if r.gridX then r.gridX=math.floor(r.gridX-oldvx+(m.pw-oldw)/2) end
  if r.gridY then r.gridY=math.floor(r.gridY-oldvy+(m.ph-oldh)/2) end
  for _,k in ipairs({"Sx","Ux","vpw","uvpw"}) do if r[k] then r[k]=r[k]*olddx/m.dx end end
  for _,k in ipairs({"Sy","Uy","vph","uvph"}) do if r[k] then r[k]=r[k]*olddy/m.dy end end
  r.ww,r.wh,r.pw,r.ph=m.w,m.h,m.pw,m.ph
  r.dpiX,r.dpiY=m.dx,m.dy
  r.vx,r.vy,r.vux,r.vuy=0,0,0,0
  r.vuw,r.vuh,r.cut=m.w,m.h,false
  return r
end
-- The source canvas is a full-aspect 3D frame in physical pixels. Map it
-- to the complete destination in LOVE units, ignoring inherited transforms
-- and scissor rectangles; restore them before native UI is drawn.
function M.presentWorld(draw,g,canvas,m,x,y,rot,sx,sy,...)
  local cw,ch=canvas:getDimensions()
  if cw<1 or ch<1 then return draw(canvas,x,y,rot,sx,sy,...) end
  -- The destination can be the OS framebuffer or the native composite.
  -- Read its logical dimensions, not the 3D render budget or source DPI.
  local dw,dh=m.w,m.h
  local target=g.getCanvas and g.getCanvas()
  if m.normalizeOutdoor and target and target~=canvas and target.getDimensions then
    dw,dh=target:getDimensions()
  end
  g.push("all")
  g.origin()
  g.setScissor()
  if m.normalizeOutdoor then g.setShader();g.setColor(1,1,1,1) end
  local flip=type(sy)=="number" and sy<0
  local ok,err=pcall(draw,canvas,0,flip and dh or 0,0,dw/cw,(flip and -1 or 1)*dh/ch)
  g.pop()
  if not ok then error(err,0) end
end
-- Full mobile composition: the native renderer draws world + its ordinary
-- UI anchors into one explicitly sized window target. Present it exactly once
-- to the OS framebuffer. Never let the native post-FX chain re-crop the 3D
-- world: Clean World's own retro shader is already applied to worldCanvas.
local mobileComposite
function M.releaseComposite()
  if mobileComposite then pcall(mobileComposite.release,mobileComposite);mobileComposite=nil end
end
function M.presentFrame(renderer, orig, viewport, shaderFX, m, world, ...)
  local g=love.graphics
  if not viewport or type(viewport.setTarget)~="function" or not m then return orig(renderer,...) end
  -- V6 could leave a previously allocated capture attached. Ensure the outer
  -- GameViewport.finish cannot later clear the real screen and crop it again.
  M.openWorldViewport(true,viewport)
  g.setCanvas()
  local w,h=g.getDimensions()
  local pw,ph=w,h
  if g.getPixelDimensions then pw,ph=g.getPixelDimensions() end
  if M.fullscreen(true,w,h) then
    m={w=w,h=h,pw=pw,ph=ph,dx=pw/w,dy=ph/h,normalizeOutdoor=m.normalizeOutdoor}
  end
  local dpi=math.max(.1, math.min(m.dx,m.dy))
  local old=mobileComposite
  if not old or old:getWidth()~=m.w or old:getHeight()~=m.h
    or (old.getPixelWidth and math.abs(old:getPixelWidth()-m.w*dpi)>1)
    or (old.getPixelHeight and math.abs(old:getPixelHeight()-m.h*dpi)>1) then
    M.releaseComposite()
    local ok,c=pcall(g.newCanvas,m.w,m.h,{dpiscale=dpi})
    if not ok or not c then return orig(renderer,...) end
    mobileComposite=c
    c:setFilter("nearest","nearest")
  end
  local target=mobileComposite
  local draw,setTarget,active=g.draw,viewport.setTarget,shaderFX and shaderFX.active
  local args={...}
  local n=select("#",...)
  g.push("all")
  g.setCanvas(target);g.origin();g.setScissor();g.setShader()
  g.setColor(1,1,1,1);g.setBlendMode("alpha")
  g.clear(0,0,0,1)
  viewport.setTarget=function() g.setCanvas(target) end
  if type(active)=="function" then shaderFX.active=function() return false end end
  g.draw=function(obj,...)
    if obj==world then return M.presentWorld(draw,g,obj,m,...) end
    return draw(obj,...)
  end
  local r={pcall(orig,renderer,unpack(args,1,n))}
  g.draw=draw;viewport.setTarget=setTarget
  if type(active)=="function" then shaderFX.active=active end
  g.setCanvas();g.pop();g.setCanvas()
  if not r[1] then error(r[2],0) end
  -- The destination here is the actual framebuffer, not a captured game
  -- viewport. Scissor is cleared after setting the destination. Explicit
  -- scaling on both axes handles fractional/asymmetric Android DPI.
  g.push("all");g.origin();g.setScissor();g.setShader()
  g.setColor(1,1,1,1);g.setBlendMode("replace")
  draw(target,0,0,0,m.w/target:getWidth(),m.h/target:getHeight())
  g.pop();g.setCanvas();g.origin();g.setScissor()
  table.remove(r,1)
  return unpack(r)
end
function M.newGesture(opts)
  opts=opts or {}
  local minPitch,maxPitch=opts.minPitch or 14,opts.maxPitch or 80
  local minZoom,maxZoom=opts.minZoom or .55,opts.maxZoom or 1.9
  local basePitch=opts.basePitch or 37
  local fingers, order = {}, {}
  local G = {}
  function G.clear() fingers,order={},{} end
  local function distance()
    local a,b=fingers[order[1]],fingers[order[2]]
    if not a or not b then return nil end
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
  end
  function G.event(camera, ev, w, h)
    if not ev or ev.source~='touch' or ev.id==nil then return false end
    if not camera then G.clear(); return false end
    local id,phase=ev.id,ev.phase
    if phase=='pressed' then
      if ev.insideGame==false or type(ev.x)~='number' or type(ev.y)~='number' then return false end
      if fingers[id] then return true end
      if #order>=2 then return false end
      fingers[id]={x=ev.x,y=ev.y}; order[#order+1]=id
      return true
    end
    local f=fingers[id]
    if not f then return false end
    if phase=='released' or phase=='cancelled' then
      fingers[id]=nil
      for i=#order,1,-1 do if order[i]==id then table.remove(order,i) end end
      return true
    end
    if phase=='moved' and type(ev.x)=='number' and type(ev.y)=='number' then
      local oldDist=distance()
      local dx,dy=ev.x-f.x,ev.y-f.y
      f.x,f.y=ev.x,ev.y
      if #order==2 then
        local d=distance()
        if oldDist and d and oldDist>4 and d>4 then
          camera.zoom=math.max(minZoom,math.min(maxZoom,(camera.zoom or 1)*oldDist/d))
        end
      else
        -- Normalize to the short edge, independent of density and orientation.
        local short=math.max(1,math.min(w or 360,h or 360))
        camera.yaw=((camera.yaw or 0)-dx*180/short)%360
        camera.pitch=math.max(minPitch,math.min(maxPitch,(camera.pitch or basePitch)+dy*100/short))
      end
      return true
    end
    return true
  end
  return G
end
return M
