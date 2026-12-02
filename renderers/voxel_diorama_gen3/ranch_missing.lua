-- Optional FireRed-only Ranch Pokémon bridge. Game3 graphics IDs map to real
-- species: no RBY replacement, no terrain alteration, no data copied from a WAD.
-- The separately installed RANCH_FIRE_RED_MODELS package owns the user's
-- imported RanchPack493. Without it, the original FireRed sprites remain.
local mod,Scene=...
local M={}
local white=nil
local warn={}
local TARGET_HEIGHT={[151]=10,[243]=21,[244]=21,[245]=21,[249]=28,[250]=28,[251]=10,[386]=20}
local function logOnce(k,msg)
  if not warn[k] then warn[k]=true;mod.log:warn('FireRed Ranch: '..msg) end
end
local function api()
  local host=mod.find and mod.find('RANCH_FIRE_RED_MODELS')
  local ex=host and host.exports
  local p=ex and ex.ranch_models
  return p and tonumber(p.api)==1 and type(p.newRig)=='function' and p or nil
end
function M.hasProvider() return api()~=nil end
local function centerAndFloor(parts,model)
  local minX,maxX,minY,maxY,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge,math.huge,-math.huge
  for _,part in ipairs(parts or {}) do
    for _,v in ipairs(part.rows or {}) do
      local x,y,z=v[1],v[2],v[3]
      if type(x)=='number' and type(y)=='number' and type(z)=='number' then
        minX=math.min(minX,x);maxX=math.max(maxX,x)
        minY=math.min(minY,y);maxY=math.max(maxY,y)
        minZ=math.min(minZ,z);maxZ=math.max(maxZ,z)
      end
    end
  end
  if minX==math.huge then return nil end
  local lo=tonumber(model and model.floor) or minY
  local ht=tonumber(model and model.height) or (maxY-minY)
  if ht<=0.001 then ht=math.max(.001,maxY-minY) end
  return (minX+maxX)*.5,lo,(minZ+maxZ)*.5,ht,math.max(maxX-minX,maxZ-minZ)
end
function M.assetFor(key)
  local species=tonumber(tostring(key):match('^ranch_(%d+)$'))
  if not species then return nil end
  local p=api(); if not p then return nil end
  local ok,bundle,err=pcall(p.newRig,species)
  if not ok or not bundle or type(bundle)~='table' or not bundle.rig then
    logOnce('load:'..key,'Ranch #'..species..' unavailable; 2D sprite fallback remains disabled ('..tostring(err or bundle)..')')
    return nil
  end
  local rig=bundle.rig
  local cx,floor,cz,height,width=centerAndFloor(rig.parts,bundle.model)
  if not cx then
    if rig.release then pcall(rig.release,rig) end
    logOnce('empty:'..key,'Ranch #'..species..' has no visible mesh; 2D sprite fallback remains disabled')
    return nil
  end
  return {ranch=true,key=key,species=species,rig=rig,centerX=cx,centerZ=cz,
    floor=floor,height=height,scale=(p.worldScale and p.worldScale(species,bundle.model,height,width)) or (TARGET_HEIGHT[species] or 16)/height,
    lastState='idle',lastTick=nil}
end
function M.release(a)
  if a and a.rig and a.rig.release then pcall(a.rig.release,a.rig) end
  if a then a.rig=nil end
end
function M.releaseCache(cache)
  for _,mesh in pairs(cache.parts or {}) do
    if mesh and mesh.release then pcall(mesh.release,mesh) end
  end
  cache.parts=nil
end
local function defaultWhite()
  if white then return white end
  local ok,img=pcall(function()
    local data=love.image.newImageData(1,1)
    data:setPixel(0,0,1,1,1,1)
    return love.graphics.newImage(data)
  end)
  if ok then white=img end
  return white
end
local function shade(n,style)
  n=math.max(.45,math.min(1,tonumber(n) or 1))
  if style=='smooth' then return n end
  if style=='toon' then return n>.75 and 1 or .70 end
  if style=='toon_cel' then return n>.83 and 1 or n>.68 and .83 or .65 end
  if style=='low_poly' then return n>.75 and .9 or .72 end
  return math.floor(n*5+.5)/5
end
function M.draw(o,send,scene,cache,style)
  local a=o.asset
  local rig=a and a.rig
  if not rig or not rig.parts then return false end
  local state=o.sleepTilt and o.sleepTilt>.2 and 'sleep' or (o.moving and 'walk' or 'idle')
  if a.lastState~=state and type(rig.setState)=='function' then
    rig:setState(state);a.lastState=state
  end
  local now=(love.timer and love.timer.getTime and love.timer.getTime()) or 0
  local dt=a.lastTick and math.max(0,math.min(.05,now-a.lastTick)) or (1/60)
  if a.lastTick==nil or dt>0.015 then
    if type(rig.update)=='function' then rig:update(dt) end
    a.lastTick=now
  end
  local theta=({up=math.pi,down=0,left=-math.pi/2,right=math.pi/2})[tostring(o.facing):lower()] or 0
  local cs,sn=math.cos(theta),math.sin(theta)
  local s=a.scale*(o.scale or 1)
  local cr,cg,cb=o.lr or 1,o.lg or 1,o.lb or 1
  local parts=cache.parts or {};cache.parts=parts
  for pi,p in ipairs(rig.parts) do
    local rows=p.rows or {}
    if #rows>0 then
      local vertices={}
      for i,v in ipairs(rows) do
        local x=(v[1]-a.centerX)*s
        local y=(v[3]-a.centerZ)*s
        local h=(v[2]-a.floor)*s
        local lit=shade(v[6],style)
        vertices[i]={o.x+x*cs+y*sn,o.y-x*sn+y*cs,o.z+h,
          v[4] or 0,v[5] or 0,0,0,cr*lit,cg*lit,cb*lit,o.storyAlpha or 1}
      end
      local mesh=parts[pi]
      if not mesh or mesh:getVertexCount()~=#vertices then
        if mesh and mesh.release then pcall(mesh.release,mesh) end
        mesh=love.graphics.newMesh(scene.FORMAT,vertices,'triangles','dynamic')
        parts[pi]=mesh
      else mesh:setVertices(vertices) end
      local texture=p.texture or p.baseTexture or defaultWhite()
      if not texture then return false end
      send('uTex',texture)
      love.graphics.draw(mesh)
    end
  end
  return true
end
return M
