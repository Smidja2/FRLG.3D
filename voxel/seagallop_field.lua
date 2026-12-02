-- Visual ferry ownership only. Native transport, scripts and saves remain authoritative.
local use=...
local E=use('engine')
local F={}
local berth,source,sourcePort,pending,token,lastMap,lastPort,lastRun
local anchors={VermilionCity={36,28},OneIsland={12,18},TwoIsland={10,8},ThreeIsland_Port={12,13},FourIsland={10,28},FiveIsland={12,14},SixIsland={11,23},SevenIsland={16,13},NavelRock_Exterior={9,16},BirthIsland_Exterior={15,24},CinnabarIsland={23,7}}
local harborPorts={[31]='SevenIsland',[32]='OneIsland',[33]='TwoIsland',[35]='FourIsland',[36]='FiveIsland',[37]='SixIsland',[38]='ThreeIsland_Port'}
local function saveToken()
 local s=E.get('src.core.game3.scripting.space')
 return s and s.vm and s.vm.store
end
local function checkSave()
 local k=saveToken()
 if k and token and k~=token then berth,source,sourcePort,pending,lastMap,lastPort,lastRun=nil,nil,nil,nil,nil,nil,nil end
 if k then token=k end
end
function F.port(name,spec)
 if anchors[name] then return name end
 if name=='SSAnne_Exterior' then return 'VermilionCity' end
 if spec and spec.asset=='Sevii_Shared_Harbor' then
  if spec.name=='BirthIsland_Harbor' then return 'BirthIsland_Exterior' end
  if spec.name=='NavelRock_Harbor' then return 'NavelRock_Exterior' end
  return harborPorts[tonumber(spec.bank)]
 end
end
function F.travel(run)
 checkSave()
 if not run or run==lastRun then return end
 lastRun=run
 local m=E.get('src.core.game3.map')
 source=lastMap or (m and m.current~=nil and tostring(m.current))
 sourcePort=lastPort
 berth=nil;pending=true
end
function F.observe(id,name,spec,active)
 checkSave()
 id=id~=nil and tostring(id) or nil
 local port=F.port(name,spec)
 if pending and not active and id and id~=source and port and port~=sourcePort then
  berth=port;pending=false;lastRun=nil
 end
 if id then lastMap=id;lastPort=port end
 return berth
end
function F.object(o,z)
 if type(o)~='table' or o.foreignMap or o.hidden or o.invisible or o.visible==false then return nil end
 local d=o.def or {}
 local gfx=tonumber(o.graphicsId or o.graphics_id or o.gfxId or o.gfx_id or d.graphicsId or d.graphics)
 if gfx~=108 then return nil end
 local x,y=tonumber(o.px),tonumber(o.py)
 if not x or not y then return nil end
 -- Native Cinnabar object faces west; its interpolated px/py are the animation.
 return {x=x+8,y=y+8,z=z,angle=0}
end
local sites=setmetatable({},{__mode='k'})
function F.dock(entry,cell)
 if not entry or not anchors[entry.mapName] or entry.mapName~=berth or not cell then return nil end
 if sites[entry]~=nil then return sites[entry] or nil end
 local a=anchors[entry.mapName];local g=entry.grid
 if not g then return nil end
 -- Search both sides of the native harbor approach; keep all hull samples on water.
 -- Approved mesh is ~44 x 17 native pixels at 8x scale. No collision is added.
 local best,score
 for dy=-6,6 do for dx=-6,6 do
  for angle=0,1 do
   local tx,ty=a[1]+dx,a[2]+dy
   local x,y=tx*16+8,ty*16+8
   local ok=true
   for _,u in ipairs({-23,-12,0,12,23}) do for _,v in ipairs({-9,0,9}) do
    local sx,sy=x+(angle==0 and u or v),y+(angle==0 and v or u)
    local cx,cy=math.floor(sx/16),math.floor(sy/16)
    local c=cell(cx,cy)
    if not c or c.kind~='water' then ok=false;break end
   end if not ok then break end end
   if ok then
    local cost=dx*dx+dy*dy+(angle==1 and .1 or .2)
    -- Favor the side of the pier rather than directly blocking its end.
    if dx==0 then cost=cost+5 end
    if not score or cost<score then best={x=x,y=y,z=g.seaLevel or -11,angle=angle};score=cost end
   end
  end
 end end
 sites[entry]=best or false
 return best
end
return F
