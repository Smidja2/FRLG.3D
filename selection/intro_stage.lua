-- Existing world assets, projected with an independent cinematic camera.
local mod,depth,loadLocal=...
local g=love.graphics
local S={}
local min,max,sin,cos=math.min,math.max,math.sin,math.cos
local lab,foliage,forestParts
local function image(path)
  local b=assert(mod:read(path));local ext=path:match('%.(%w+)$')
  if ext=='glb' then local a=assert(b:find('\137PNG\r\n\26\n',1,true));local z=assert(b:find('IEND',a,true));b=b:sub(a,z+7);ext='png' end
  local im=g.newImage(love.filesystem.newFileData(b,'intro.'..ext));im:setFilter('linear','linear');return im
end
local function w(b,k) local a,c=b:byte(k,k+1);return a+c*256 end
local function sw(b,k) local v=w(b,k);return v>=32768 and v-65536 or v end
local function loadLabPart(path,texture)
  local b=assert(mod:read(path));local n,m=w(b,1),w(b,3)
  assert(#b==4+n*10+m*2)
  local rows,faces={},{};local k=5
  -- Camera looks into the lab from the open south side; x/y native map coordinates, z height.
  for i=1,n do
    local x,y,z=sw(b,k)/32,sw(b,k+2)/32,sw(b,k+4)/32;k=k+10
    local u,v=sw(b,k-4)/16384,sw(b,k-2)/16384
    local d=255-y;local h=z-33;local cd=d*.985-h*.174
    local px=120+(x-104)*182/max(cd,12);local py=45-(h*.985+d*.174)*182/max(cd,12)
    local light=.84+min(.16,z*.005)
    rows[i]={px,py,u,v,light,light,light,1,cd}
  end
  for i=1,m,3 do faces[#faces+1]={w(b,k),w(b,k+2),w(b,k+4)};k=k+6 end
  return {key={},verts=rows,faces=faces,tex=image(texture),depth=150}
end
local function loadLab()
  lab={loadLabPart('interiors/oak_lab.bin','interiors/oak_lab.jpg'),loadLabPart('interiors/oak_lab_shelves.bin','interiors/bookshelf.png')}
end
local function renderLab()
  if not lab then loadLab() end
  g.setColor(.71,.80,.77,1);g.rectangle('fill',0,0,240,160)
  g.setColor(.43,.57,.54,1);g.rectangle('fill',0,72,240,88)
  return depth.draw(lab,3,1,lab)
end
local function project(x,y,z)
  local d=74+z;return 120+x*126/d,83+(9-y)*126/d,d
end
local function loadForest()
  foliage=loadLocal('selection/intro_foliage.lua')
  forestParts={}
  for _,m in ipairs(foliage) do m.tex=image(m.path) end
  local function place(which,x,z,h,yaw,tint)
    local m=foliage[which];local verts={};local c,s=cos(yaw),sin(yaw)
    for i,v in ipairs(m.rows) do
      local px,py,d=project(x+(v[1]*c+v[3]*s)*h,v[2]*h,z+(-v[1]*s+v[3]*c)*h)
      verts[i]={px,py,v[4],v[5],tint*.80,tint,tint*.88,1,d}
    end
    forestParts[#forestParts+1]={key={},verts=verts,faces=m.faces,tex=m.tex,depth=74+z}
  end
  for layer=1,3 do
    for i=-5,5 do place(1,i*(22+layer*4)+(layer%2)*10,25+layer*19,44+((i+10)%3)*7,(i+layer)*.6,.56+layer*.08) end
  end
  for i=-4,4 do place(3,i*16,27+(i%3)*5,10+(i%2)*3,i*.9,.72) end
  for i=-7,7 do place(2,i*8,-19+(i%3)*2,5+(i%3),i*.83,.78) end
end
local function renderForest()
  if not forestParts then loadForest() end
  g.setColor(.12,.23,.31,1);g.rectangle('fill',0,0,240,160)
  for i=0,7 do g.setColor(.12+i*.012,.23+i*.012,.31+i*.009,1);g.rectangle('fill',0,16+i*8,240,8) end
  -- Perspective ground and subtle tile-like patches, kept clear under combatants.
  g.setColor(.31,.42,.25,1);g.rectangle('fill',0,83,240,77)
  for i=0,8 do local x=(i*53)%250-10;local y=94+(i%4)*13;g.setColor(.28,.38,.22,1);g.ellipse('fill',x,y,15+(y-94)*.3,2+(y-94)*.08) end
  return depth.draw(forestParts,3,1,forestParts)
end
-- The scenery is static; render once to a scene-local texture, not fifty
-- foliage draw calls or thousands of lab vertices on every movie frame.
local backgrounds={}
local function cached(key,fn)
  if not backgrounds[key] then
    g.push('all')
    local ok,c=pcall(function()
      local c=g.newCanvas(720,480,{format='rgba8',dpiscale=1});c:setFilter('linear','linear')
      g.setCanvas(c);g.origin();g.scale(3,3);g.setScissor();g.setShader();g.setDepthMode();g.setBlendMode('alpha');g.clear(0,0,0,0)
      if not fn() then c:release();return nil end
      return c
    end)
    g.pop();if not ok or not c then return false end
    backgrounds[key]=c
  end
  g.push('all');g.setShader();g.setDepthMode();g.setColor(1,1,1,1);g.setBlendMode('alpha','premultiplied');g.draw(backgrounds[key],0,0,0,1/3,1/3);g.pop()
  return true
end
function S.lab() return cached('lab',renderLab) end
function S.forest() return cached('forest',renderForest) end
return S
