-- V20: extract the existing V18 native canvas after its world and UI passes.
-- No additional healthbox canvas, graphics draw, or animation state mutation.
local M={}
local function requireMaybe(n) local ok,m=pcall(require,n);if ok then return m end end
local function clamp(v,a,b) return math.max(a,math.min(math.max(a,b),v)) end
local function controls(game,r)
  local tc=game and game.touchControls
  if not (tc and tc.active==true) then tc=requireMaybe('src.core.TouchControls') end
  if not (tc and tc.active==true and tc.enabled~=false and not tc.controllerHidden) then return false,{} end
  local ok,L=pcall(function() return tc:layout() end)
  local out={};local pad=math.max(4,r.vuh*.012)
  if ok and type(L)=='table' then
    for _,k in ipairs({'dpad','a','b','l','r','start','select','hotbar'}) do
      local b=L[k]
      if type(b)=='table' and b.cx and b.cy and b.w then
        local h=b.h or b.w
        out[#out+1]={x=b.cx-b.w/2-pad,y=b.cy-h/2-pad,w=b.w+2*pad,h=h+2*pad}
      end
    end
  end
  return true,out
end
local function bounds(r,mobile)
  local x,y,w,h=r.vux,r.vuy,r.vuw,r.vuh
  if mobile then
    local safe=requireMaybe('src.core.SafeArea')
    if safe and safe.windowRect then
      local ok,sx,sy,sw,sh=pcall(safe.windowRect)
      if ok and type(sw)=='number' and sw>0 and sh>0 then
        local x2,y2=math.min(x+w,sx+sw),math.min(y+h,sy+sh)
        local nx,ny=math.max(x,sx),math.max(y,sy)
        if x2>nx and y2>ny then x,y,w,h=nx,ny,x2-nx,y2-ny end
      end
    end
  end
  local pad=math.max(3,math.min(w,h)*.018)
  return {x=x+pad,y=y+pad,w=math.max(1,w-2*pad),h=math.max(1,h-2*pad)}
end
local function overlap(x,y,w,h,o)
  return math.max(0,math.min(x+w,o.x+o.w)-math.max(x,o.x))*math.max(0,math.min(y+h,o.y+o.h)-math.max(y,o.y))
end
-- Find the nearest legal panel origin to its preferred corner. Include
-- control edges as candidates so custom touch layouts are respected too.
local function position(b,w,h,px,py,obstacles)
  local maxX,maxY=b.x+b.w-w,b.y+b.h-h
  local xs={b.x,maxX,clamp(px,b.x,maxX)};local ys={b.y,maxY,clamp(py,b.y,maxY)}
  for _,o in ipairs(obstacles) do
    xs[#xs+1]=clamp(o.x-w,b.x,maxX);xs[#xs+1]=clamp(o.x+o.w,b.x,maxX)
    ys[#ys+1]=clamp(o.y-h,b.y,maxY);ys[#ys+1]=clamp(o.y+o.h,b.y,maxY)
  end
  local bx,by,score=xs[1],ys[1],math.huge
  for _,x in ipairs(xs) do for _,y in ipairs(ys) do
    local a=0;for _,o in ipairs(obstacles) do a=a+overlap(x,y,w,h,o) end
    local d=((x-px)/math.max(1,b.w))^2+((y-py)/math.max(1,b.h))^2
    local s=(a>1e-5 and 1000+a/math.max(1,w*h)*1000 or 0)+d
    if s<score then bx,by,score=x,y,s end
  end end
  return bx,by,score
end
function M.layout(r,game,anchors)
  local mobile,obs=controls(game,r)
  local b=bounds(r,mobile)
  local wide=b.w/b.h>=1.65
  local ratio=wide and (mobile and .50 or .44) or .88
  -- Uniform physical-pixel scale; never modify the world viewport/scale.
  local f=math.min(1,b.w*ratio/(240*r.Ux),b.h*(wide and .66 or .74)/(160*r.Uy),b.w*.46/(128*r.Ux))
  f=math.max(.001,f)
  local function compute(factor)
    local blockers={};for _,o in ipairs(obs) do blockers[#blockers+1]=o end
    local placed={};local valid=true
    for _,a in ipairs(anchors) do
      local w,h=a.w*r.Ux*factor,a.h*r.Uy*factor
      local x,y,score
      if a.anchor=='frlg-enemy' then x,y,score=position(b,w,h,b.x,b.y,blockers)
      elseif a.anchor=='frlg-player' then x,y,score=position(b,w,h,b.x+b.w-w,b.y,blockers)
      else
        local px=b.x+b.w-w;local py=b.y+b.h-h
        if mobile then px=b.x+b.w*.68-w/2 end
        x,y,score=position(b,w,h,px,py,blockers)
      end
      if score>=1000 then valid=false end
      placed[a]={x,y,w,h}
      blockers[#blockers+1]={x=x,y=y,w=w,h=h}
    end
    return placed,valid
  end
  local placed,valid=compute(f)
  -- Extremely crowded custom control layouts may require one smaller HUD.
  for _=1,4 do if valid then break end;f=f*.88;placed,valid=compute(f) end
  return f,placed
end

local function legacyPresent(R,g,game,draw)
  if not R.frameRects or not R.placeUIAnchor then return draw() end
  local w,h=g.getDimensions()
  if w/h<1.65 then return draw() end
  local tc=game and game.touchControls
  local ok,native=pcall(require,'src.core.TouchControls')
  local mobile=(tc and tc.active==true) or (ok and native and native.active==true)
  local oldRects,oldPlace,oldAnchors=R.frameRects,R.placeUIAnchor,R.uiAnchors
  local marker={x=0,y=112,w=240,h=48,anchor='frlg-battle-corner',extract=true,canvas=R.canvas}
  R.uiAnchors={marker}
  R.frameRects=function(self,...)
    local r=oldRects(self,...)
    -- Restrict the whole HUD scale, preserving square physical pixels. Do
    -- not alter the world viewport, camera aspect, or native battle canvas.
    local f=math.min(1,r.vuw*(mobile and .48 or .46)/r.uvpw,r.vuh*.78/r.uvph)
    r.Ux,r.Uy,r.Up=r.Ux*f,r.Uy*f,r.Up*f
    r.uvpw,r.uvph=r.uvpw*f,r.uvph*f
    r.uox=r.vux+(r.vuw-r.uvpw)/2;r.uoy=r.vuy+(r.vuh-r.uvph)/2
    r.splitRow,r.splitUox=nil,nil
    r.gridX,r.gridY,r.gridUp=nil,nil,nil
    return r
  end
  R.placeUIAnchor=function(r,a)
    if a~=marker then return oldPlace(r,a) end
    local dw,dh=a.w*r.Ux,a.h*r.Uy
    -- On touch devices leave room for the A/B controls along the right edge.
    local mx=r.vuw*(mobile and .17 or .018)
    local my=r.vuh*(mobile and .06 or .025)
    return math.max(r.vux,r.vux+r.vuw-dw-mx),math.max(r.vuy,r.vuy+r.vuh-dh-my),dw,dh
  end
  local success,err=pcall(draw)
  R.frameRects,R.placeUIAnchor,R.uiAnchors=oldRects,oldPlace,oldAnchors
  if not success then error(err,0) end
end

-- Source rectangles are deliberately disjoint. Preserve native slide-in frames
-- in their original layout, and dock only when the boxes are at rest.
function M.regions(st,Anim,UI,canvas)
  if not st or not UI or not UI.statusHUDVisible or not UI.statusHUDVisible() then return {} end
  local stage=Anim and Anim.stage and Anim.stage()
  local boxes=stage and stage.healthbox
  if type(boxes)~='table' then return {} end
  for _,hb in pairs(boxes) do
    if type(hb)=='table' and hb.visible~=false and (math.abs(tonumber(hb.ox) or 0)>.01 or math.abs(tonumber(hb.oy) or 0)>.01) then return {} end
  end
  local function region(x,y,w,h,side)
    return {x=x,y=y,w=w,h=h,anchor='frlg-'..side,extract=true,canvas=canvas}
  end
  if st.double then
    return {region(0,0,126,72,'enemy'),region(126,59,114,53,'player')}
  end
  return {region(12,14,114,32,'enemy'),region(126,72,114,40,'player')}
end
function M.present(R,g,game,draw,responsive,st,Anim,UI)
  if not responsive or not R.frameRects or not R.placeUIAnchor then return legacyPresent(R,g,game,draw) end
  local w,h=g.getDimensions()
  if w/h<1.65 then return legacyPresent(R,g,game,draw) end
  local anchors=M.regions(st,Anim,UI,R.canvas)
  -- In native intro/slide states, use the exact V18 composition.
  if #anchors==0 then return legacyPresent(R,g,game,draw) end
  anchors[#anchors+1]={x=0,y=112,w=240,h=48,anchor='frlg-menu',extract=true,canvas=R.canvas}
  local oldRects,oldPlace,oldAnchors=R.frameRects,R.placeUIAnchor,R.uiAnchors
  R.uiAnchors=anchors
  R.frameRects=function(self,...)
    local r=oldRects(self,...)
    local f,placed=M.layout(r,game,anchors)
    r.Ux,r.Uy,r.Up=r.Ux*f,r.Uy*f,r.Up*f
    r.uvpw,r.uvph=r.uvpw*f,r.uvph*f
    r.uox=r.vux+(r.vuw-r.uvpw)/2;r.uoy=r.vuy+(r.vuh-r.uvph)/2
    r.splitRow,r.splitUox=nil,nil
    r.gridX,r.gridY,r.gridUp=nil,nil,nil
    r._frlgDock=placed
    return r
  end
  R.placeUIAnchor=function(r,a)
    local p=r._frlgDock and r._frlgDock[a]
    if p then return p[1],p[2],p[3],p[4] end
    return oldPlace(r,a)
  end
  local success,err=pcall(draw)
  R.frameRects,R.placeUIAnchor,R.uiAnchors=oldRects,oldPlace,oldAnchors
  if not success then error(err,0) end
end
M.controls=controls
M.bounds=bounds
M.position=position
return M
