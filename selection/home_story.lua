-- Opening household scene. Uses the existing third-trainer owner tags and
-- native starter flags; does not modify native ROM scripts, signs or Mom.
local mod=...
local F=require('src.core.game3.field')
local S=require('src.core.game3.scripting.space')
local Flags=require('src.core.game3.scripting.flags')
local Vm=require('src.core.game3.scripting.vm')
local Text=require('src.core.game3.scripting.text_ir')
local O=require('src.core.game3.objects')
local C=require('src.core.game3.collision')
local P=require('src.core.game3.player')
local R=require('src.core.game3.runtime')
local GOT,THIRD,WHO,SEEN=0x828,0x7F32,0x7F33,0x7F3E
local INTRO,TALK,LOCK='__frlg_home_intro','__frlg_home_talk','frlg_home_intro'
local active,failedVm,failedMap
local function isHome(id)
 local s=tostring(id or '')
 local g,n=s:match('^(%d+)[:/,](%d+)$')
 if g then return tonumber(g)==4 and tonumber(n)==0 end
 local k=s:upper():gsub('[^A-Z0-9]',''):gsub('^MAP',''):gsub('^FR',''):gsub('^LG','')
 k=k:gsub('^PALLETTOWN','')
 if k=='PLAYERSHOUSE1F' or k=='PLAYERHOUSE1F' or k=='REDSHOUSE1F' or k=='REDHOUSE1F' then return true end
 -- Numeric packed IDs can be ambiguous. Require the exact native Mom
 -- event signature (local ID 1, graphics 88, 8,4) before accepting them.
 if tonumber(id)==4 or tonumber(id)==1024 then
  local es=S.bundle and S.bundle.events;local e=es and es[id];local ds=e and (e.objects or e.objectEvents)
  if type(ds)=='table' then
   for _,d in pairs(ds) do
    if tonumber(d.localId or d.index)==1 and tonumber(d.graphicsId or d.gfxId or d.graphics)==88 and tonumber(d.x)==8 and tonumber(d.y)==4 then return true end
   end
  end
 end
 return false
end
local function identity(vm)
 local who=Flags.getVar(vm.store,vm.ctx,WHO)
 if who==1 or who==2 then return who end
 local session=R.getSession and R.getSession();local gender=session and session.gender
 if gender==0 or gender=='male' or gender=='boy' then return 1 end
 if gender==1 or gender=='female' or gender=='girl' then return 2 end
end
local function beforeStarter(vm)
 return vm and vm.store and not Flags.getFlag(vm.store,vm.ctx,GOT) and Flags.getVar(vm.store,vm.ctx,THIRD)==0
end
local function unlock(a)
 if a and a.greeting then a.greeting=false;F.unlock(LOCK) end
end
local function cleanup()
 local a=active;active=nil
 if not a then return end
 unlock(a)
 pcall(O.removeRuntimeObject,a.id,a.owner)
end
local function safe(x,y)
 if not C.inBounds(x,y) or not C.isWalkable(x,y) or O.blocks(x,y,nil,3) then return false end
 if P.cellX==x and P.cellY==y then return false end
 if C._warps and C._warps[y*1024+x] then return false end
 return true
