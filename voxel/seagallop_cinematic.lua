-- Visual-only replacement of the engine 0.4.8 Seagallop.draw routine.
-- The native start/update/stop, audio, fades and warp callbacks are untouched.
local use=...
local Ferry={}
local Field=use('seagallop_field')
local DayNight,Engine=use('daynight'),use('engine')
local W,H,RES=240,160,3
local SHIP=[[
varying vec4 vBoat;
#ifdef VERTEX
attribute vec4 BoatColor;
uniform vec2 uCenter;
uniform float uDir;
uniform float uTime;
uniform vec3 uTint;
uniform float uNight;
vec4 position(mat4 transform_projection, vec4 vertex_position) {
  vec3 q=vertex_position.xyz;
  // Approved model's bow points along -X. Rotate the whole hull, not a sprite mirror.
  q.xz *= -uDir;
  float roll=0.038*sin(uTime*4.0), pitch=0.025*sin(uTime*3.4);
  q.y += q.z*roll+q.x*pitch;
  q.y += 0.08*sin(uTime*5.0);
  float px=uCenter.x+q.x*14.0;
  float py=uCenter.y+(q.z*0.82-q.y*0.57)*14.0;
  vec4 p=transform_projection*vec4(px,py,0.0,1.0);
  p.z=-(q.z*0.57+q.y*0.82)*0.15*p.w;
  vBoat=vec4(mix(BoatColor.rgb*uTint,vec3(1.0,0.79,0.38),BoatColor.a*uNight*0.92),1.0);
  return p;
}
#endif
#ifdef PIXEL
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {return vBoat;}
#endif
]]
local WATER=[[
uniform float uTime;
uniform float uDir;
uniform float uCenter;
uniform vec3 uTint;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc){
  vec2 p=sc/3.0;
  float x=p.x+uDir*uTime*118.0, y=p.y;
  float wave=sin(x*.15+sin(y*.22)*1.8)+sin(x*.07-y*.31+uTime*1.8)*.55;
  vec3 sea=mix(vec3(.12,.38,.61),vec3(.23,.55,.74),clamp(.5+wave*.23,0.,1.));
  float crest=smoothstep(1.18,1.48,wave);
  vec2 cells=vec2(floor(x/8.),floor(y/3.5));
  float fleck=step(.76,hash(cells))*smoothstep(.10,.35,fract(x/8.))*(1.-smoothstep(.65,.95,fract(x/8.)));
  sea+=vec3(.28,.31,.30)*crest*fleck;
  // Two wakes originate at the rear of the catamaran, merge and spread out.
  float d=(uCenter-p.x)*uDir-34.0;
  float age=max(0.,d);
  float width=3.1+age*.065;
  float lane=7.2+age*.026;
  float off=abs(y-88.0);
  float edge=abs(off-lane);
  float jitter=sin(p.x*.83+y*1.13+uTime*11.)*1.7+sin(p.x*1.79-y*1.3)*.65;
  float foam=(1.-smoothstep(width-1.8,width+1.8,edge+jitter))*smoothstep(-5.,3.,d)*(1.-smoothstep(100.,190.,age));
  float centerFoam=(1.-smoothstep(2.,6.+age*.04,off))*smoothstep(4.,24.,d)*.64*(1.-smoothstep(80.,180.,age));
  float noise=hash(floor(vec2(x*.7,y*1.2)));
  foam=max(foam,centerFoam)*(.68+.32*noise);
  sea=mix(sea,vec3(.85,.95,.99),foam);
  // Bow spray hugs the waterline; direction is exactly the native route direction.
  float bow=(p.x-uCenter)*uDir-34.;
  float splash=(1.-smoothstep(2.,9.,abs(bow)))*(1.-smoothstep(5.,13.,off))*.7*(.4+.6*noise);
  sea=mix(sea,vec3(.83,.94,.99),splash);
  return vec4(sea*uTint,1.);
}
]]
local resources,failed,installed
local function center(run)
  local tick=math.max(0,tonumber(run.tick) or 0)
  local function ease(v) v=math.max(0,math.min(1,v));return v*v*(3-2*v) end
  -- Enter, hold a tracking shot, then exit before the original fade finishes.
  local x=-48+168*ease(tick/32)+168*ease((tick-108)/42)
  local dir=run.direction==1 and 1 or -1
  return dir==1 and x or W-x,dir,tick/60
