-- First friendly-rival event. Independent of the V9 lab and intro code.
local mod=...
local Field=require('src.core.game3.field')
local Space=require('src.core.game3.scripting.space')
local Flags=require('src.core.game3.scripting.flags')
local Vm=require('src.core.game3.scripting.vm')
local TextIR=require('src.core.game3.scripting.text_ir')
local O=require('src.core.game3.objects')
local C=require('src.core.game3.collision')
local P=require('src.core.game3.player')
local Runtime=require('src.core.game3.runtime')
local THIRD,IDENTITY,DONE=0x7F32,0x7F33,0x7F34
local KEY='__frlg_v10_route2_meeting'
local LOCK='frlg_v10_route2'
local names={[1]='BULBASAUR',[4]='CHARMANDER',[7]='SQUIRTLE'}
local dirs={{0,-1,0x11,0x10,0,1,'down'},{1,0,0x13,0x12,2,3,'left'},{-1,0,0x12,0x13,3,2,'right'},{0,1,0x10,0x11,1,0,'up'}}
local active,failed,attempt,attemptX,attemptY
local function route(map)
  local g,n=tostring(map or ''):match('^(%d+)[:/,](%d+)$')
  if g then return tonumber(g)==3 and tonumber(n)==20 end
  local k=tostring(map or ''):upper():gsub('[^A-Z0-9]','')
  return k=='FRROUTE2' or k=='LGROUTE2' or k=='ROUTE2' or k=='MAPROUTE2'
end
local function cleanup()
  local a=active;active=nil
  if not a then return end
  pcall(O.removeRuntimeObject,a.id,a.owner)
  if Field.unlock then Field.unlock(LOCK) end
end
local function safe(x,y)
  if not C.inBounds(x,y) or not C.isWalkable(x,y) or O.blocks(x,y,nil,3) then return false end
  if C._warps and C._warps[y*1024+x] then return false end
  if C.behavior then local b=C.behavior(x,y);if type(b)=='number' and b>=0x60 and b<=0x7F then return false end end
  return true
end
local function plan(px,py)
  -- Native step bytes and facing bytes are identical to the working V9 lab.
  -- Prefer straight approaches from three tiles away, and reject occupied cells.
  for _,d in ipairs(dirs) do
    local dx,dy=d[1],d[2]
    if safe(px+dx,py+dy) and safe(px+2*dx,py+2*dy) and safe(px+3*dx,py+3*dy) then
      return {x=px+3*dx,y=py+3*dy,go={d[4],d[4],d[5],0xFE},back={d[3],d[3],0xFE},playerFace=d[6],facing=d[7]}
    end
  end
end
local function begin(vm,who,species,px,py)
  local p=plan(px,py);if not p then return false end
  local person=who==1 and 'GREEN' or 'RED'
  local owner='frlg_3d_character_starter_select:third_'..person:lower()
  local mt=({up=7,down=8,left=9,right=10})[p.facing]
  local id=O.addRuntimeObject(Space.mapId,{x=p.x,y=p.y,graphicsId=who==1 and 7 or 0,movementType=mt,facing=p.facing,elevation=3,rangeX=0,rangeY=0,trainerType=0},owner)
  if not id then return false end
  active={id=id,owner=owner,vm=vm,map=Space.mapId}
  local lid
  for _,d in ipairs(O.runtimeByMap[Space.mapId] or {}) do if d.id==id then lid=d.localId;break end end
  if not lid or not O.find(lid) then cleanup();return false end
  local rows={{op='lockall'}}
  local function move(id,seq)
    rows[#rows+1]={op='applymovement',localId=id,movement=seq}
    rows[#rows+1]={op='waitmovement',localId=id}
  end
  local function msg(tag,txt)
    local k=KEY..'_'..tag;vm.text[k]=TextIR.fromAscii(txt,{dialect='frlg'})
    for _,r in ipairs({{op='message',ptr=k},{op='waitmessage'},{op='waitbuttonpress'},{op='closemessage'}}) do rows[#rows+1]=r end
  end
  move(0xFF,{p.playerFace,0xFE});move(lid,p.go)
  msg('hello',person..': Hey, {PLAYER}! We meet again!\\pHow is your POKEMON doing?')
  msg('partner',person..': My '..names[species]..' and I have been training together.\\pWe are getting stronger every day!')
  msg('forest',person..': I am heading through VIRIDIAN FOREST.\\pNext time we meet, how about a friendly battle?')
  move(lid,p.back)
  rows[#rows+1]={op='setvar',DONE,1}
  rows[#rows+1]={op='releaseall'};rows[#rows+1]={op='end'}
  vm.scripts[KEY]=rows
  Field.lock(LOCK)
  if not vm:start(KEY) then cleanup();return false end
  return true
end
local function tick()
  local vm=Space.vm
  if active then
    if active.vm~=vm or active.map~=Space.mapId or not vm:isRunning() then cleanup() end
    return
  end
  if not Field.running or not Space.active or not vm or not vm.store or not route(Space.mapId) or O._mapId~=Space.mapId or C._mapId~=Space.mapId then attempt=nil;return end
  if attempt~=vm then attempt=vm;attemptX=nil;attemptY=nil;failed=nil end
  if failed or vm:isRunning() or Field.isLocked() or P.moving or P.boulderPush or P.surfing or (Runtime.uiBusy and Runtime.uiBusy()) then return end
  local game=Field._game;local world=game and (game.overworld or game.world)
  if world and world.mapSetup or Space._pendingOnFrame or Space._deferOnFrameForFade or (Field.callbackPending and Field.callbackPending()) then return end
  local x,y=P.cellX,P.cellY
  if not x or not y or x<1 or x>10 or y<54 or y>81 then return end
  -- Opening route greeting is never replayed as a late-game random quest.
  local champion=Flags.getFlag(vm.store,vm.ctx,0x82C);local brock=Flags.getFlag(vm.store,vm.ctx,0x820)
  if champion==true or champion==1 or brock==true or brock==1 or (tonumber(Flags.getVar(vm.store,vm.ctx,0x7F35)) or 0)>0 then return end
  local species=Flags.getVar(vm.store,vm.ctx,THIRD);local who=Flags.getVar(vm.store,vm.ctx,IDENTITY)
  if not names[species] or (who~=1 and who~=2) or Flags.getVar(vm.store,vm.ctx,DONE)~=0 then return end
  if attemptX==x and attemptY==y then return end
  attemptX,attemptY=x,y
  local ok,err=pcall(begin,vm,who,species,x,y)
  if not ok then cleanup();failed=true;mod.log:warn('Route 2 encounter unavailable: %s',tostring(err)) end
end
if not Field._frlgRoute2V10 then
  local update=Field.update
  Field.update=function(...)
    local result=update(...)
    tick()
    return result
  end
  local halt=Vm.halt
  Vm.halt=function(self,...)
    local own=active and active.vm==self
    local result=halt(self,...)
    if own then cleanup() end
    return result
  end
  if type(Field.stop)=='function' then local stop=Field.stop;Field.stop=function(...) cleanup();attempt=nil;return stop(...) end end
  Field._frlgRoute2V10=true
  mod.log:info('FRLG V10: Route 2 friendly rival event installed')
end
