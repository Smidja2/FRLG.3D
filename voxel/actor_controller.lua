-- Independent planar actor movement. This module has NO Gen3 dependencies.
-- It owns continuous position and resolves collisions one axis at a time.
-- The field engine is only notified when the actor crosses a tile centre.
local Controller = {}
local sqrt,cos,sin,rad,abs,floor,ceil=math.sqrt,math.cos,math.sin,math.rad,math.abs,math.floor,math.ceil
Controller.RADIUS=3.5
Controller.EPS=0.015
Controller.CELL=16

function Controller.axes(w,a,s,d)
  local h=(d and 1 or 0)-(a and 1 or 0)
  local v=(w and 1 or 0)-(s and 1 or 0)
  local length=sqrt(h*h+v*v)
  if length>1 then h,v=h/length,v/length end
  return h,v
end
function Controller.worldVector(h,v,yaw)
  local theta=rad(yaw or 0)
  -- yaw=0 faces map north, +90 faces west, as in the voxel camera.
  return h*cos(theta)-v*sin(theta),-h*sin(theta)-v*cos(theta)
end
function Controller.new(x,y)
  return {x=x,y=y}
end

local function axisMove(p,axis,delta,canEnter,radius)
  if delta==0 then return nil end
  local old=p[axis]
  local nextPos=old+delta
  local other=axis=="x" and p.y or p.x
  local edge=floor((nextPos+(delta>0 and radius or -radius))/16)
  local origin=floor(old/16)
  local lo=floor((other-radius+Controller.EPS)/16)
  local hi=floor((other+radius-Controller.EPS)/16)
  local sideCell=floor(other/16)
  local dir=axis=="x" and (delta>0 and "right" or "left")
                          or (delta>0 and "down" or "up")
  local why
  if edge~=origin then
    for n=lo,hi do
      local tx,ty,fx,fy
      if axis=="x" then tx,ty,fx,fy=edge,n,origin,n
      else tx,ty,fx,fy=n,edge,n,origin end
      local ok,reason=canEnter(tx,ty,fx,fy,dir)
      if not ok then why=reason or "wall";break end
      if n~=sideCell then
        local sx,sy,bx,by,sdir
        if axis=="x" then
          sx,sy,bx,by=origin,n,origin,sideCell
          sdir=n>sideCell and "down" or "up"
        else
          sx,sy,bx,by=n,origin,sideCell,origin
          sdir=n>sideCell and "right" or "left"
        end
        local sok,swhy=canEnter(sx,sy,bx,by,sdir)
        if not sok then why=swhy or "wall";break end
      end
    end
  end
  if why then
    if delta>0 then nextPos=math.max(old,math.min(nextPos,edge*16-radius-Controller.EPS))
    else nextPos=math.min(old,math.max(nextPos,(edge+1)*16+radius+Controller.EPS)) end
  end
  p[axis]=nextPos
  return why
end

-- onCell(cx,cy,dir) may start a warp/script; return true to abort movement.
function Controller.move(p,dx,dy,canEnter,onCell,radius,splitArrival)
  radius=radius or Controller.RADIUS
  local speed=sqrt(dx*dx+dy*dy)
  local steps=math.max(1,ceil(speed/0.45))
  local ox,oy=p.x,p.y
  local hitX,hitY
  for i=1,steps do
    hitX=axisMove(p,"x",dx/steps,canEnter,radius) or hitX
    -- Surf diagonals must visit each cardinally crossed water cell, so
    -- encounters and native step events are never skipped at a corner.
    if splitArrival and onCell and onCell(floor(p.x/16),floor(p.y/16)) then
      return p.x-ox,p.y-oy,hitX,hitY,true
    end
    hitY=axisMove(p,"y",dy/steps,canEnter,radius) or hitY
    if onCell and onCell(floor(p.x/16),floor(p.y/16)) then
      return p.x-ox,p.y-oy,hitX,hitY,true
    end
  end
  return p.x-ox,p.y-oy,hitX,hitY,false
end
return Controller