end
Ferry.center=center
local function init(mod)
  if resources then return resources end
  local g=love.graphics
  local raw=assert(mod:read('assets/ships/seagallop.bin'))
  local n,k=love.data.unpack('<I4',raw)
  assert(n>0 and n%3==0 and #raw==4+n*16,'invalid ferry geometry')
  local rows={}
  for i=1,n do
    local x,y,z,r,b,c,a
    x,y,z,r,b,c,a,k=love.data.unpack('<fffBBBB',raw,k)
    rows[i]={x,y,z,r/255,b/255,c/255,a/255}
  end
  local canvas=g.newCanvas(W*RES,H*RES,{format='rgba8',dpiscale=1})
  canvas:setFilter('linear','linear')
  resources={canvas=canvas,depth=g.newCanvas(W*RES,H*RES,{format='depth24',readable=false,dpiscale=1}),
    ship=g.newShader(SHIP),water=g.newShader(WATER),
    mesh=g.newMesh({{'VertexPosition','float',3},{'BoatColor','float',4}},rows,'triangles','static')}
  return resources
end
local function render(mod,run)
  local g=love.graphics
  local r=init(mod)
  local cx,dir,t=center(run)
  local dn=DayNight.at(DayNight.hour(mod.options:get('daynight') or 'game',Engine))
  local night=math.max(0,math.min(1,(1-dn.tint[1])*2))
  g.setCanvas({r.canvas,depthstencil=r.depth})
  g.origin();g.scale(RES,RES);g.setScissor();g.setShader();g.setDepthMode()
  g.setBlendMode('replace');g.setColor(1,1,1,1);g.setMeshCullMode('none')
  g.clear(0,0,0,1,false,1)
  g.setScissor(0,24*RES,W*RES,112*RES)
  g.setShader(r.water);r.water:send('uTime',t);r.water:send('uDir',dir);r.water:send('uCenter',cx);r.water:send('uTint',dn.tint)
  g.rectangle('fill',0,24,W,112)
  g.setShader(r.ship);g.setDepthMode('less',true)
  r.ship:send('uCenter',{cx,88});r.ship:send('uDir',dir);r.ship:send('uTime',t)
  r.ship:send('uTint',dn.tint);r.ship:send('uNight',night)
  g.draw(r.mesh)
  g.setShader();g.setDepthMode();g.setScissor()
  return r.canvas
end
function Ferry.install(mod)
  if installed then return true end
  local Sea=Engine.get('src.ui.game3.seagallop')
  if not Sea or type(Sea.draw)~='function' then return false end
  local nativeDraw=Sea.draw
  Sea.draw=function(...)
    local run=Sea._run
    if run then Field.travel(run) end
    if failed or not run or not love or not love.graphics then return nativeDraw(...) end
    local g=love.graphics
    g.push('all')
    local ok,canvas=pcall(render,mod,run)
    g.pop()
    if not ok then
      failed=true
      mod.log:warn('3D ferry unavailable; using native travel visuals: %s',tostring(canvas))
      return nativeDraw(...)
    end
    g.push('all')
    g.setShader();g.setDepthMode();g.setColor(0,0,0,1)
    -- Match native letterboxing and draw inside its original logical viewport.
    g.rectangle('fill',-800,-600,2400,1800)
    g.setColor(1,1,1,1);g.setBlendMode('alpha','premultiplied')
    g.draw(canvas,0,0,0,1/RES,1/RES)
    g.pop()
  end
  installed=true
  return true
end
return Ferry
