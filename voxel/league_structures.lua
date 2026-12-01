-- Static, map-owned League structures. Native ROM collision and HF remain authoritative.
local use=...
local models=use('league_structure_meshes')
local sites=use('league_structure_sites')
local M={}
local texture
local function white()
  if not texture then
    local d=love.image.newImageData(1,1);d:setPixel(0,0,1,1,1,1)
    texture=love.graphics.newImage(d);d:release()
  end
  return texture
end
function M.append(batches,fmt,name,cell,grid,owner,surface,tick)
  if name~='IndigoPlateau_Exterior' and name~='Route23' then return end
  if grid.cols~=24 or grid.rows~=(name=='Route23' and 160 or 20) then return end
  local groups={}
  local function match(x,y,mid,solid)
    local c=cell(x,y)
    return c and not c.border and c.mid==mid and not c.warpDoor and not c.caveDoor and (not solid or c.kind=='solid')
  end
  local function append(model,chunk,transform)
    local v={}
    for i,p in ipairs(model.v) do
      local x,y,z=transform(p)
      if not z then return end
      v[i]={x,y,z,.5,.5,0,0,p[4],p[5],p[6],1}
    end
    local g=groups[chunk]
    if not g then g={v={},i={},x0=math.huge,y0=math.huge,x1=-math.huge,y1=-math.huge};groups[chunk]=g end
    local base=#g.v
    for _,p in ipairs(v) do
      g.v[#g.v+1]=p;g.x0=math.min(g.x0,p[1]);g.y0=math.min(g.y0,p[2]);g.x1=math.max(g.x1,p[1]);g.y1=math.max(g.y1,p[2])
    end
    for _,i in ipairs(model.i) do g.i[#g.i+1]=base+i end
    if tick then tick() end
  end
  local function tile(model,q,turn)
    local tx,ty=q[1],q[2]
    if not match(tx,ty,q[3],true) then return end
    local x,y=tx*16+8,ty*16+8
    local z=surface(grid,x,y)
    if z==nil then return end
    append(model,math.floor(ty/12),function(p)
      local a,b=p[1]*16,p[3]*16
      if turn then a,b=-b,a end
      return x+a,y+b,z+p[2]*16
    end)
  end
  if name=='IndigoPlateau_Exterior' then
    for _,q in ipairs(sites.bollards) do tile(models.bollard,q,false) end
    local valid=true
    for _,q in ipairs(sites.stairs) do if not match(q[1],q[2],q[3],false) then valid=false;break end end
    if valid then
      -- Align both flights to the actual native seven-tile stair corridor.
      -- The tread relief rides the smooth existing terrain; side railings keep their GLB height.
      -- Do not edit HF surface, native collision, warp, building or original guardian assets.
      for _,model in ipairs({models.stairUpper,models.stairLower,models.stairLanding}) do
        append(model,2,function(p)
          local tx=p[1];local ty=13+(p[3]-13.3)*6.999/7.055
          local x,y=tx*16,math.max(208,math.min(319.984,ty*16))
          local z=surface(grid,x,y)
          if z==nil then return x,y,nil end
          local ref=-.1-(p[3]-13.35)*1.5/6.7
          local offset=(p[2]-ref)*16
          -- Keep the central walking strip visually close to the native ramp.
          if tx>=10 and tx<=13 then offset=math.min(1.4,offset) end
          return x,y,z+offset+1.1
        end)
      end
    end
  else
    for _,q in ipairs(sites.maze) do tile(models.maze,q,false) end
    for _,q in ipairs(sites.guardians) do tile(models.guardian,q,false) end
    for _,q in ipairs(sites.walls) do tile(models.wall,q,q[4]==1) end
    for _,q in ipairs(sites.arches) do
      local tx,ty=q[1],q[2]+2
      local valid=true
      for i=0,4 do
        if not match(tx+i,ty,q[3+i],i==0 or i==4) then valid=false;break end
        local c=cell(tx+i,ty)
        if i>0 and i<4 and c.kind=='solid' then valid=false;break end
      end
      if valid then
        local x,y=(tx+2.5)*16,(ty+.5)*16
        local left,right=surface(grid,(tx+.5)*16,y),surface(grid,(tx+4.5)*16,y)
        if left~=nil and right~=nil then
          append(models.arch,math.floor(ty/12),function(p)
            -- A 3-tile open span, both feet on the original blocked gate columns.
            local a=p[1]*1.075
            local z=left+(right-left)*math.max(0,math.min(1,(a+2)/4))
            return x+a*16,y+p[3]*16,z+p[2]*16
          end)
        end
      end
    end
  end
  for _,g in pairs(groups) do
    if #g.i>0 then
      local mesh=love.graphics.newMesh(fmt,g.v,'triangles','static');mesh:setVertexMap(g.i)
      batches[#batches+1]={kind='leagueStructures',texture=white(),owner=tostring(owner),mesh=mesh,x0=g.x0,y0=g.y0,x1=g.x1,y1=g.y1}
      if tick then tick() end
    end
  end
end
return M
