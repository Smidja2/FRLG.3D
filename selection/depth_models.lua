-- Scene-local depth renderer for projected 3D models. All material groups share
-- one depth buffer, including the eye decals. No changes to Ranch assets.
local D={}
local g=love.graphics
local target,shader,failed
local verified=setmetatable({},{__mode="k"})
local usePainter=setmetatable({},{__mode="k"})
local meshes=setmetatable({},{__mode='k'})
local format={{'VertexPosition','float',2},{'VertexTexCoord','float',2},{'VertexColor','float',4},{'VertexDepth','float',1}}
local source=[[
#ifdef VERTEX
attribute float VertexDepth;
vec4 position(mat4 transform_projection, vec4 vertex_position) {
  vec4 p = transform_projection * vertex_position;
  // CPU projection gives screen coordinates and positive camera-space depth.
  // Restoring clip w enables perspective-correct interpolation of texture UVs.
  float w = max(VertexDepth, 0.01);
  p *= w;
  p.z = (1.0 - 8.0 / w) * w;
  return p;
}
#endif
#ifdef PIXEL
extern float alphaCut;
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
  vec4 c = Texel(tex,uv) * color;
  if (c.a < alphaCut) discard;
  return c;
}
#endif
]]
-- Check actual alpha coverage on first onscreen draw per model. Readback is
-- deliberately not performed every frame; offscreen actors are not failures.
local function bounds(parts,res)
  local x0,y0,x1,y1=math.huge,math.huge,-math.huge,-math.huge
  for _,p in ipairs(parts) do for _,v in ipairs(p.verts) do
    if v[1]==v[1] and v[2]==v[2] then x0=math.min(x0,v[1]);y0=math.min(y0,v[2]);x1=math.max(x1,v[1]);y1=math.max(y1,v[2]) end
  end end
  if x0==math.huge then return 0,0,0,0 end
  x0=math.max(0,math.floor(x0*res));y0=math.max(0,math.floor(y0*res));x1=math.min(240*res,math.ceil(x1*res));y1=math.min(160*res,math.ceil(y1*res))
  return x0,y0,x1-x0,y1-y0
end
local function coverage(parts,res,key)
  if verified[key] then return true end
  local x,y,w,h=bounds(parts,res)
  if w<=0 or h<=0 then return true end -- intentionally outside the camera
  local ok,data=pcall(target.color.newImageData,target.color,1,1,x,y,w,h)
  if not ok or not data then return nil end -- backend cannot read back; no false success assertion
  local step=math.max(1,math.floor(math.min(w,h)/32));local visible=false
  for j=0,h-1,step do for i=0,w-1,step do local _,_,_,a=data:getPixel(i,j);if a>.08 then visible=true;break end end;if visible then break end end
  if data.release then data:release() end
  if visible then verified[key]=true end
  return visible
end
-- Conservative cross-material triangle ordering for unsupported depth backends.
-- Used only on failure; never claims to be equivalent to per-pixel depth.
local function painter(parts,res,opacity)
  local order={};local x,y,w,h=bounds(parts,1)
  if w<=0 or h<=0 then return true end
  for _,p in ipairs(parts) do for _,f in ipairs(p.faces) do
    local a,b,c=p.verts[f[1]],p.verts[f[2]],p.verts[f[3]]
    if a and b and c then order[#order+1]={p=p,f=f,d=(a[9]+b[9]+c[9])/3} end
  end end
  if #order==0 then return false end
  table.sort(order,function(a,b)return a.d>b.d end)
  g.push('all')
  local ok=pcall(function()
    g.setShader();g.setDepthMode();g.setMeshCullMode('none');g.setBlendMode('alpha');g.setColor(1,1,1,opacity or 1)
    local i=1
    while i<=#order do
      local p=order[i].p;local rows={}
      repeat
        for _,j in ipairs(order[i].f) do local v=order[i].p.verts[j];rows[#rows+1]={v[1],v[2],v[3],v[4],v[5],v[6],v[7],v[8]} end
        i=i+1
      until i>#order or order[i].p.tex~=p.tex
      local mesh=g.newMesh(rows,'triangles','stream');mesh:setTexture(p.tex);g.draw(mesh);mesh:release()
    end
  end)
  g.pop();return ok
end
function D.draw(parts,res,opacity,owner)
  if #parts==0 then return false end
  if failed then return painter(parts,res,opacity) end
  local key=owner or parts[1].key
  if usePainter[key] then return painter(parts,res,opacity) end
  res=math.max(1,math.min(4,math.ceil(res or 3)))
  g.push('all')
  local ok,err=pcall(function()
    if not shader then shader=g.newShader(source) end
    if not target or target.res~=res then
      local color=g.newCanvas(240*res,160*res,{format='rgba8',dpiscale=1})
      local depth=g.newCanvas(240*res,160*res,{format='depth24',readable=false,dpiscale=1})
      color:setFilter('linear','linear')
      if target then target.color:release();target.depth:release() end
      target={color=color,depth=depth,res=res}
    end
    g.setCanvas({target.color,depthstencil=target.depth});g.origin();g.scale(res,res)
    g.setScissor();g.setShader(shader);g.setMeshCullMode('none');g.setColor(1,1,1,1)
    g.clear(0,0,0,0,false,1)
    local function draw(p,transparent)
      local k=p.key;local entry=meshes[k]
      if not entry or entry.n~=#p.verts then
        if entry then entry.mesh:release() end
        local mesh=g.newMesh(format,#p.verts,'triangles','dynamic')
        local indices={};for _,f in ipairs(p.faces) do for j=1,3 do indices[#indices+1]=f[j] end end
        mesh:setVertexMap(indices);entry={mesh=mesh,n=#p.verts};meshes[k]=entry
      end
      entry.mesh:setTexture(p.tex);entry.mesh:setVertices(p.verts)
      shader:send('alphaCut',transparent and .025 or .45)
      g.setDepthMode('lequal',not transparent)
      g.setBlendMode('alpha');g.draw(entry.mesh)
    end
    -- Opaque/cutout first, then genuinely translucent parts without depth writes.
    local transparent={}
    for _,p in ipairs(parts) do if p.translucent then transparent[#transparent+1]=p else draw(p,false) end end
    table.sort(transparent,function(a,b)return (a.depth or 0)>(b.depth or 0) end)
    for _,p in ipairs(transparent) do draw(p,true) end
  end)
  g.pop()
  if not ok then failed=true;return painter(parts,res,opacity) end
  local visible=coverage(parts,res,key)
  if visible==false then
    -- Don't accept an empty GPU layer. Try the independent painter path in
    -- the same offscreen target and verify that it actually writes pixels.
    g.push('all');g.setCanvas(target.color);g.origin();g.scale(res,res);g.setScissor();g.clear(0,0,0,0)
    local drawn=painter(parts,res,1);g.pop()
    if not drawn or coverage(parts,res,key)==false then return false,'empty model layer' end
    usePainter[key]=true
  end
  g.push('all');g.setShader();g.setDepthMode();g.setBlendMode('alpha','premultiplied')
  local a=opacity or 1;g.setColor(a,a,a,a);g.draw(target.color,0,0,0,1/res,1/res);g.pop()
  return true
end
return D
