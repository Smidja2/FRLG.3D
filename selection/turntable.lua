
local mod,localModule=...
local V={}
local sin,cos,pi=math.sin,math.cos,math.pi
local min,max,abs=math.min,math.max,math.abs
local names={'Red','Green','Blue'}
local keys={'red','leaf','blue'}
local starters={'Bulbasaur','Charmander','Squirtle'}
local starterColors={
  {0.46,0.78,0.58,1},
  {0.98,0.62,0.35,1},
  {0.48,0.72,0.98,1},
}
local TAU=2*pi
local STEP=TAU/3
local models, pokemon
local pokemonKeys={'pokemon_bulbasaur','pokemon_squirtle','pokemon_charmander'}
-- Red/Bulbasaur, Green/Squirtle, Blue/Charmander as in reference.
local starterSpecies={1,7,4}
local displayNames={'Bulbasaur','Squirtle','Charmander'}
local starterIds={1,3,2} -- preserve V3 canonical starter-choice indices
local animator=localModule('assets/runtime/animation_engine.lua',mod,localModule)
local function u16(b,i) local a,c=b:byte(i,i+1);return a+c*256 end
local function u32(b,i) local a,c,d,e=b:byte(i,i+3);return a+c*256+d*65536+e*16777216 end
local function s32(b,i) local n=u32(b,i);return (n>=2147483648 and n-4294967296 or n)/1e6 end
local function loadModel(key,height)
  local b=assert(mod:read('selection/assets/render/'..key..'_rest.bin'))
  local n,m=u32(b,1),u32(b,5)
  assert(n>0 and m%3==0 and #b==8+n*24+m*2,'bad model '..key)
  local base,faces={},{}
  local low,high=math.huge,-math.huge
  for i=1,n do
    local at=9+(i-1)*24
    local v={}
    for j=1,6 do v[j]=s32(b,at+(j-1)*4) end
    low=min(low,v[2]);high=max(high,v[2]);base[i]=v
  end
  for i=1,m,3 do
    local at=9+n*24+(i-1)*2
    faces[#faces+1]={u16(b,at),u16(b,at+2),u16(b,at+4)}
  end
  local tex=assert(mod.assets:image('selection/assets/textures/'..key..'.png'))
  tex:setFilter('nearest','nearest')
  local g=love.graphics
  local mesh=g.newMesh(n,'triangles','dynamic')
  mesh:setTexture(tex)
  return {key=key,base=base,faces=faces,tex=tex,mesh=mesh,scale=(height or 15)/(high-low),low=low}
end
function V.new()
  if not models then
    local a={}
    for i,k in ipairs(keys) do a[i]=loadModel(k) end
    models=a
    pokemon={}
    for i,k in ipairs(pokemonKeys) do pokemon[i]=loadModel(k,({6.1,7.2,7.5})[i]) end
  end
  return {
    mode='trainer',
    index=1,angle=0,from=0,target=0,elapsed=0.7,
    starterIndex=1,starterAngle=0,starterFrom=0,starterTarget=0,starterElapsed=0.7,
    duration=0.7,clock=0,head={0,0,0},denied=0,phaseTime=0,message='trainer',messageTimer=0,
  }
end
function V.rotate(s,delta)
  s.index=(s.index-1+delta)%3+1
  s.from=s.angle
  s.target=s.target+delta*STEP
  s.elapsed=0
  if s.mode=='trainer' then
    s.starterIndex=s.index
    s.starterFrom=s.starterAngle
    s.starterTarget=s.starterTarget+delta*STEP
    s.starterElapsed=0
  end
end
function V.rotateStarter(s,delta)
  s.starterIndex=(s.starterIndex-1+delta)%3+1
  s.starterFrom=s.starterAngle
  s.starterTarget=s.starterTarget+delta*STEP
  s.starterElapsed=0
end
function V.backToTrainer(s)
  s.mode='trainer';s.message='trainer';s.starterIndex=s.index
  s.starterFrom=s.starterAngle
  local d=(s.angle-s.starterAngle+pi)%TAU-pi
  s.starterTarget=s.starterAngle+d;s.starterElapsed=0
end
function V.choice(s) return starterIds[s.starterIndex] end
function V.step(s,dt)
  s.clock=s.clock+dt
  s.phaseTime=(s.phaseTime or 0)+dt
  s.elapsed=min(s.duration,s.elapsed+dt)
  local t=s.elapsed/s.duration; t=t*t*(3-2*t)
  s.angle=s.from+(s.target-s.from)*t
  if s.elapsed>=s.duration then s.angle=s.target%TAU;s.target=s.angle;s.from=s.angle end
  s.starterElapsed=min(s.duration,s.starterElapsed+dt)
  local u=s.starterElapsed/s.duration; u=u*u*(3-2*u)
  s.starterAngle=s.starterFrom+(s.starterTarget-s.starterFrom)*u
  if s.starterElapsed>=s.duration then s.starterAngle=s.starterTarget%TAU;s.starterTarget=s.starterAngle;s.starterFrom=s.starterAngle end
  for i=1,3 do
    local want=i==s.index and s.elapsed>=s.duration*0.55 and 1 or 0
    local rate=dt/0.28
    s.head[i]=s.head[i]+max(-rate,min(rate,want-s.head[i]))
  end
  s.denied=max(0,s.denied-dt)
  s.messageTimer=max(0,(s.messageTimer or 0)-dt)
end
local pitch=math.rad(32)
local cp,sp=cos(pitch),sin(pitch)
local cameraDist=76
local cameraY=5+cameraDist*sp
local cameraZ=cameraDist*cp
local focal=170
local function project(x,y,z)
  local yy=y-5
  local depth=cameraDist-yy*sp-z*cp
  depth=max(4,depth)
  return 120+x*focal/depth,64-(yy*cp-z*sp)*focal/depth,depth
end
local function ring(cx,cy,cz,r,n)
  local pts={}
  for j=0,n-1 do
    local a=j*TAU/n
    local x,y=project(cx+r*sin(a),cy,cz+r*cos(a))
    pts[#pts+1]=x;pts[#pts+1]=y
  end
  return pts
end
local function fillRing(g,x,y,z,r,color)
  g.setColor(color);g.polygon('fill',ring(x,y,z,r,64))
end
-- Textured top of the selection stage. The texture is loaded once and
-- the disk is tessellated to keep its UVs aligned under perspective.
local stageMesh,stageTexture,stageUnavailable
local function drawStageTop(g)
  if stageUnavailable then return false end
  if not stageMesh then
    local ok,err=pcall(function()
      stageTexture=assert(mod.assets:image('selection/assets/textures/pokeball_stage.png'))
      stageTexture:setFilter('linear','linear')
      local verts={}
      local function vertex(r,a)
        local x,z=r*sin(a),r*cos(a)
        local px,py=project(x*23.7,0,z*23.7)
        return {px,py,0.5+x*0.487,0.5+z*0.487,1,1,1,1}
      end
      local n,steps=64,8
      for j=0,n-1 do
        local a,b=j*TAU/n,(j+1)*TAU/n
        for k=0,steps-1 do
          local r0,r1=k/steps,(k+1)/steps
          verts[#verts+1]=vertex(r0,a);verts[#verts+1]=vertex(r1,a);verts[#verts+1]=vertex(r1,b)
          if k>0 then
            verts[#verts+1]=vertex(r0,a);verts[#verts+1]=vertex(r1,b);verts[#verts+1]=vertex(r0,b)
          end
        end
      end
      local mesh=g.newMesh(verts,'triangles','static')
      mesh:setTexture(stageTexture);stageMesh=mesh
    end)
    if not ok then stageUnavailable=true;return false end
  end
  g.setColor(1,1,1,1);g.draw(stageMesh)
  return true
end
local function drawRows(g,m,pos,x,z,yaw)
  local c,s=cos(yaw),sin(yaw)
  local verts,depth={},{}
  for i,p in ipairs(pos) do
    local xx,yy,zz=p[1]*m.scale,(p[2]-m.low)*m.scale,p[3]*m.scale
    local px,py,d=project(x+xx*c+zz*s,yy,z-xx*s+zz*c)
    local uv=m.base[i]
    local light=max(0.72,min(1,0.67+(uv[6] or 1)*0.33))
    verts[i]={px,py,uv[4],uv[5],light,light,light,1};depth[i]=d
  end
  local order={}
  for _,f in ipairs(m.faces) do order[#order+1]={f,(depth[f[1]]+depth[f[2]]+depth[f[3]])/3} end
  table.sort(order,function(a,b)return a[2]>b[2] end)
  local idx={}
  for _,q in ipairs(order) do local f=q[1];idx[#idx+1]=f[1];idx[#idx+1]=f[2];idx[#idx+1]=f[3] end
  m.mesh:setVertices(verts);m.mesh:setVertexMap(idx)
  g.setColor(1,1,1,1);g.draw(m.mesh)
end
-- Leaf uses the supplied selection-only rigid mesh, not the outdoor rig.
-- Depth-test her triangles per pixel; average triangle sorting can draw hair
-- across the face even if the actual hair and face geometry is correct.
local leafDepth,leafDepthFailed
local leafRenderScale=3
local function drawLeafDepth(g,m,pos,x,z,yaw)
  if leafDepthFailed then return false end
  g.push('all')
  local ok,err=pcall(function()
    local res=max(1,min(6,math.ceil(leafRenderScale)))
    if not leafDepth or leafDepth.res~=res then
      local canvas=g.newCanvas(240*res,160*res,{format='rgba8',dpiscale=1})
      local depth=g.newCanvas(240*res,160*res,{format='depth24',readable=false,dpiscale=1})
      local shader=g.newShader([[
        attribute float VertexDepth;
        vec4 position(mat4 transform_projection, vec4 vertex_position) {
          vec4 p = transform_projection * vertex_position;
          float w = 8.0 / max(0.0001, 1.0 - VertexDepth);
          p *= w;
          p.z = VertexDepth * p.w;
          return p;
        }
      ]])
      local mesh=g.newMesh({{'VertexPosition','float',2},{'VertexTexCoord','float',2},
        {'VertexColor','float',4},{'VertexDepth','float',1}},#m.base,'triangles','dynamic')
      local indices={}
      for _,f in ipairs(m.faces) do for k=1,3 do indices[#indices+1]=f[k] end end
      mesh:setVertexMap(indices);mesh:setTexture(m.tex)
      canvas:setFilter('linear','linear')
      leafDepth={canvas=canvas,depth=depth,shader=shader,mesh=mesh,res=res}
    end
    local r=leafDepth
    g.setCanvas({r.canvas,depthstencil=r.depth})
    g.origin();g.scale(r.res,r.res);g.setScissor();g.setShader(r.shader)
    g.setDepthMode('less',true);g.setBlendMode('replace');g.setMeshCullMode('none')
    g.clear(0,0,0,0,false,1)
    local verts={};local c,si=cos(yaw),sin(yaw)
    for i,v in ipairs(pos) do
      local xx,yy,zz=v[1]*m.scale,(v[2]-m.low)*m.scale,v[3]*m.scale
      local px,py,d=project(x+xx*c+zz*si,yy,z-xx*si+zz*c)
      local uv=m.base[i];local light=max(0.72,min(1,0.67+(uv[6] or 1)*0.33))
      verts[i]={px,py,uv[4],uv[5],light,light,light,1,1-8/d}
    end
    r.mesh:setVertices(verts);g.setColor(1,1,1,1);g.draw(r.mesh)
  end)
  g.pop() -- restore caller's canvas, transform, depth and shader state
  if not ok then
    leafDepthFailed=true;mod.log:warn('Leaf selection depth unavailable: %s',tostring(err));return false
  end
  g.push('all');g.setShader();g.setDepthMode();g.setColor(1,1,1,1)
  g.setBlendMode('alpha','premultiplied');g.draw(leafDepth.canvas,0,0,0,1/leafDepth.res,1/leafDepth.res);g.pop()
  return true
end
local function actor(g,m,x,z,yaw,head,t)
  local look=min(math.rad(31),math.atan((cameraY-12)/max(1,cameraZ-z)))*head
  local pos
  if m.key=='leaf' then
    -- Selection-only GLB has a separately authored HEAD node. Rotate all
    -- of its vertices around the same neck pivot, including the long hair.
    -- Never blend the head rotation by vertex height (causes clipping).
    local breath=0.025*sin(t*2.3)
    local headStart=454
    local pivotY,pivotZ=6.0,0.65
    local c,si=cos(-look),sin(-look)
    pos={}
    for i,v in ipairs(m.base) do
      if i>=headStart then
        local dy,dz=v[2]-pivotY,v[3]-pivotZ
        pos[i]={v[1],pivotY+dy*c-dz*si+breath,pivotZ+dy*si+dz*c}
      else
        local w=max(0,min(1,(v[2]-m.low)/pivotY))
        pos[i]={v[1],v[2]+breath*w,v[3]}
      end
    end
    if drawLeafDepth(g,m,pos,x,z,yaw) then return end
  else
    pos=assert(animator.evaluate(m.key,'Breathing',t,-look))
  end
  drawRows(g,m,pos,x,z,yaw)
end
-- Prefer the installed Ranch provider. Each part is already a triangle list
-- with {x,y,z,u,v,shade} rows; project those rows into our HUD renderer.
local function ranchModel(i)
  if type(mod.find)~='function' then return nil end
  local ok,h=pcall(mod.find,'RANCH_FIRE_RED_MODELS')
  local api=ok and h and h.exports and h.exports.ranch_models
  if not api or type(api.newRig)~='function' then return nil end
  local b=api.newRig(starterSpecies[i]);if not b or not b.rig then return nil end
  local lo,hi=math.huge,-math.huge
  for _,p in ipairs(b.rig.parts or {}) do for _,v in ipairs(p.rows or {}) do lo=min(lo,v[2]);hi=max(hi,v[2]) end end
  if hi<=lo then return nil end
  return {rig=b.rig,scale=({6.1,7.2,7.5})[i]/(hi-lo),low=lo,meshes={},last=nil}
end
local function drawRanch(g,r,x,z,yaw,t)
  local dt=r.last and max(0,min(0.1,t-r.last)) or 0;r.last=t
  r.rig:update(dt);r.rig:skin(0)
  local parts={}
  for j,p in ipairs(r.rig.parts or {}) do
    local rows=p.rows
    if rows and #rows>=3 and #rows%3==0 and p.texture then
      local m=r.meshes[j]
      if not m or #m.base~=#rows then
        local mesh=g.newMesh(#rows,'triangles','dynamic')
        local faces={};for k=1,#rows,3 do faces[#faces+1]={k,k+1,k+2} end
        m={mesh=mesh,faces=faces,scale=r.scale,low=r.low};r.meshes[j]=m
      end
      m.base=rows;m.mesh:setTexture(p.texture)
      parts[#parts+1]=m
    end
  end
  if #parts==0 then return false end
  -- Parts generally cover separate body regions; sort their mean depths.
  local c,si=cos(yaw),sin(yaw)
  for _,m in ipairs(parts) do
    local d=0;for _,v in ipairs(m.base) do local _,_,q=project(x+(v[1]*c+v[3]*si)*m.scale,(v[2]-m.low)*m.scale,z+(-v[1]*si+v[3]*c)*m.scale);d=d+q end
    m.depth=d/#m.base
  end
  table.sort(parts,function(a,b)return a.depth>b.depth end)
  for _,m in ipairs(parts) do drawRows(g,m,m.base,x,z,yaw) end
  return true
end
local function starter(g,m,i,x,z,yaw,t)
  if m.ranch==nil and not m.ranchTried then
    m.ranchTried=true;local ok,r=pcall(ranchModel,i);if ok then m.ranch=r end
  end
  if m.ranch then
    local ok,drawn=pcall(drawRanch,g,m.ranch,x,z,yaw,t)
    if ok and drawn then return end
    m.ranch=nil
  end
  local pos={};local breath=1+0.018*sin(t*3+i)
  for j,v in ipairs(m.base) do pos[j]={v[1],m.low+(v[2]-m.low)*breath,v[3]} end
  drawRows(g,m,pos,x,z,yaw)
end
local fonts={}
local function text(g,str,y,size,color,scale,x)
  g.setColor(color)
  local px=max(8,math.floor(size*scale+0.5))
  local font=fonts[px]
  if not font then font=g.newFont(px);font:setFilter('linear','linear');fonts[px]=font end
  g.setFont(font)
  local sc=1/scale
  local xx=(x or 120)-font:getWidth(str)*sc/2
  g.print(str,xx,y,0,sc,sc)
end
function V.draw(s,viewport)
  local g=love.graphics
  g.setShader();g.setScissor();g.origin();g.setBlendMode('alpha')
  if g.setDepthMode then g.setDepthMode() end
  local w,h=g.getDimensions()
  if type(viewport)=='table' then w=viewport.width or w;h=viewport.height or h end
  assert(w>0 and h>0,'invalid viewport')
  g.setColor(0.89,0.90,0.91,1);g.rectangle('fill',0,0,w,h)
  local scale=min(w/240,h/160)
  local ox,oy=(w-240*scale)/2,(h-160*scale)/2
  if h>w and type(viewport)=='table' and (viewport.gameHeight or 0)>0 then
    scale=min(w/240,viewport.gameHeight/160)
    ox=(w-240*scale)/2
    oy=max(0,min(h-160*scale,(viewport.gameY or 0)+(viewport.gameHeight-160*scale)/2))
  end
  for i=0,63 do
    local t=i/63
    g.setColor(0.97-0.13*t,0.97-0.10*t,0.98-0.08*t,1)
    g.rectangle('fill',0,i*h/64,w,h/64+1)
  end
  leafRenderScale=scale
  g.translate(ox,oy);g.scale(scale,scale)

  -- One physical stage, two coplanar paths. The Pokemon stand on the
  -- outer track, slightly to the right of their paired trainers.
  fillRing(g,0,-2.0,0,24.6,{0.60,0.63,0.67,0.23})
  fillRing(g,0,-1.2,0,23.7,{0.16,0.16,0.17,1})
  fillRing(g,0,0,0,23.7,{0.38,0.45,0.57,1})
  -- Keep the selection rings around actors, not the old stage track lines.
  drawStageTop(g)
  local actors={}
  for i=1,3 do
    local a=(i-1)*STEP-s.angle
    local x,z=sin(a)*10.8,cos(a)*10.8
    actors[#actors+1]={i=i,x=x,z=z,yaw=a,trainer=true}
    fillRing(g,x,0.07,z,3.1,{0.13,0.17,0.23,0.22})
    if i==s.index then
      g.setColor(1,0.96,0.68,s.mode=='trainer' and 0.95 or 0.35);g.setLineWidth(0.7);g.polygon('line',ring(x,0.09,z,3.9,40))
    end
    local b=(i-1)*STEP-s.starterAngle+0.34
    local px,pz=sin(b)*20.0,cos(b)*20.0
    actors[#actors+1]={i=i,x=px,z=pz,yaw=b,trainer=false}
    fillRing(g,px,0.07,pz,2.6,{0.13,0.17,0.23,0.21})
    if i==s.starterIndex and s.mode=='starter' then
      g.setColor(1,0.96,0.68,0.95);g.setLineWidth(0.8);g.polygon('line',ring(px,0.09,pz,3.65,40))
    end
  end
  table.sort(actors,function(a,b)return a.z<b.z end)
  for _,a in ipairs(actors) do
    if a.trainer then actor(g,models[a.i],a.x,a.z,a.yaw,s.head[a.i],s.clock+a.i*0.37)
    else starter(g,pokemon[a.i],a.i,a.x,a.z,a.yaw,s.clock) end
  end
  text(g,s.mode=='trainer' and 'CHOOSE YOUR TRAINER' or 'CHOOSE YOUR POKEMON',5,8.0,{0.20,0.23,0.29,1},scale)
  -- A single compact dialogue strip ABOVE the stage; bottom center stays
  -- clear for mobile Select/Start and the active character's feet.
  local msg=s.mode=='trainer' and 'Which trainer will you be?' or 'Choose your first partner Pokemon!'
  if s.denied>0 then msg='Blue is your rival. Choose another trainer.' end
  text(g,'PROF. OAK: '..msg,17,5.7,{0.26,0.30,0.37,1},scale)
  local label=s.mode=='trainer' and (names[s.index]..(s.index==3 and ' / RIVAL' or '')) or displayNames[s.starterIndex]
  text(g,label,119,9,{0.16,0.21,0.29,1},scale)
  text(g,s.mode=='trainer' and 'LEFT / RIGHT   -   A: CONFIRM' or 'LEFT / RIGHT   -   A: CHOOSE   -   B: BACK',130,5.5,{0.34,0.38,0.44,1},scale)
end
return V