end
local function scripts(vm,who)
 local name=who==1 and 'GREEN' or 'RED'
 local function make(k,lines,once)
  local rows={{op='lockall'}}
  for i,line in ipairs(lines) do
   local t=k..'_text_'..i;vm.text[t]=Text.fromAscii(line,{dialect='frlg'})
   for _,r in ipairs({{op='message',ptr=t},{op='waitmessage'},{op='waitbuttonpress'},{op='closemessage'}}) do rows[#rows+1]=r end
  end
  if once then rows[#rows+1]={op='setvar',SEEN,1} end
  rows[#rows+1]={op='releaseall'};rows[#rows+1]={op='end'};vm.scripts[k]=rows
 end
 make(INTRO,{
  'MOM: Good morning, {PLAYER}! '..name..' is here with me.',
  who==1 and 'GREEN: Thanks for letting me stay here, MOM.\\pIt really feels like home.' or 'RED: Morning, {PLAYER}! Your mom was just telling me about today.',
  name..': We are finally going to get our own POKEMON!\\pI will see you at Professor OAK\'s lab.',
  'MOM: Take care, both of you.\\pCome home whenever you need a rest!'
 },true)
 make(TALK,{name..': I cannot wait to get my first POKEMON!\\pSee you at Professor OAK\'s lab, {PLAYER}!'},false)
end
local function spawn(vm,who)
 -- Native Mom is at (8,4), looking left. The packed house layout has
 -- the matching west-side chair tiles (5,4)/(5,5) and the table at 6/7.
 -- Prefer the opposite side; never spawn behind Mom at x=9.
 local x,y,facing
 for _,c in ipairs({{5,4,'right'},{5,5,'right'},{4,4,'right'},{4,5,'right'},{6,6,'up'},{7,6,'up'}}) do
  if safe(c[1],c[2]) then x,y,facing=c[1],c[2],c[3];break end
 end
 if not x then return end
 local owner='frlg_3d_character_starter_select:third_'..(who==1 and 'green' or 'red')
 scripts(vm,who)
 local id=O.addRuntimeObject(S.mapId,{x=x,y=y,graphicsId=who==1 and 7 or 0,movementType=({up=7,right=10})[facing],facing=facing,elevation=3,rangeX=0,rangeY=0,trainerType=0,scriptKey=TALK},owner)
 if not id then return end
 active={id=id,owner=owner,vm=vm,map=S.mapId,who=who,x=x,y=y}
 for _,d in ipairs(O.runtimeByMap[S.mapId] or {}) do if d.id==id then active.lid=d.localId;break end end
 if not active.lid or not O.find(active.lid) then cleanup();return end
 return active
end
local function idle(vm)
 if vm:isRunning() or F.isLocked() or P.moving or P.boulderPush or P.surfing or (R.uiBusy and R.uiBusy()) then return false end
 local game=F._game;local world=game and (game.overworld or game.world)
 return not (world and world.mapSetup or S._pendingOnFrame or S._deferOnFrameForFade or (F.callbackPending and F.callbackPending()))
end
local function tick()
 local vm=S.vm;local map=S.mapId
 local eligible=F.running and S.active and isHome(map) and beforeStarter(vm) and O._mapId==map and C._mapId==map
 if active and (not eligible or active.vm~=vm or active.map~=map) then cleanup() end
 if not eligible then failedVm,failedMap=nil,nil;return end
 if failedVm==vm and failedMap==map then return end
 if active and active.greeting and not vm:isRunning() then unlock(active) end
 if not idle(vm) then return end
 local who=identity(vm);if not who then return end
 if active and (active.who~=who or not O.find(active.lid)) then cleanup() end
 local a=active or spawn(vm,who);if not a then return end
 if Flags.getVar(vm.store,vm.ctx,SEEN)==0 and not a.attempted then
  local x,y=P.cellX,P.cellY
  if not x or not y or math.min(math.abs(x-a.x)+math.abs(y-a.y),math.abs(x-8)+math.abs(y-4))>4 then return end
  a.attempted=true;a.greeting=true;F.lock(LOCK)
  if not vm:start(INTRO) then unlock(a);a.attempted=false end
 end
end
-- The talk key is also installed on the object definition. Preserve the
-- native talk adapter so it still handles turning, input and message state.
local talk=Vm.startTalk
Vm.startTalk=function(self,k,lid,facing,...)
 local a=active
 if a and a.vm==self and a.map==S.mapId and beforeStarter(self) and tonumber(lid)==tonumber(a.lid) then
  return talk(self,TALK,lid,facing,...)
 end
 return talk(self,k,lid,facing,...)
end
local update=F.update
F.update=function(...)
 local r=update(...)
 local ok,err=pcall(tick)
 if not ok then cleanup();failedVm,failedMap=S.vm,S.mapId;mod.log:warn('Opening house scene unavailable: %s',tostring(err)) end
 return r
end
if type(F.stop)=='function' then local stop=F.stop;F.stop=function(...) cleanup();failedVm,failedMap=nil,nil;return stop(...) end end
mod.log:info('FRLG opening house scene installed; existing rival outfit progression retained')
