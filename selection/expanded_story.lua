-- V11: optional friendly rival encounters. The original ROM scripts stay intact.
local mod=...
local F=require('src.core.game3.field')
local S=require('src.core.game3.scripting.space')
local Flags=require('src.core.game3.scripting.flags')
local Vm=require('src.core.game3.scripting.vm')
local Ctx=require('src.core.game3.scripting.ctx')
local Ops=require('src.core.game3.scripting.ops_a')
local Text=require('src.core.game3.scripting.text_ir')
local O=require('src.core.game3.objects')
local C=require('src.core.game3.collision')
local P=require('src.core.game3.player')
local R=require('src.core.game3.runtime')
local Trainers=require('src.core.game3.scripting.trainers')
local KEY='__frlg_expanded_rival';local LOCK='frlg_expanded_rival'
local THIRD,WHO=0x7F32,0x7F33
local names={[1]='BULBASAUR',[4]='CHARMANDER',[7]='SQUIRTLE'}
-- Map aliases are normalized; badge gates do not require earlier optional events.
local events={
 {map='VIRIDIANFOREST',badge=0,flag=0x7F35,level=9,green={{39,7}},red={{60,7}},hello='I promised you a battle! Let us see how our partners have grown.'},
 {map='CERULEANCITY',badge=1,flag=0x7F36,level=20,green={{39,17},{132,18}},red={{61,17},{25,18}},hello='I made it through MT. MOON! How about another battle?'},
 {map='VERMILIONCITY',badge=2,flag=0x7F37,hello='The harbor is amazing! I am going to train my team before heading east.'},
 {map='LAVENDERTOWN',badge=3,flag=0x7F38,hello='Something strange is going on at POKEMON TOWER. Take care if you go inside.'},
 {map='CELADONCITY',badge=4,flag=0x7F39,level=35,green={{40,32},{132,33},{36,31}},red={{62,32},{25,33},{143,31}},hello='Four badges already! I have been working on a stronger team. Ready?'},
 {map='FUCHSIACITY',badge=5,flag=0x7F3A,level=42,green={{40,39},{132,39},{36,40},{30,38}},red={{62,39},{25,39},{143,40},{130,38}},hello='I trained near the SAFARI ZONE. Let us put that training to the test!'},
 {map='CINNABARISLAND',badge=6,flag=0x7F3B,level=48,green={{40,45},{132,45},{36,46},{31,45},{209,46}},red={{62,45},{25,45},{143,46},{130,45},{142,46}},hello='We are getting close to the LEAGUE. I will not hold back this time!'},
 {map='VICTORYROAD',badge=8,flag=0x7F3C,level=56,green={{40,53},{132,54},{36,54},{31,53},{210,54}},red={{62,53},{25,54},{143,54},{130,53},{142,54}},hello='This is our last test before the LEAGUE. Give it everything you have!'},
 {map='PALLETTOWN',badge=8,flag=0x7F3D,level=72,green={{40,68},{132,69},{36,70},{31,69},{210,70}},red={{62,68},{25,69},{143,70},{130,69},{142,70}},hello='You became CHAMPION! Let us have a battle like old times.',post=true},
}
local active,lastVm,lastMap,lastX,lastY,failed,postUsed
local function mapKey(m) return tostring(m or ''):upper():gsub('[^A-Z0-9]',''):gsub('^MAP',''):gsub('^FR',''):gsub('^LG','') end
local function badgeCount(vm) local n=0;for i=0,7 do if Flags.getFlag(vm.store,vm.ctx,0x820+i) then n=n+1 end end;return n end
local function match(e,k) return k==e.map or (e.map=='VICTORYROAD' and k:match('^VICTORYROAD[123]F$')) end
local function choose(vm,k,b)
 for _,e in ipairs(events) do
  if match(e,k) and b>=e.badge and (e.post and not postUsed and Flags.getFlag(vm.store,vm.ctx,0x82C) or not e.post and Flags.getVar(vm.store,vm.ctx,e.flag)==0) then return e end
 end
end
local dirs={{0,-1,0x11,0x10,0,1,'down'},{1,0,0x13,0x12,2,3,'left'},{-1,0,0x12,0x13,3,2,'right'},{0,1,0x10,0x11,1,0,'up'}}
local function safe(x,y)
 if not C.inBounds(x,y) or not C.isWalkable(x,y) or O.blocks(x,y,nil,3) then return false end
 if C._warps and C._warps[y*1024+x] then return false end
 if C.behavior then local b=C.behavior(x,y);if type(b)=='number' and b>=0x60 and b<=0x7F then return false end end
 return true
