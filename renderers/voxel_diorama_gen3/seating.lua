-- FireRed only: seated/lying NPC visual poses. Native events/collision are unchanged.
local M={}
local learned={}
local verifiedSeats={
["11:9:497827841"]={["7:4:30"]=6.08},
["11:9:1100798596"]={["4:5:55"]=6.08},
["10:10:1916810752"]={["6:5:57"]=6.08,["6:5:61"]=6.08},
["11:9:1375220938"]={["4:4:17"]=6.08,["4:4:30"]=6.08,["4:5:57"]=6.08,["7:4:19"]=6.08,["7:4:32"]=6.08,["7:5:35"]=6.08},
["11:9:1050314644"]={["7:4:33"]=6.08},
["11:9:1003798755"]={["4:4:22"]=6.08,["4:4:42"]=6.08,["4:4:61"]=6.08,["7:4:30"]=6.08},
["15:11:1087171398"]={["3:7:47"]=6.08,["9:4:27"]=6.08},
["11:17:1330054382"]={["3:12:61"]=6.08,["7:12:26"]=6.08},
["11:9:1232513217"]={["4:4:57"]=6.08},
["12:12:719086549"]={["4:5:23"]=9.84,["5:4:61"]=9.84,["6:4:48"]=9.84,["7:5:27"]=9.84},
["15:10:321354591"]={["11:5:73"]=4.0,["12:5:18"]=4.0,["12:5:25"]=4.0,["12:5:55"]=4.0,["12:5:56"]=4.0,["12:5:61"]=4.0,["14:6:18"]=4.0,["14:6:30"]=4.0,["14:6:51"]=4.0,["14:6:61"]=4.0},
}
local mapCache=setmetatable({}, {__mode="k"})

local function bool(v) return v==true or v==1 or v=='true' end
local function isIndoor(def)
  if type(def)~='table' then return false end
  local kind=tostring(def.kind or ''):lower()
  return kind=='indoor' or kind=='inside' or tonumber(def.mapType)==8 or tonumber(def.mapType)==9
end
local function stationary(o)
  if o.moving==true or o.walking==true or o.running==true then return false end
  local mt=o.movementType or o.movement_type or o.motionType
  if mt==nil then return true end -- only with verified chair tile below
  if type(mt)=='number' then
    -- Face direction / stationary movement: specific codes depend on game
    -- build. Do not infer 'static' from numeric values; require no movement.
    return not o.moving
  end
  mt=tostring(mt):upper()
  return mt:find('FACE',1,true)~=nil or mt:find('STAY',1,true)~=nil
      or mt:find('NONE',1,true)~=nil or mt:find('STATIONARY',1,true)~=nil
      or mt:find('LOOK_AROUND',1,true)~=nil
end
local function tileAt(o,def,cell)
  local layout=def and def.midLayout
  if not (layout and type(layout.midAt)=='function') then return nil end
  local x=o.cellX or o.tileX or o.tile_x or o.currentX
  local y=o.cellY or o.tileY or o.tile_y or o.currentY
  if type(x)~='number' and type(o.px)=='number' then x=math.floor(o.px/cell) end
  if type(y)~='number' and type(o.py)=='number' then y=math.floor(o.py/cell) end
  if type(x)~='number' or type(y)~='number' then return nil end
  x,y=math.floor(x),math.floor(y)
  local ok,mid=pcall(layout.midAt,layout,x,y)
  if not ok or type(mid)~='number' then return nil end
  local coll=nil
  if type(layout.collAt)=='function' then
    local good,c=pcall(layout.collAt,layout,x,y)
    if good then coll=c end
  end
  return mid,coll,layout.pair,x,y
end
local function hasExplicitSeat(o)
  if bool(o.isSitting) or bool(o.seated) or bool(o.sitting) or bool(o.onChair)
    or bool(o.chairTile) or bool(o.seatTile) then return true end
  local pose=tostring(o.pose or o.visualPose or ''):lower()
  return pose=='sit' or pose=='seated' or pose=='sitting'
end
local function chairDeclared(def,mid,pair,x,y)
  if not def then return false end
  -- Allows supported world/map hosts to provide seat metadata without
  -- interfering with Voxel Diorama or redefining its world tiles.
  local candidates={def.chairTiles,def.seatTiles,def.chairs,def.seats}
  for _,t in pairs(candidates) do
    if type(t)=='table' and (t[mid]==true or t[tostring(mid)]==true
      or t[tostring(x)..':'..tostring(y)]==true
      or t[tostring(pair)..':'..tostring(mid)]==true) then return true end
  end
  return false
end
function M.poseFor(o,map,mapId,cell,gfx)
  if gfx==34 then return 'lie' end    -- OLD_MAN_LYING_DOWN
  if gfx==21 then
    -- SITTING_BOY: position establishes a positive seat signature, provided
    -- it isn't the common unblocked floor tile.
    if map and type(map.currentDef)=='function' then
      local ok,def=pcall(map.currentDef)
      if ok and isIndoor(def) then
        local mid,coll,pair=tileAt(o,def,cell or 16)
        if mid and pair and (coll==7 or coll==0x82 or coll==0x90 or coll==0x93) then
          learned[tostring(pair)..':'..mid]=true
        end
      end
    end
    return 'sit'
  end
  -- Static indoor actors on confirmed chair cells also use Sit; outdoor
  -- idle trainers and indoor standing talkers stay standing.
  if o.moving~=true and o.walking~=true and o.running~=true and map and type(map.currentDef)=='function' then
    local ok,def=pcall(map.currentDef)
    local L=ok and def and def.midLayout
    if L and type(L.midAt)=='function' then
      local record=mapCache[L]
      if record==nil then
        local w,h=L.trueWidth or L.width,L.trueHeight or L.height;local hash=17
        if w and h then
          for y=0,h-1 do for x=0,w-1 do local mid=L:midAt(x,y);if type(mid)~='number' then return nil end;hash=(hash*131+mid+1)%2147483647 end end
          record=verifiedSeats[w..':'..h..':'..hash] or false;mapCache[L]=record
        end
      end
      if record then
        local x,y=o.cellX,o.cellY
        if type(x)=='number' and type(y)=='number' and record[math.floor(x)..':'..math.floor(y)..':'..tostring(gfx)] then return 'sit' end
      end
    end
  end
  if not stationary(o) then return nil end
  if hasExplicitSeat(o) then return 'sit' end
  if not (map and type(map.currentDef)=='function') then return nil end
  local ok,def=pcall(map.currentDef)
  if not ok or not isIndoor(def) then return nil end
  local mid,coll,pair,x,y=tileAt(o,def,cell or 16)
  if not mid then return nil end
  if chairDeclared(def,mid,pair,x,y) then return 'sit' end
  -- Same-tileset chair signature learned from an original Sitting Boy;
  -- only apply on blocked chair cells to avoid mistaking common room floors
  -- for seats and never use unrelated tilesets or maps.
  if pair and (coll==7 or coll==0x82 or coll==0x90 or coll==0x93)
    and learned[tostring(pair)..':'..mid] then return 'sit' end
  return nil
end
return M
