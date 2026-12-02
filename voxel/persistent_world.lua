-- Clean map lifecycle. A package owns its heightfield, static art and GPU mesh.
-- No camera bounds, native layout revision, or current-map change invalidates it.
local use = ...
local HF, Cells, Region, Mesher, Scene = use('heightfield'), use('cells'), use('region'), use('mesher'), use('scene')
local Engine = use('engine')
local Ground = use('ground_texture')
local Extra = use('extra_objects')
local Hedge = use('hedges')
local Fence = use('fences')
local Deck = use('wooden_decks')
local Coast = use('coastal_objects')
local Offshore = use('offshore')
local Scenery = use('world_scenery')
local ScenicTrees = use('scenic_trees')
local ScenicProxy = use('scenic_proxy')
local ScenicCoast = use('scenic_coast_skirts')
local SeaFloor = use('sea_floor')
local Landmarks = use('landmarks')
local Ponds = use('ponds')
local Grass = use('tall_grass')
local CoastalEdges = use('coastal_edges')
local CyclingRails = use('cycling_rails')
local OakLab = use('oak_lab')
local Gym = use('gym_interior')
local Cave = use('cave_interior')
local Ember = use('ember_exterior')
local Islands = use('island_exterior')
local Harbor = use('harbor_refinement')
local LeagueStructures = use('league_structures')
local Atmosphere = use('atmosphere')
local W = { maps = {}, jobs = {}, links = {}, tiles = {} }
local function size(d) local l=d and d.midLayout; return l and (l.trueWidth or l.width),l and (l.trueHeight or l.height) end
local variants={}
local function key(id,scale) return tostring(id)..(variants[tostring(id)] or '')..'@'..tostring(scale) end
function W.selectVariant(p)
  local w,h=size(p.def)
  if w~=30 or h~=7 then return end
  local c=Cave.match(p.def,p.mapId)
  if c and c.tunnelVariant then variants[tostring(p.mapId)]=':'..c.asset end
end
local function clock() return love.timer.getTime() end
local function tile(p,c)
  if not c or not c.pair or c.mid==nil then return nil end
  local k=tostring(c.pair)..':'..tostring(c.mid)
  if W.tiles[k] then return W.tiles[k] end
  local nt=Engine.get("src.core.game3.tileset_native")
  local ts=nt and nt._pairs and nt._pairs[c.pair]
  if not (ts and ts.imageData and ts.midToSlot and ts.midToSlot[c.mid]~=nil) then return nil end
  local d=love.image.newImageData(16,16)
  for y=0,15 do for x=0,15 do
    local r,g,b=p.tilePixel(c,x,y)
    if not r then r,g,b=0.38,0.56,0.31 end
    d:setPixel(x,y,r,g,b,1)
  end end
  W.tiles[k]=d; return d