end
local function plan(x,y)
 for _,d in ipairs(dirs) do local a,b=d[1],d[2]
  if safe(x+a,y+b) and safe(x+2*a,y+2*b) and safe(x+3*a,y+3*b) then
   return {x=x+3*a,y=y+3*b,go={d[4],d[4],d[5],0xFE},back={d[3],d[3],0xFE},playerFace=d[6],facing=d[7]}
  end
 end
end
-- Manga-inspired signature sets (FRLG move IDs); introduced at Cinnabar
-- and later to preserve the original early-game difficulty. Ditto and the
-- assigned starter keep the native level-up moveset.
local signature={
 [40]={47,34,3,156},     -- Wigglytuff: Sing, Body Slam, DoubleSlap, Rest
 [36]={118,94,107,236},  -- Clefable: Metronome, Psychic, Minimize, Moonlight
 [31]={89,34,24,40},     -- Nidoqueen: Earthquake, Body Slam, Double Kick, Poison Sting
 [209]={44,29,46,70},    -- Snubbull: Bite, Headbutt, Roar, Strength
 [210]={44,29,46,70},    -- Granbull: Bite, Headbutt, Roar, Strength
 [62]={66,57,95,34},     -- Poliwrath: Submission, Surf, Hypnosis, Body Slam
 [25]={85,86,98,104},    -- Pikachu: Thunderbolt, Thunder Wave, Quick Attack, Double Team
 [143]={34,281,156,173}, -- Snorlax: Body Slam, Yawn, Rest, Snore
 [130]={63,57,44,82},    -- Gyarados: Hyper Beam, Surf, Bite, Dragon Rage
 [142]={246,17,44,97},   -- Aerodactyl: AncientPower, Wing Attack, Bite, Agility
}
local function party(e,sp,who)
 local lv=e.level;local threshold=sp==7 and 36 or (sp==4 and 36 or 32)
 local starter=sp+(lv>=threshold and 2 or lv>=16 and 1 or 0)
 local t={}
 for _,m in ipairs((who==1 and e.green or e.red) or {}) do
  local mon={species=m[1],level=m[2],rawIv=100,iv=12}
  local moves=lv>=48 and signature[m[1]]
  if moves then mon.moves={moves[1],moves[2],moves[3],moves[4]} end
  t[#t+1]=mon
 end
 t[#t+1]={species=starter,level=lv,rawIv=128,iv=15};return t
end
local get=Trainers.get
Trainers.get=function(id,...)
 if active and active.record and tonumber(id)==active.tid then return active.record end
 return get(id,...)
end
local function cleanup()
 local a=active;active=nil;if not a then return end
 pcall(O.removeRuntimeObject,a.id,a.owner);F.unlock(LOCK)
end
-- Delegate actual battles to the native adapter, which also invokes V27's
-- normal BattleBridge renderer. Custom variables are written on confirmed win.
local dispatch=Ops.dispatch
Ops.dispatch=function(vm,row,...)
 if row.op~='frlg_friendly_battle' then return dispatch(vm,row,...) end
 local a=active
 if not a or a.vm~=vm or not a.record then vm:halt(true);return true end
 local ctx=vm.ctx;local ready=false
 Flags.setVar(vm.store,ctx,Ctx.VAR_LAST_TALKED,a.lid);Ctx.selectObject(ctx,a.lid)
 local foe=Trainers.foeFromId(a.tid)
 if not foe or not vm.adapters or not vm.adapters.startTrainerBattle then vm:halt(true);return true end
 local function valid() return active==a and S.vm==vm and S.mapId==a.map end
 local function stop() if valid() then vm:halt(true);F.unlock() end end
 ctx.mode='native';ctx.status='waiting';ctx.nativePoll=function()return ready end
 local function done(result)
  if not valid() then return end
  if result~='win' then stop();return end
  if a.event.post then postUsed=true end
  Flags.setVar(vm.store,ctx,a.event.flag,1);ready=true
 end
 local ok,result=pcall(vm.adapters.startTrainerBattle,foe,done,{trainerId=a.tid,trainerName=a.record.name,trainerPicId=a.record.pic,defeatText=Text.fromAscii('That was a great battle!',{dialect='frlg'}),cancel=stop,failed=stop})
 if not ok or not result then stop() end
 return true
end
local function begin(vm,e,who,sp,b,x,y)
 local p=plan(x,y);if not p then return false end
 local name=who==1 and 'GREEN' or 'RED'
 local owner='frlg_3d_character_starter_select:third_'..(who==1 and (b>=4 and 'leaf' or 'green') or 'red')
 local mt=({up=7,down=8,left=9,right=10})[p.facing]
 local id=O.addRuntimeObject(S.mapId,{x=p.x,y=p.y,graphicsId=who==1 and 7 or 0,movementType=mt,facing=p.facing,elevation=3,rangeX=0,rangeY=0,trainerType=0},owner)
 if not id then return false end
 active={id=id,owner=owner,vm=vm,map=S.mapId,event=e};local a=active
 for _,d in ipairs(O.runtimeByMap[S.mapId] or {}) do if d.id==id then a.lid=d.localId;break end end
 if not a.lid or not O.find(a.lid) then cleanup();return false end
 if e.level then
  -- Private runtime ID: never write native trainer flags for it.
  a.tid=30000
  while get(a.tid) do a.tid=a.tid+1 end
  local t=party(e,sp,who)
  -- Use existing ordinary trainer portrait/class metadata, not Blue's class.
  local pack=Trainers.pack and Trainers.pack();local template
  for k,v in pairs(pack and pack.trainers or {}) do
   if tonumber(v.gender)==(who==1 and 1 or 0) and tonumber(v.class) and tonumber(v.class)<80 and v.pic~=nil and # (v.party or {})>0 then template=get(k);if template then break end end
  end
  if not template then cleanup();return false end
  local r={};for k,v in pairs(template) do r[k]=v end
  r.id=a.tid;r.name=name;r.className='PKMN TRAINER';r.party=t;r.partySize=#t;r.lastLevel=e.level;r.partyFlags=0;r.doubleBattle=false;r.items={0,0,0,0};r.dialogs={};r.aiFlags=3;r.ai={checkBadMove=true,checkViability=true};r.scriptKey=nil;r.introTextKey=nil;r.defeatTextKey=nil;r.victoryTextKey=nil;r.notEnoughTextKey=nil
  a.record=r
 end
 local rows={{op='lockall'}}
 local function add(r)rows[#rows+1]=r end
 local function move(lid,seq)add({op='applymovement',localId=lid,movement=seq});add({op='waitmovement',localId=lid}) end
 local function msg(tag,t)local k=KEY..'_'..tag;vm.text[k]=Text.fromAscii(name..': '..t,{dialect='frlg'});add({op='message',ptr=k});add({op='waitmessage'});add({op='waitbuttonpress'});add({op='closemessage'}) end
 move(0xFF,{p.playerFace,0xFE});move(a.lid,p.go)
 msg('hello',e.hello)
 if e.level then add({op='frlg_friendly_battle'});msg('after','That was fun, {PLAYER}! See you again on the road!') else msg('after','Good luck, {PLAYER}! See you again soon!');add({op='setvar',e.flag,1}) end
 move(a.lid,p.back);add({op='releaseall'});add({op='end'});vm.scripts[KEY]=rows
 F.lock(LOCK);if not vm:start(KEY) then cleanup();return false end;return true
end
local function tick()
 local vm=S.vm
 if active then if active.vm~=vm or active.map~=S.mapId or not vm:isRunning() then cleanup() end;return end
 if lastVm~=vm or lastMap~=S.mapId then lastVm,lastMap=vm,S.mapId;lastX,lastY=nil,nil;failed=nil;postUsed=nil end
 if failed or not F.running or not S.active or not vm or not vm.store or O._mapId~=S.mapId or C._mapId~=S.mapId then return end
 if vm:isRunning() or F.isLocked() or P.moving or P.boulderPush or P.surfing or (R.uiBusy and R.uiBusy()) then return end
 local game=F._game;local world=game and (game.overworld or game.world)
 if (world and world.mapSetup) or S._pendingOnFrame or S._deferOnFrameForFade or (F.callbackPending and F.callbackPending()) then return end
 local x,y=P.cellX,P.cellY;if not x or not y or (lastX==x and lastY==y) then return end
 local sp,who=Flags.getVar(vm.store,vm.ctx,THIRD),Flags.getVar(vm.store,vm.ctx,WHO)
 if not names[sp] or (who~=1 and who~=2) then return end
 local b=badgeCount(vm);local e=choose(vm,mapKey(S.mapId),b);if not e then return end
 if e.level then local session=R.getSession and R.getSession();local healthy=false;for _,m in ipairs(session and session.party or {}) do if not m.isEgg and (tonumber(m.hp) or 0)>0 then healthy=true;break end end;if not healthy then return end end
 lastX,lastY=x,y
 local ok,err=pcall(begin,vm,e,who,sp,b,x,y);if not ok then cleanup();failed=true;mod.log:warn('Friendly rival encounter unavailable: %s',tostring(err)) end
end
local update=F.update;F.update=function(...)local r=update(...);tick();return r end
local halt=Vm.halt;Vm.halt=function(self,...)local own=active and active.vm==self;local r=halt(self,...);if own then cleanup() end;return r end
if F.stop then local stop=F.stop;F.stop=function(...)cleanup();lastVm=nil;lastMap=nil;return stop(...) end end
mod.log:info('FRLG V12 manga rival encounters installed')