end
local function appendScenicSkirt(v,i,ax,ay,bx,by,az,bz,sea)
  if math.max(az,bz)<=sea+0.1 then return end
  local base=#v
  local low=sea-1
  for _,q in ipairs({{ax,ay,az},{bx,by,bz},{bx,by,math.min(bz,low)},{ax,ay,math.min(az,low)}}) do
    v[#v+1]={q[1],q[2],q[3],.5,.5,0,0,.82,.82,.82,.05}
  end
  -- Double-sided faces: keep the coastal silhouette from either direction.
  for _,j in ipairs({1,2,3,1,3,4,3,2,1,4,3,1}) do i[#i+1]=base+j end
end
local function build(p,scale,tick)
  local w,h=size(p.def)
  local own=Cells.providerFor(p.mapId,p.def,{})
  local cave=own.family=='frlg' and Cave.match(p.def,p.mapId)
  if cave then
    -- No outdoor relief, stitched scenery or procedural voxel geometry in these maps.
    -- Native collision stays in the engine; this grid serves visual height queries only.
    local g={px=0,py=0,cols=w,rows=h,vcols=w*HF.PER,vrows=h*HF.PER,S={},W={},FL={},H={},falls={},slopes={}}
    local batches,nv,tris=Cave.mesh(own,cave,g,tick,Scene.FORMAT)
    if batches then
      if cave.forest then Atmosphere.forest(batches,own,g,Scene.FORMAT) end
      local data=love.image.newImageData(1,1);data:setPixel(0,0,1,1,1,1)
      local tex=love.graphics.newImage(data);data:release()
      local offshore
      if cave.name=='SS_Anne_Open_Deck' then offshore=Harbor.deckOcean(Scene,tick,w,h);g.seaLevel=-11 end
      return {offshore=offshore,mapId=p.mapId,mapName=cave.name,cave=not cave.custom,customZone=cave.custom,customRoom=cave.room,customForest=cave.forest,paintedLab=cave.room or false,cutTrees={},grid=g,pieces={},texture=tex,foliage=batches,flySpots={},verts=nv,tris=tris,
        built={mapId=p.mapId,def=p.def,x0=0,y0=0,x1=w-1,y1=h-1,whole=true,heightScale=scale}}
    end
  end
  local gymSpec=own.family=='frlg' and Gym.match(p.def,p.mapId)
  local gymSignature=gymSpec and Gym.signature(own)
  local data=love.image.newImageData(w*16,h*16)
  for y=0,h-1 do
    for x=0,w-1 do
      local t=tile(own,own.cell(x,y))
      if not t then data:release(); return nil,'tileset not ready' end
      data:paste(t,x*16,y*16,0,0,16,16)
    end
    tick()
  end
  local function color(wx,wy)
    local x,y=math.floor(wx/16),math.floor(wy/16)
    if x<0 or y<0 or x>=w or y>=h then return nil end
    return data:getPixel(math.floor(wx),math.floor(wy))
  end
  local gym=gymSpec
  if gym then
    local signature=gymSignature
    local g=HF.build({cell=own.cell,color=color,shape=own.shape,objectKind=own.objectKind,mapId=p.mapId,family=p.family},0,0,w,h,
      {heightScale=scale,tick=tick,lumps=false,reliefBlock=4,reliefStep=4,indoor=true,rock=false,trees=false,roofs=false,falls=false,foliageReplacement=false})
    g.paintedLab=true
    -- Native floor remains authoritative for movement; no relief under actors.
    for _,z in pairs(g.surface or {}) do z[1],z[2],z[3],z[4]=0,0,0,0 end
    g.hasWater=false;g.falls={}
    local batches,tex,nv,tris=Gym.mesh(own,gym,data,tick,Scene.FORMAT)
    data:release()
    return {mapId=p.mapId,mapName=gym[1],paintedLab=true,gym=true,gymSignature=signature,cutTrees={},grid=g,pieces={},texture=tex,foliage=batches,flySpots={},verts=nv,tris=tris,
      built={mapId=p.mapId,def=p.def,x0=0,y0=0,x1=w-1,y1=h-1,whole=true,heightScale=scale}}
  end
  -- Oak's lab uses only native room geometry and ROM art, no outdoor replacements.
  if OakLab.matches(p.def,p.mapId) then
    local g=HF.build({cell=own.cell,color=color,shape=own.shape,objectKind=own.objectKind,mapId=p.mapId,family=p.family},0,0,w,h,
      {heightScale=scale,tick=tick,lumps=false,reliefBlock=4,reliefStep=4,indoor=true,rock=false,trees=false,roofs=false,falls=false,foliageReplacement=false})
    if OakLab.custom(p.def,p.mapId) then
      local custom={}
      local ok,nv,tris=Scene.appendOakLab(custom,p.mapId,tick)
      if ok then
        -- Only the visual floor height changes. Native game collision, elevation,
        -- event positions, and walkability remain owned by the ROM.
        g.paintedLab=true
        local tex=love.graphics.newImage(data);tex:setFilter('linear','linear');data:release()
        return {mapId=p.mapId,mapName='OakLab',paintedLab=true,cutTrees={},grid=g,pieces={},texture=tex,foliage=custom,flySpots={},verts=nv,tris=tris,
          built={mapId=p.mapId,def=p.def,x0=0,y0=0,x1=w-1,y1=h-1,whole=true,heightScale=scale}}
      end
    end
    -- Retain the original lab path only when dimensions/assets fail validation.
    local pieces,nv,ni={},0,0
    local step=16*HF.PER
    for y=0,g.vrows-1,step do for x=0,g.vcols-1,step do
      local v,i,n,m=Mesher.build(g,HF.VOXEL,tick,{x,y,x+step,y+step})
      pieces[#pieces+1]=Scene.makePiece(v,i,n,m,tick,x*HF.VOXEL,y*HF.VOXEL,math.min(x+step,g.vcols)*HF.VOXEL,math.min(y+step,g.vrows)*HF.VOXEL)
      nv,ni=nv+n,ni+m;tick()
    end end
    local tex=love.graphics.newImage(data);tex:setFilter('nearest','nearest');data:release()
    return {mapId=p.mapId,mapName='OakLab',cutTrees={},grid=g,pieces=pieces,texture=tex,foliage={},flySpots={},verts=nv,tris=ni/3,
      built={mapId=p.mapId,def=p.def,x0=0,y0=0,x1=w-1,y1=h-1,whole=true,heightScale=scale}}
  end
  local name=Region.nameForLayout(own.layout) or ((own.family=="frlg" or p.family=="frlg") and Landmarks.name(own.layout))
  local positions=Ground.positions()
  local pos=name and positions[name]
  local function seamHeight(x,y)
    if not pos then return nil end
    local wx,wy=pos.x+x,pos.y+y
    for other,q in pairs(positions) do
      if other~="SaffronCity" and other~=name and wx>=q.x and wy>=q.y and wx<q.x+q.w and wy<q.y+q.h then
        return Region.namedHeight(other,wx-q.x,wy-q.y),"ground"
      end
    end
  end
  -- All packages use the same global corner height on a shared map edge.
  -- Use unmodified named table samples on BOTH sides, not the locally
  -- softened center field on one side and raw neighbor heights on the other.
  local function seamCorner(x,y)
    if not pos or (x~=0 and x~=w and y~=0 and y~=h) then return nil end
    local wx,wy=pos.x+x,pos.y+y
    local sum,count,other=0,0,false
    for dy=-1,0 do for dx=-1,0 do
      local tx,ty=wx+dx,wy+dy
      for label,q in pairs(positions) do
        if (label~="SaffronCity" or name=="SaffronCity") and tx>=q.x and ty>=q.y and tx<q.x+q.w and ty<q.y+q.h then
          local z=Region.namedHeight(label,tx-q.x,ty-q.y)
          if type(z)=="number" then
            sum,count=sum+z,count+1
            if label~=name then other=true end
          end
          break
        end
      end
    end end
    if other and count>0 then return sum/count end
  end
  -- Existing elevation algorithm; no visible voxel objects are emitted.
  local g=HF.build({cell=own.cell,color=color,shape=own.shape,objectKind=own.objectKind,mapId=p.mapId,family=p.family},0,0,w,h,
    {heightScale=scale,tick=tick,lumps=false,reliefBlock=4,reliefStep=4,
     terrain='art',terraces=true,region=Region.at,rocks='art',rockDepth='deep',rock=true,
     roofs=false,falls=false,indoor=false,foliageReplacement=true,seamHeight=seamHeight,seamCorner=seamCorner})
  local island=own.family=='frlg' and Islands.match(own.layout)
  if island then
    local result=Islands.build(island,g,own,p,scale,Scene,HF,tick,data)
    data:release();return result
  end
  local emberBatches,emberNv,emberNt
  if own.family=='frlg' and Ember.matches(own.layout) then
    local sample
    emberBatches,emberNv,emberNt,sample=Ember.mesh(p.mapId,tick,Scene.FORMAT)
    if emberBatches then
      name='MtEmber_Exterior';Ember.apply(g,own,sample,tick)
    end
  end
  local seaData=Ground.readData(name,w*16,h*16,'SeaMasks')
  if name=='SSAnne_Exterior' then
    -- Flat pier at the original native warp elevation. Surf/collision untouched.
    for y=0,h-1 do for x=0,w-1 do
      local k=y*w+x+1
      if g.surface[k] then g.surface[k]={0,0,0,0} end
    end;tick() end
  end
  if name=='FiveIsland_MemorialPillar' then
    local z=HF.surfaceAt(g,144,712) or 0
    local valid=true;for _,q in ipairs(Landmarks.memorialTiles) do local c=own.cell(q[1],q[2]);if not c or c.mid~=q[3] then valid=false;break end end
    g.memorial=valid
    for _,q in ipairs(valid and Landmarks.memorialTiles or {}) do
      local c=own.cell(q[1],q[2]);if c and c.mid==q[3] then
        local k=q[2]*w+q[1]+1;g.surface[k]={z,z,z,z}
        for yy=0,15 do for xx=0,15 do data:setPixel(q[1]*16+xx,q[2]*16+yy,data:getPixel(q[4]*16+(q[2]==40 and xx or xx%8),q[5]*16+yy)) end end
      end
    end
  end
  local flatDeck = ({Route12=16,Route13=16,VermilionCity=0})[name]
  if flatDeck~=nil then
    local locked={}
    for _,o in ipairs(Deck.maps[name] or {}) do
      local x,y=o[1],o[2];local c=own.cell(x,y)
      if c and c.mid==o[3] then
        for dy=0,1 do for dx=0,1 do locked[(y+dy)*(w+1)+x+dx]=true end end
      end
    end
    for y=0,h-1 do tick(); for x=0,w-1 do
      local k=y*w+x+1; local zc=g.surface[k]
      if zc then
        local sea=false
        if seaData then local r=seaData:getPixel(x*16+8,y*16+8);sea=r>.5 end
        if not sea then
          local ckeys={y*(w+1)+x,y*(w+1)+x+1,(y+1)*(w+1)+x+1,(y+1)*(w+1)+x}
          for j=1,4 do if locked[ckeys[j]] then zc[j]=flatDeck end end
        end
      end
    end end
  end
  -- A sea rock is solid for ROM collision, but its underlying surface is water.
  -- Use exact full-sea art coverage instead of the collision kind. The native
  -- shore (partial-mask tiles) and validated wooden deck cells stay unchanged.
  local deckCells={}
  for _,o in ipairs(Deck.maps[name] or {}) do
    local x,y=o[1],o[2];local c=own.cell(x,y)
    if c and c.mid==o[3] then deckCells[y*w+x+1]=true end
  end
  local flatSea={}
  local localSea=SeaFloor.levelFor(name,HF.WATER)
  if name=='Route25' then g.capeCoast=true end
  if seaData and (own.family=='frlg' or p.family=='frlg') then
    flatSea=SeaFloor.apply(g,name,w,h,deckCells,localSea,tick,own.cell)
  end
  if seaData and (own.family=='frlg' or p.family=='frlg') then Ponds.apply(g,name,w,h,own.cell,tick) end
  local portPillars,portCells={},{}
  if name=='VermilionCity' and seaData and g.coastalCoverage then
    for _,o in ipairs(Landmarks.portPillars) do
      local valid=true
      for _,q in ipairs(o.tiles) do
        local c=own.cell(q[1],q[2]);local k=q[2]*w+q[1]+1
        if not c or c.mid~=q[3] or deckCells[k] or not g.surface[k] then valid=false;break end
      end
      if valid then
        portPillars[#portPillars+1]=o
        for _,q in ipairs(o.tiles) do
          local k=q[2]*w+q[1]+1;local z=g.seaLevel or HF.WATER
          portCells[k]=true;g.coastalCoverage[k]=2;g.surface[k]={z,z,z,z}
        end
      end
    end
  end
  -- Deck collision stays on its existing flat top; render open water underneath.
  -- Only coastal decks use this treatment; unrelated inland platforms are untouched.
  if seaData and flatDeck~=nil and g.coastalCoverage then
    g.openDeck={}
    for k in pairs(deckCells) do
      g.openDeck[k]=true
    end
  end
  if seaData and (name=='Route24' or name=='CeruleanCity') then
    g.openDeck=g.openDeck or {};g.nuggetBank={}
    for _,o in ipairs(Deck.maps[name] or {}) do
      local x,y=o[1],o[2];local k=y*w+x+1
      if deckCells[k] and ((name=='Route24' and y>=18) or (name=='CeruleanCity' and y<=1)) then
        if o[4]=='nuggetLeft' or o[4]=='nuggetRight' then g.nuggetBank[k]={side=o[4],z=g.surface[k]} end
        g.surface[k]={96,96,96,96};g.openDeck[k]=true
      end
    end
  end
  -- V7.1: native mask contour walls; use the terrain batch, never object tiles.
  local coast=CoastalEdges[name]
  if coast and g.coastalCoverage then
    g.coastEdges={}; g.coastCuts={}; g.coastMetal=coast.metal
    for _,e in ipairs(coast.spans) do
      local k=e[2]*w+e[1]+1
      if not portCells[k] and not (g.openDeck and g.openDeck[k]) then
        local b=g.coastEdges[k] or {};g.coastEdges[k]=b;b[#b+1]=e
      end
    end
    for _,e in ipairs(coast.cuts) do
      local k=e[2]*w+e[1]+1
      local b=g.coastCuts[k] or {};g.coastCuts[k]=b;b[e[3]]=true
    end
  end
  -- Refresh existing tree/sign feet after local surface correction.
  for _,o in ipairs(g.foliageInstances or {}) do local z=HF.surfaceAt(g,o.x,o.y);if z~=nil then o.z=z end end
  -- ROM-verified decorations. Add after the continuous surface is built,
  -- using the exact rendered surface rather than modifying the gameplay grid.
  -- Check each original local metatile, so edited ROM maps do not inherit
  -- stale placements at changed positions. Seam objects belong to one map.
  g.foliageInstances = g.foliageInstances or {}
  for _,o in ipairs(Extra.maps[name] or {}) do
    local valid=true
    for _,q in ipairs(o.tiles) do
      local c=own.cell(q[1],q[2])
      if not c or c.mid~=q[3] then valid=false;break end
    end
    if valid and o.type~="streetlight" then
      local z=HF.surfaceAt(g,o.x,o.y)
      if z==nil then z=HF.surfaceAt(g,math.min(w*16-0.01,math.max(0,o.x)),math.min(h*16-0.01,math.max(0,o.y))) end
      if z~=nil then
        -- Ground the existing sea-rock GLB directly at the level of the ocean
        -- when its complete verified footprint is sea. No raised tile plinth.
        if o.type=='rock1' or o.type=='rock2' then
          local allSea=#o.tiles>0
          for _,q in ipairs(o.tiles) do
            if not (g.coastalCoverage and g.coastalCoverage[q[2]*w+q[1]+1]) then allSea=false;break end
          end
          if allSea then z=g.seaLevel or HF.WATER end
        end
        -- Route 4 has broad imported mountain surfaces extending into a few
        -- boulder tiles. Match their actual interpolated support, not the
        -- underlying flat atlas. Never delete surrounding mountain triangles.
        for _,tri in ipairs(o.support or {}) do
          local mz, ok = 0, true
          for _,v in ipairs(tri) do
            local gz=HF.surfaceAt(g,v[1],v[2])
            if gz==nil then ok=false;break end
            mz=mz+(gz+v[3])*v[4]
          end
          if ok then z=math.max(z,mz-0.5) end
        end
        g.foliageInstances[#g.foliageInstances+1]={type=o.type,owner=tostring(p.mapId),x=o.x,y=o.y,z=z}
        if o.type=="streetlight" then
          g.lights = g.lights or {}
          g.lights[#g.lights+1]={x=o.x,y=o.y,r=40,s=1,kind="lamp"}
        end
        if o.type=="landrock1" or o.type=="landrock2" then
          g.landRockFloors=g.landRockFloors or {}
          g.landRockFloors[#g.landRockFloors+1]={x=o.x-8,y=o.y-8}
        end
      end
    end
    tick()
  end
  -- Native metatile scan, once per persistent map package; no per-frame work.
  -- Map fingerprint and exact IDs avoid unrelated tilesets and stale coordinates.
  if own.family == 'frlg' and Hedge.maps[name] then
    for y=0,h-1 do
      for x=0,w-1 do
        local c=own.cell(x,y)
        if c and not c.border and Hedge.models[c.mid] then
          local wx,wy=x*16+8,y*16+8
          local z=HF.surfaceAt(g,wx,wy)
          if z~=nil then
            g.foliageInstances[#g.foliageInstances+1]={type='hedge',mid=c.mid,owner=tostring(p.mapId),x=wx,y=wy,z=z,corners=g.surface[y*g.cols+x+1]}
            g.foliageFloorCells=g.foliageFloorCells or {}
            g.foliageFloorCells[#g.foliageFloorCells+1]={type='hedge',x=x*16,y=y*16,z=z}
          end
        end
      end
      tick()
    end
  end
  -- Road and matching city metal fences; explicit ROM coordinates, including mixed lamp/fence cells.
  local metalAt={}
  for _,o in ipairs(Coast.maps[name] or {}) do
    local x,y=o[1],o[2];local c=own.cell(x,y)
    if c and c.mid==o[3] then
      local wx,wy=x*16+8,y*16+8;local z=HF.surfaceAt(g,wx,wy)
      if z~=nil then
        metalAt[y*w+x]=true
        g.foliageInstances[#g.foliageInstances+1]={type='coastalMetal',metalKey=o[4],owner=tostring(p.mapId),x=wx,y=wy,z=z,corners=g.surface[y*w+x+1]}
        g.foliageFloorCells=g.foliageFloorCells or {};g.foliageFloorCells[#g.foliageFloorCells+1]={type='fence',x=x*16,y=y*16,z=z}
      end
    end
  end
  for _,o in ipairs(Coast.lamps[name] or {}) do
    local x,y=o[1],o[2];local a,b,c=own.cell(x,y-2),own.cell(x,y-1),own.cell(x,y)
    if a and b and c and a.mid==o[3] and b.mid==o[4] and c.mid==o[5] then
      local wx,wy=x*16+8,y*16+8;local z=HF.surfaceAt(g,wx,wy)
      if z~=nil then
        for _,t in ipairs({'streetlight','streetlightBulb'}) do
          g.foliageInstances[#g.foliageInstances+1]={type=t..o[6],owner=tostring(p.mapId),x=wx,y=wy,z=z}
        end
      end
    end
  end
  -- Verified ROM fence cells; no collision or heightfield edits.
  if own.family == 'frlg' then
    for _,o in ipairs(Fence.maps[name] or {}) do
      local x,y=o[1],o[2]
      local c=own.cell(x,y)
      if c and not c.border and c.mid==o[3] and not metalAt[y*w+x] then
        local wx,wy=x*16+8,y*16+8
        if name=='Route25' and y==13 and x>=41 and x<=61 then wy=y*16+1 end
        local zz=HF.surfaceAt(g,wx,wy)
        if zz~=nil then
          g.foliageInstances[#g.foliageInstances+1]={type='fence',fenceKey=o[4],owner=tostring(p.mapId),x=wx,y=wy,z=zz,corners=g.surface[y*g.cols+x+1]}
          g.foliageFloorCells=g.foliageFloorCells or {}
          g.foliageFloorCells[#g.foliageFloorCells+1]={type='fence',x=x*16,y=y*16,z=zz}
        end
      end
      tick()
    end
  end
  -- A deck meets the exact same corner triangles as the player's floor.
  -- Only original, artwork-verified cells receive the new mesh.
  if own.family == 'frlg' or p.family == 'frlg' then
    for _,o in ipairs(Deck.maps[name] or {}) do
      local x,y=o[1],o[2]
      local c=own.cell(x,y)
      local corners=g.surface[y*g.cols+x+1]
      if c and not c.border and c.mid==o[3] and corners then
        local wx,wy=x*16+8,y*16+8
        local z=HF.surfaceAt(g,wx,wy)
        if z~=nil then
          g.foliageInstances[#g.foliageInstances+1]={type='woodenDeck',deckKey=(g.openDeck and g.openDeck[y*w+x+1] and y%3==0 and (o[4]=='nuggetLeft' or o[4]=='nuggetRight')) and (o[4]..'Pier') or o[4],owner=tostring(p.mapId),x=wx,y=wy,z=z,corners=corners,openDeck=g.openDeck and g.openDeck[y*w+x+1],seaLevel=g.seaLevel}
        end
      end
      tick()
    end
  end
  -- Persistent outdoor terrain uses the same soil material on vertical skirts.
  g.mountainSoilWalls = own.family == "frlg" or p.family == "frlg"
  -- Sea is a pixel material of the existing terrain, never a second surface.
  local seaMaterial
  if seaData then
    seaMaterial=love.graphics.newImage(seaData); seaMaterial:setFilter('nearest','nearest'); seaData:release()
  end
  Grass.populate(g,own,w,h,p.mapId,HF.surfaceAt,tick)
  local flySpots={}
  for y=0,h-1 do
    for x=0,w-1 do
      local c=own.cell(x,y)
      if c and (c.kind=='grass' or c.tree or c.canopy) then
        local wx,wy=x*16+8,y*16+8
        flySpots[#flySpots+1]={wx,wy,HF.floorAt(g,wx,wy)}
      end
    end
    tick()
  end
  local pieces,nv,ni={},0,0
  local step=16*HF.PER
  if emberBatches then nv,ni=emberNv,emberNt*3 else
  for y=0,g.vrows-1,step do for x=0,g.vcols-1,step do
    local v,i,n,m=Mesher.build(g,HF.VOXEL,tick,{x,y,x+step,y+step})
    pieces[#pieces+1]=Scene.makePiece(v,i,n,m,tick,x*HF.VOXEL,y*HF.VOXEL,math.min(x+step,g.vcols)*HF.VOXEL,math.min(y+step,g.vrows)*HF.VOXEL)
    nv,ni=nv+n,ni+m; tick()
  end end end
  local art=Ground.readData(name,w*16,h*16)
  -- When a custom atlas still contains the original boulder, suppress it
  -- only after the replacement has been validated. Native collision stays.
  for _,f in ipairs(g.landRockFloors or {}) do
    local target=art or data
    local match=0
    for yy=0,15 do for xx=0,15 do
      local r,gc,b=data:getPixel(f.x+xx,f.y+yy)
      local ar,ag,ab=target:getPixel(f.x+xx,f.y+yy)
      if math.abs(r-ar)+math.abs(gc-ag)+math.abs(b-ab)<0.08 then match=match+1 end
    end end
    if match>=230 then
      local ground
      for _,d in ipairs({{0,1},{-1,0},{1,0},{0,-1}}) do
        local nx,ny=f.x/16+d[1],f.y/16+d[2]
        if nx>=0 and ny>=0 and nx<w and ny<h then
          local q=own.cell(nx,ny)
          if q and q.kind=='ground' and not q.warpDoor then ground={nx*16,ny*16};break end
        end
      end
      if ground then
        for yy=0,15 do for xx=0,15 do
          target:setPixel(f.x+xx,f.y+yy,target:getPixel(ground[1]+xx,ground[2]+yy))
        end end
      end
    end
    tick()
  end
  if art then
    -- Clean World atlas is authoritative. Only erase a retained object if its
    -- original tile artwork is still present (avoid changing clean atlas tiles).
    for _,f in ipairs(g.foliageFloorCells or {}) do
      if f.type=='sign' or f.type=='bush' or f.type=='hedge' or f.type=='fence' then
        local match=0
        for yy=0,15 do for xx=0,15 do
          local r,gc,b=data:getPixel(f.x+xx,f.y+yy)
          local ar,ag,ab=art:getPixel(f.x+xx,f.y+yy)
          if math.abs(r-ar)+math.abs(gc-ag)+math.abs(b-ab)<0.08 then match=match+1 end
        end end
        if match>=230 then
          local c=own.cell(f.x/16,f.y/16);local ground
          for _,d in ipairs({{0,1},{-1,0},{1,0},{0,-1}}) do
            local nx,ny=f.x/16+d[1],f.y/16+d[2]
            if nx>=0 and ny>=0 and nx<w and ny<h then
              local q=own.cell(nx,ny)
              if q and q.kind=='ground' and not q.warpDoor then ground={nx*16,ny*16};break end
            end
          end
          if ground then
            for yy=0,15 do for xx=0,15 do
              art:setPixel(f.x+xx,f.y+yy,art:getPixel(ground[1]+xx,ground[2]+yy))
            end end
          elseif f.type=='hedge' then
            for yy=0,15 do for xx=0,15 do
              art:setPixel(f.x+xx,f.y+yy,0.49,0.70,0.31,1)
            end end
          end
        end
      end
      tick()
    end
    data:release(); data=art
  else
    for _,f in ipairs(g.foliageFloorCells or {}) do
      for yy=0,15 do for xx=0,15 do
        if f.x+xx>=0 and f.y+yy>=0 and f.x+xx<w*16 and f.y+yy<h*16 then
          data:setPixel(f.x+xx,f.y+yy,0.49,0.70,0.31,1)
        end
      end end
      tick()
    end
  end
  Grass.matchGround(g,data,tick)
  if emberBatches then Ember.tintGrass(g,tick) end
  local tex=love.graphics.newImage(data); tex:setFilter('nearest','nearest'); data:release()
  local scenery, scenerySea, offshore, scenicFoliage, scenicProxies
  if emberBatches then
    scenery,scenerySea=Ember.overlook(Scene,tick)
  elseif pos and (own.family=='frlg' or p.family=='frlg') then
    local lv,li,sv,si={},{},{},{}
    local reach=256
    for index,r in ipairs(Scenery) do
      if index%128==0 then tick() end
      if r[1]+r[3]>=pos.x-reach and r[1]<=pos.x+w+reach and r[2]+r[4]>=pos.y-reach and r[2]<=pos.y+h+reach then
        local a,b=(r[1]-pos.x)*16,(r[2]-pos.y)*16
        local c,d=a+r[3]*16,b+r[4]*16
        local sea=r[5]==1
        local vv,ii=sea and sv or lv,sea and si or li
        local base=#vv
        local z1,z2,z3,z4=r[6],r[7],r[8],r[9]
        if sea then z2,z3,z4=z1,z1,z1 end
        for j,q in ipairs({{a,b,z1},{c,b,z2},{c,d,z3},{a,d,z4}}) do
          local shade=.96+.055*math.sin((q[1]+pos.x*16)*.013+(q[2]+pos.y*16)*.017)
          vv[#vv+1]={q[1],q[2],q[3],.5,.5,0,0,sea and 1 or .486*shade,sea and 1 or .698*shade,sea and 1 or .31*shade,1}
        end
        for _,j in ipairs({1,2,3,1,3,4}) do ii[#ii+1]=base+j end
      end
    end
    for index,r in ipairs(ScenicCoast.world) do
      if index%128==0 then tick() end
      if math.max(r[1],r[3])>=pos.x-reach and math.min(r[1],r[3])<=pos.x+w+reach and math.max(r[2],r[4])>=pos.y-reach and math.min(r[2],r[4])<=pos.y+h+reach then
        appendScenicSkirt(lv,li,(r[1]-pos.x)*16,(r[2]-pos.y)*16,(r[3]-pos.x)*16,(r[4]-pos.y)*16,r[5],r[6],r[7])
      end
    end
    scenery=Scene.makePiece(lv,li,#lv,#li,tick,-reach*16,-reach*16,(w+reach)*16,(h+reach)*16)
    scenerySea=Scene.makePiece(sv,si,#sv,#si,tick,-reach*16,-reach*16,(w+reach)*16,(h+reach)*16)
    local forest={}
    for i,r in ipairs(ScenicTrees) do
      if i%128==0 then tick() end
      local dx,dy=r[1]-pos.x,r[2]-pos.y
      if dx>=-reach and dy>=-reach and dx<=w+reach and dy<=h+reach then
        forest[#forest+1]={type='tree',owner=tostring(p.mapId),x=dx*16,y=dy*16,z=r[3],scale=r[4],rotationSeed='scenery:'..r[1]..':'..r[2]}
      end
    end
    scenicFoliage=Scene.buildFoliage(forest,tick)
    scenicProxies={}
    for label,q in pairs(positions) do
      local dx,dy=q.x-pos.x,q.y-pos.y
      if label~=name and dx+q.w>=-reach and dy+q.h>=-reach and dx<=w+reach and dy<=h+reach then
        local landV,landI,seaV,seaI={},{},{},{}
        local function landElev(a,c)
          local sum,n=0,0
          for oy=-1,0 do for ox=-1,0 do
            local z=Region.namedHeight(label,math.max(0,math.min(q.w-1,a+ox)),math.max(0,math.min(q.h-1,c+oy)))
            if type(z)=='number' then sum,n=sum+z,n+1 end
          end end
          return (n>0 and sum/n or 0)-0.3
        end
        for _,r in ipairs(ScenicProxy[label] or {}) do
          local x,y,tw,th,water=r[1],r[2],r[3],r[4],r[5]==1
          local vv,ii=water and seaV or landV,water and seaI or landI
          local b=#vv

          for _,v in ipairs({{x,y},{x+tw,y},{x+tw,y+th},{x,y+th}}) do
            vv[#vv+1]={(dx+v[1])*16,(dy+v[2])*16,(water and SeaFloor.levelFor(label,HF.WATER) or landElev(v[1],v[2])),.5,.5,0,0,water and 1 or r[6]/255,water and 1 or r[7]/255,water and 1 or r[8]/255,1}
          end
          for _,j in ipairs({1,2,3,1,3,4}) do ii[#ii+1]=b+j end
        end
        for _,r in ipairs(ScenicCoast.maps[label] or {}) do
          appendScenicSkirt(landV,landI,(dx+r[1])*16,(dy+r[2])*16,(dx+r[3])*16,(dy+r[4])*16,landElev(r[1],r[2]),landElev(r[3],r[4]),r[5])
        end
        local a,b,c,d=dx*16,dy*16,(dx+q.w)*16,(dy+q.h)*16
        scenicProxies[#scenicProxies+1]={name=label,rect={a,b,c,d},land=Scene.makePiece(landV,landI,#landV,#landI,tick,a,b,c,d),sea=Scene.makePiece(seaV,seaI,#seaV,#seaI,tick,a,b,c,d)}
        tick()
      end
    end
  elseif name=='SSAnne_Exterior' then
    local vs,is={},{};local level=g.seaLevel or -11
    for _,q in ipairs({{-1024,-1024,0,h*16+1024},{w*16,-1024,w*16+1024,h*16+1024},{0,-1024,w*16,0},{0,h*16,w*16,h*16+1024}}) do
      local base=#vs;for _,a in ipairs({{q[1],q[2]},{q[3],q[2]},{q[3],q[4]},{q[1],q[4]}}) do vs[#vs+1]={a[1],a[2],level,.5,.5,0,0,1,1,1,0.97} end
      for _,j in ipairs({1,2,3,1,3,4}) do is[#is+1]=base+j end
    end
    offshore=Scene.makePiece(vs,is,#vs,#is,tick,-1024,-1024,w*16+1024,h*16+1024)
  elseif Offshore[name] then
    local vs,is={},{}
    for _,r in ipairs(Offshore[name]) do
      local b=#vs
      for _,q in ipairs({{r[1],r[2]},{r[3],r[2]},{r[3],r[4]},{r[1],r[4]}}) do
        vs[#vs+1]={q[1],q[2],g.seaLevel or HF.WATER,.5,.5,0,0,1,1,1,0.97}
      end
      for _,j in ipairs({1,2,3,1,3,4}) do is[#is+1]=b+j end
    end
    offshore=Scene.makePiece(vs,is,#vs,#is,tick,-768,-768,w*16+768,h*16+768)
  end
  -- Keep decorative sea rocks out of the docked hull; restore them when the
  -- native departure flag hides the ship. Native metatiles remain untouched.
  -- Shared 3.375x ship: retain the near hull edge and boarding alignment.
  -- Harbor copy retains the existing gangway-facing hull edge.
  local shipScale=3.375
  local shipX,shipY
  if name=='VermilionCity' then shipX,shipY=376,608+20.17*(shipScale-2.25)
  elseif name=='SSAnne_Exterior' then shipX,shipY=520,239.83+20.17*shipScale end
  local berth=shipX and {shipX-64*shipScale,shipY-20.17*shipScale,shipX+64*shipScale,shipY+20.17*shipScale}
  local normal,berthRocks={},{}
  for _,o in ipairs(g.foliageInstances or {}) do
    local near=false
    if berth and (o.type=='rock1' or o.type=='rock2') then
      local model=Extra.models[o.type]
      if model then
        local a,b,c,d=math.huge,math.huge,-math.huge,-math.huge
        for _,q in ipairs(model.v) do
          local x,y=o.x+q[1]*(o.scale or 1),o.y+q[2]*(o.scale or 1)
          a,b,c,d=math.min(a,x),math.min(b,y),math.max(c,x),math.max(d,y)
        end
        near=c>=berth[1] and a<=berth[3] and d>=berth[2] and b<=berth[4]
      end
    end
    local list=near and berthRocks or normal;list[#list+1]=o
  end
  local foliage=Scene.buildFoliage(normal,tick)
  for _,b in ipairs(Scene.buildFoliage(berthRocks,tick)) do b.shipBerthRock=true;foliage[#foliage+1]=b end
  if emberBatches then for _,b in ipairs(foliage) do emberBatches[#emberBatches+1]=b end;foliage=emberBatches end
  Harbor.append(foliage,Scene.FORMAT,name,own.cell,g,p.mapId,HF.surfaceAt,tick)
  if own.family=="frlg" or p.family=="frlg" then LeagueStructures.append(foliage,Scene.FORMAT,name,own.cell,g,p.mapId,HF.surfaceAt,tick) end
  if name=='Route17' and g.coastalCoverage and CyclingRails.matches(w,h,own.cell) then
    Scene.appendCyclingRails(foliage,CyclingRails.paths,g,p.mapId,HF.surfaceAt,tick)
  end
  for _,o in ipairs(portPillars) do Scene.appendLandmark(foliage,'portPillar',o.x,o.y,g.seaLevel or HF.WATER,p.mapId) end
  if name=='IndigoPlateau_Exterior' then
    for _,o in ipairs(Landmarks.statues) do
      local valid=true
      for _,q in ipairs(o.tiles) do local c=own.cell(q[1],q[2]);if not c or c.mid~=q[3] then valid=false;break end end
      if valid then
        local z=HF.surfaceAt(g,o.x,o.y)
        if z~=nil then Scene.appendLandmark(foliage,'pokemonStatue',o.x,o.y,z,p.mapId) end
      end
    end
  end
  local cutTrees={}
  if own.family=='frlg' or p.family=='frlg' then
    for _,q in ipairs(Landmarks.cutTrees[name] or Landmarks.cutTrees[Landmarks.cutMapName(own.layout)] or {}) do
      local wx,wy=q[1]*16+8,q[2]*16+8
      local z=HF.surfaceAt(g,wx,wy)
      if z~=nil then
        local key=q[1]..":"..q[2]
        Scene.appendLandmark(foliage,'cutTree',wx,wy,z,p.mapId,key);cutTrees[key]=true
      end
    end

  end
  if name=='SSAnne_Exterior' then
    -- Keep the original harbor-facing edge and boarding deck height.
    Scene.appendLandmark(foliage,'ship',shipX,shipY,(g.seaLevel or -11)-11*(shipScale-1),p.mapId,nil,false,shipScale)
  elseif name=='VermilionCity' then
    -- City-side visual proxy of the same ship, alongside the south pier.
    -- The harbor is a separate native warp map, not a physical connection.
    -- No new surface, warp or collision; the live flag gates both meshes.
    Scene.appendLandmark(foliage,'ship',shipX,shipY,(g.seaLevel or HF.WATER)-11*(shipScale-1),p.mapId,nil,false,shipScale)
  elseif name=='FiveIsland_MemorialPillar' and g.memorial then Scene.appendLandmark(foliage,'memorial',144,696,HF.surfaceAt(g,144,696) or 0,p.mapId) end
  if name and (own.family=="frlg" or p.family=="frlg") then Scene.appendBuildings(foliage,name,g,p.mapId,HF.surfaceAt,tick) end
  return {mapId=p.mapId,mapName=name,shipSite=shipX and {x=shipX,y=shipY,z=(g.seaLevel or -11)-11*(shipScale-1),sea=g.seaLevel or -11,scale=shipScale},cutTrees=cutTrees,scenicFoliage=scenicFoliage,scenicProxies=scenicProxies,scenery=scenery,scenerySea=scenerySea,offshore=offshore,seaMaterial=seaMaterial,seaOrigin=pos and {pos.x*16,pos.y*16} or nil,grid=g,pieces=pieces,texture=tex,foliage=foliage,flySpots=flySpots,verts=nv,tris=ni/3,
    built={mapId=p.mapId,def=p.def,x0=0,y0=0,x1=w-1,y1=h-1,whole=true,heightScale=scale}}
end
function W.get(id,scale) return W.maps[key(id,scale)] end
function W.cachedByName(name,scale)
  for k,e in pairs(W.maps) do if e.mapName==name and k:sub(-#tostring(scale)-1)=='@'..tostring(scale) then return e end end
end
function W.request(p,scale,refresh)
  W.selectVariant(p)
  local k=key(p.mapId,scale)
  if (W.maps[k] and not refresh) or W.jobs[k] then return true end
  local w,h=size(p.def); if not w or not h or w<1 or h<1 then return end
  -- Probe first, so an unloaded neighbour does not consume the build queue.
  if not (p.family=='frlg' and Cave.match(p.def,p.mapId)) and not tile(p,p.cell(0,0)) then return end
  local j={progress=0}
  j.co=coroutine.create(function() return build(p,scale,function() j.progress=j.progress+1; if clock()>=j.deadline then coroutine.yield() end end) end)
  W.jobs[k]=j
  return true
end
function W.step(id,scale,budget)
  local k=key(id,scale); local j=W.jobs[k]; if not j then return end
  j.deadline=clock()+budget
  local ok,e,why=coroutine.resume(j.co)
  if not ok then W.jobs[k]=nil; error(e,0) end
  if coroutine.status(j.co)=='dead' then
    W.jobs[k]=nil
    if e then
      local old=W.maps[k];W.maps[k]=e
      if old and old.gym then Scene.releaseFoliageBatches(old.foliage);old.texture:release() end
    end
  end
end
function W.refreshGym(p,scale,e)
  if not e or not e.gym then return end
  local k=key(p.mapId,scale)
  if W.jobs[k] then W.step(p.mapId,scale,.004);return end
  local t=clock()
  if t-(e.lastGymCheck or -1)<.15 then return end
  e.lastGymCheck=t
  if Gym.signature(p)~=e.gymSignature then
    W.request(p,scale,true);W.step(p.mapId,scale,.004)
  end
end
function W.link(p,world,allowed)
  local id=tostring(p.mapId); local links=W.links[id] or {}; W.links[id]=links
  for _,n in ipairs(world or {}) do
    if tostring(n.id)~=id and n.def and allowed(n.def,n.id) then
      links[tostring(n.id)]={id=n.id,def=n.def,ox=n.ox or 0,oy=n.oy or 0}
    end
  end
  -- Keep reciprocal offsets, even when the engine stops listing the old map.
  for _,n in pairs(links) do
    local reverse=W.links[tostring(n.id)] or {}; W.links[tostring(n.id)]=reverse
    reverse[id]={id=p.mapId,def=p.def,ox=-n.ox,oy=-n.oy}
  end
  return links
end
-- Resolve known connections up to two hops, composing offsets in map space.
function W.reachable(p,world,allowed)
  W.link(p,world,allowed)
  local root=tostring(p.mapId)
  local seen={[root]=true}; local q={{id=p.mapId,ox=0,oy=0,depth=0}}; local out={}
  local i=1
  while q[i] do
    local cur=q[i]; i=i+1
    if cur.depth<2 then
      for id,n in pairs(W.links[tostring(cur.id)] or {}) do
        if not seen[id] and allowed(n.def,n.id) then
          seen[id]=true
          local item={id=n.id,def=n.def,ox=cur.ox+n.ox,oy=cur.oy+n.oy,depth=cur.depth+1}
          q[#q+1]=item; out[id]=item
        end
      end
    end
  end
  return out
end
function W.progress(id,scale)
  local j=W.jobs[key(id,scale)]; return j and j.progress or 0
end
function W.neighbours(p,world,scale,allowed,fx,fy)
  local out={}
  for _,n in pairs(W.reachable(p,world,allowed)) do
    local e=W.get(n.id,scale); local w,h=size(n.def)
    if e and w and h then
      local sx,sy=n.ox*16,n.oy*16
      out[#out+1]={id=tostring(n.id),entry=e,sx=sx,sy=sy,rect={sx,sy,sx+w*16,sy+h*16}}
    end
  end
  return out
end
function W.release()
  for _,e in pairs(W.maps) do Scene.releasePieces(e.pieces); if e.offshore then Scene.releasePieces({e.offshore}) end; if e.scenery then Scene.releasePieces({e.scenery}) end; if e.scenerySea then Scene.releasePieces({e.scenerySea}) end; if e.seaMaterial then e.seaMaterial:release() end; Scene.releaseFoliageBatches(e.scenicFoliage); for _,q in ipairs(e.scenicProxies or {}) do Scene.releasePieces({q.land,q.sea}) end; Scene.releaseFoliageBatches(e.foliage); e.texture:release() end
  for _,t in pairs(W.tiles) do t:release() end
  Cave.releaseTextures()
  Ember.releaseTextures()
  Islands.releaseTextures()
  W.maps,W.jobs,W.links,W.tiles={},{},{},{}
end
return W
