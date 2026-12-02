-- Optional FRLG 3D story expansion. Native quests, warps and battles remain authoritative.
-- Private save variables follow the existing starter/third-trainer scheme.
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
local Ctx=require('src.core.game3.scripting.ctx')
local Ops=require('src.core.game3.scripting.ops_a')
local Trainers=require('src.core.game3.scripting.trainers')
local Pk=require('src.core.game3.pokemon')
local Map=require('src.core.game3.map')
local KEY,LOCK='__frlg_sevii_chronicles','frlg_sevii_chronicles'
local THIRD,WHO=0x7F32,0x7F33
local CHAMP,ISLAND123,ISLAND4567,LINK=0x82C,0x845,0x846,0x844
local function flag(vm,n) local v=Flags.getFlag(vm.store,vm.ctx,n);return v==true or v==1 end
local function var(vm,n) return tonumber(Flags.getVar(vm.store,vm.ctx,n)) or 0 end
local function clean(s) return tostring(s or ''):upper():gsub('[^A-Z0-9]',''):gsub('^MAP',''):gsub('^FR',''):gsub('^LG','') end
-- Map group/order from FRLG native map list. Avoid guessing packed numeric ID endianness.
local ids={['1:1']='MTMOON1F',['1:2']='MTMOONB1F',['1:3']='MTMOONB2F',['1:9']='SSANNEDECK',['1:47']='SILPHCO1F',['1:88']='POKEMONTOWER1F',['1:114']='FIVEISLANDROCKETWAREHOUSE',['8:2']='LAVENDERTOWNVOLUNTEERPOKEMONHOUSE',['4:3']='PALLETTOWNPROFESSOROAKSLAB',['3:0']='PALLETTOWN',['3:5']='VERMILIONCITY',['3:9']='INDIGOPLATEAUEXTERIOR',['3:12']='ONEISLAND',['3:13']='TWOISLAND',['3:14']='THREEISLAND',['3:15']='FOURISLAND',['3:16']='FIVEISLAND',['3:17']='SEVENISLAND',['3:18']='SIXISLAND',['3:45']='ONEISLANDKINDLEROAD',['3:47']='TWOISLANDCAPEBRINK',['3:49']='THREEISLANDPORT',['3:62']='SEVENISLANDTRAINERTOWER',['13:0']='INDIGOPLATEAUPOKEMONCENTER1F',['32:0']='ONEISLANDPOKEMONCENTER1F'}
local aliases={OAKSLAB='PALLETTOWNPROFESSOROAKSLAB',PROFESSOROAKSLAB='PALLETTOWNPROFESSOROAKSLAB',SSANNEOPENDECK='SSANNEDECK',SSANNEBOW='SSANNEDECK',INDIGOLOBBY='INDIGOPLATEAUPOKEMONCENTER1F',INDIGOPLATEAULOBBY='INDIGOPLATEAUPOKEMONCENTER1F',ROCKETWAREHOUSE='FIVEISLANDROCKETWAREHOUSE',MRFUJISHOUSE='LAVENDERTOWNVOLUNTEERPOKEMONHOUSE'}
local function mapKey(id,def)
 local g,n=tostring(id or ''):match('^(%d+)[:/,](%d+)$')
 if g then return ids[tonumber(g)..':'..tonumber(n)] or '' end
 for _,s in pairs({id,def and def.name,def and def.mapName}) do
  local k=clean(s);k=aliases[k] or k
  for _,v in pairs(ids) do if v==k then return k end end
 end
 return ''
end
local function badges(vm) local n=0;for i=0,7 do if flag(vm,0x820+i) then n=n+1 end end;return n end
-- Speakers: c = other Kanto trainer, r = Ruby, s = Sapphire. Every entry has
-- its own completion variable; optional meetings never gate vanilla quests.
local events={
 {id=0x7F40,maps={'MTMOON1F','MTMOONB1F'},pre=true,badge=1,unless=0x232,actors={'c'},lines={{'c','I saw some TEAM ROCKET members looking for fossils. I will check this passage. You take the other one!'},{'c','If we find anything, we can compare notes in CERULEAN CITY.'}}},
 {id=0x7F41,maps={'SSANNEDECK'},pre=true,actors={'c'},need=0x234,lines={{'c','Look at that ocean! The crew told me about islands far south of here.'},{'c','Someday, after our LEAGUE challenge, let us explore them together.'}}},
 {id=0x7F42,maps={'POKEMONTOWER1F'},pre=true,badge=3,unless=0x23C,actors={'c'},lines={{'c','The people here are worried about MR. FUJI. I will talk to them while you investigate the tower.'},{'c','Be careful. If those ghosts are connected to TEAM ROCKET, we need to find out why.'}}},
 {id=0x7F43,maps={'SILPHCO1F'},pre=true,actors={'c'},unless=0x250,lines={{'c','TEAM ROCKET has taken over SILPH! I will look for a safe way out for the workers.'},{'c','You and BLUE can handle the trainers upstairs. Let us meet again when this is over.'}}},
 {id=0x7F44,maps={'INDIGOPLATEAUEXTERIOR','INDIGOPLATEAUPOKEMONCENTER1F','PALLETTOWN'},post=true,actors={'c'},lines={{'c','You did it, {PLAYER}! The CHAMPION of KANTO!'},{'c','Remember those islands? When you are ready, meet me in VERMILION CITY.'}}},
 {id=0x7F45,maps={'THREEISLAND','THREEISLANDPORT'},pre=true,need=ISLAND123,actors={'r','s'},lines={{'r','Hello. I am RUBY. We came from HOENN to see how trainers raise POKEMON here.'},{'s','And I am SAPPHIRE! Have you seen a little girl nearby? People say she is missing.'},{'r','We will ask around. You should check the forest if you are heading that way.'},{'s','Next time we meet, let us have a battle!'}}},
 {id=0x7F46,maps={'VERMILIONCITY'},post=true,actors={'c'},lines={{'c','Ready for another adventure, {PLAYER}? I heard CELIO is working on a link to HOENN.'},{'c','Let us meet on ONE ISLAND. I will help look into those rumors about TEAM ROCKET.'}}},
 {id=0x7F47,maps={'ONEISLAND','ONEISLANDPOKEMONCENTER1F'},post=true,actors={'c','r','s'},lines={{'c','{PLAYER}, these trainers are visiting from HOENN. CELIO could use our help.'},{'r','I am RUBY. PROFESSOR BIRCH asked us to look into the connection between our regions.'},{'s','And I am SAPPHIRE! A KANTO CHAMPION, huh? Let us have two separate battles!'},{'c','We can each take one opponent. Let us meet outside for the challenge.'}}},
 {id=0x7F48,maps={'ONEISLANDKINDLEROAD'},post=true,unless=0x2DD,actors={'c'},lines={{'c','There are rumors about a strange gemstone at MT. EMBER. TEAM ROCKET might be after it.'},{'c','I will check the trail. You look for the source of the rumors.'}}},
 {id=0x7F49,maps={'TWOISLAND','TWOISLANDCAPEBRINK'},post=true,need=ISLAND4567,actors={'c'},lines={{'c','It is nice to have a quiet moment. We have come a long way since PALLET TOWN.'},{'c','When we finish this mission, let us challenge RUBY and SAPPHIRE together.'}}},
 {id=0x7F4A,maps={'FOURISLAND'},post=true,need=ISLAND4567,actors={'c'},lines={{'c','LORELEI lives here. I heard something is happening in ICEFALL CAVE.'},{'c','We should see whether she needs help. I will ask around town.'}}},
 {id=0x7F4B,maps={'SIXISLAND'},post=true,need=ISLAND4567,unless=0x2DC,actors={'c','r','s'},lines={{'r','The ruins here may hold a clue to the second gemstone. We should be careful.'},{'s','I will search the paths north of town. RUBY, come with me!'},{'c','Let us investigate RUIN VALLEY. If we find the gemstone, we will tell CELIO.'}}},
 {id=0x7F4C,maps={'FIVEISLAND'},post=true,need=0x2D6,unless=0x2DC,actors={'c','r','s'},lines={{'s','TEAM ROCKET is using a warehouse on this island!'},{'r','We can watch the paths and warn anyone who gets too close.'},{'c','I will cover the entrance while you take on the executives. Stay alert for the SAPPHIRE!'}}},
 {id=0x7F4D,maps={'ONEISLAND','ONEISLANDPOKEMONCENTER1F'},post=true,need=LINK,actors={'c','r','s'},lines={{'r','The network connection to HOENN is complete. Thank you for helping CELIO.'},{'s','That means we can finally have that battle we talked about!'},{'c','Meet us near TRAINER TOWER on SEVEN ISLAND when you are ready.'}}},
 {id=0x7F4E,maps={'SEVENISLAND','SEVENISLANDTRAINERTOWER'},post=true,need=LINK,actors={'c','r','s'},lines={{'s','KANTO and HOENN together! This will be an adventure to remember.'},{'r','Let us switch opponents for our final challenge!'},{'c','This time we will each battle the trainer we did not face before.'}}},
}
-- New completion variables deliberately independent of V4.18.3 dialogue flags.
local FIRST,FINAL=0x7F50,0x7F51
local Tickets=assert((loadstring or load)(assert(mod:read('selection/event_tickets.lua')),'@selection/event_tickets.lua'))()
local MYSTIC,FAREWELL,EON,FUJI_CLUE,OLDSEA=0x7F52,0x7F53,0x7F54,0x7F55,0x7F56
local Sites=assert((loadstring or load)(assert(mod:read('selection/quest_sites.lua')),'@selection/quest_sites.lua'))()
local mysticScene={id=MYSTIC,ticket='mystic',actors={'t'},lines={{'t','Thanks to you, the network now connects KANTO and HOENN!'},{'t','I have learned of a distant place called NAVEL ROCK. Please take this ticket and investigate.'}}}
local farewellScene={id=FAREWELL,ticket='aurora',actors={'c','r','s'},lines={{'r','That was a wonderful battle. PROFESSOR BIRCH told us about a mysterious place called BIRTH ISLAND.'},{'s','Take this ticket! We hope you discover something amazing there.'}},after={{'r','We are heading home to HOENN. I hope you will visit us there someday.'},{'s','And when you do, we are having another battle! See you in HOENN!'},{'c','What an adventure! We still have more islands to explore. Let us visit PROFESSOR OAK when we get home.'}}}
local eonScene={id=EON,ticket='eon',actors={'o'},lines={{'o','Ah, {PLAYER}! PROFESSOR ELM has just called from JOHTO. One moment, please.'},{'o','OAK speaking. Yes, ELM, our CHAMPION is here.'},{'o','OAK! I heard about the new link with HOENN. A colleague sent a ticket for SOUTHERN ISLAND. Please pass it to your young trainer.','ELM (PHONE)'},{'o','Thank you, ELM. I will make sure it reaches the right hands.'},{'o','Here you are, {PLAYER}. This is the EON TICKET. Keep it safe for your future voyage to HOENN.'}},after={{'o','There is no regular ferry from KANTO to SOUTHERN ISLAND yet. Keep the ticket until a route is available.'}}}
-- FRLG has receipt flag 0x2A9 but no Old Sea Map item table entry.
-- Keep the map as a persistent quest reward, not an invalid Bag item.
local fujiClue={id=FUJI_CLUE,nativeLid=1,actors={'f'},lines={{'f','Have you read the research journals in the POKEMON MANSION on CINNABAR ISLAND?'},{'f','They tell of MEW and a powerful POKEMON created from its genes.'},{'f','Search CERULEAN CAVE for that POKEMON. When your encounter is over, return to me.'}}}
local oldSeaScene={id=OLDSEA,nativeLid=1,ticket='oldsea',actors={'f'},lines={{'f','You have faced MEWTWO. The research at the POKEMON MANSION has caused much suffering.'},{'f','Long ago, explorers found an island where a rare POKEMON lived in peace.'},{'f','I kept this OLD SEA MAP safe for many years. I believe you will respect the island and its inhabitants.'}},after={{'f','FARAWAY ISLAND lies beyond our regular ferry routes. Keep the map safe until a voyage can be arranged.'}}}
local function nativeLid(e)
 if e==mysticScene then return 3 elseif e==eonScene then return 4 end
 return e and e.nativeLid
end
local function done(vm,id) return var(vm,id)>0 end
-- Infer only narrative prerequisites from existing downstream accomplishments;
-- never mutate prior flags or invent victories when upgrading a save.
local function invited(vm) return done(vm,0x7F46) or done(vm,0x7F47) or done(vm,FIRST) or done(vm,0x7F4D) or done(vm,FINAL) or done(vm,FAREWELL) end
local function introduced(vm) return done(vm,0x7F47) or done(vm,FIRST) or done(vm,0x7F4D) or done(vm,FINAL) or done(vm,FAREWELL) end
local function firstWon(vm) return done(vm,FIRST) or done(vm,FINAL) end
local function networkMeeting(vm) return done(vm,0x7F4D) or done(vm,FINAL) or done(vm,FAREWELL) end
local function identity(vm) local sp,who=var(vm,THIRD),var(vm,WHO);return (sp==1 or sp==4 or sp==7) and (who==1 or who==2) end
local function rewardScene(vm,k,x,y)
 if not flag(vm,CHAMP) or not flag(vm,LINK) then return end
 if k=='LAVENDERTOWNVOLUNTEERPOKEMONHOUSE' and flag(vm,0x23C) and flag(vm,0x23D) and not done(vm,OLDSEA) then
  -- Secret Key confirms the mansion was explored; diary reads are not saved by vanilla.
  if flag(vm,0x2BC) and Tickets.has(vm,{item=351})==true then return oldSeaScene end
  if not done(vm,FUJI_CLUE) and not flag(vm,0x2A9) then return fujiClue end
 end
 if k=='PALLETTOWNPROFESSOROAKSLAB' and done(vm,FAREWELL) and not done(vm,EON) then return eonScene end
 if k=='ONEISLANDPOKEMONCENTER1F' and not done(vm,MYSTIC) and (not identity(vm) or (firstWon(vm) and networkMeeting(vm)) or done(vm,FINAL)) then return mysticScene end
 if (k=='SEVENISLAND' or k=='SEVENISLANDTRAINERTOWER') and done(vm,FINAL) and not done(vm,FAREWELL) then return farewellScene end
end
local matches={
 {id=FIRST,maps={'ONEISLAND'},post=true,actors={'c','r','s'},battle=1,lines={}},
 {id=FINAL,maps={'SEVENISLAND','SEVENISLANDTRAINERTOWER'},post=true,need=LINK,actors={'c','r','s'},battle=2,lines={}},
}
local function matchBattle(vm,k)
 if not flag(vm,CHAMP) then return end
 if not firstWon(vm) and k=='ONEISLAND' and invited(vm) and introduced(vm) then return matches[1] end
 if not done(vm,FINAL) and firstWon(vm) and done(vm,0x7F4E) and done(vm,MYSTIC) and networkMeeting(vm) and flag(vm,LINK) then
  for _,m in ipairs(matches[2].maps) do if m==k then return matches[2] end end
 end
end
local function sequence(vm,e)
 local id=e.id
 if id==0x7F46 then return not invited(vm) end
 if id==0x7F47 then return invited(vm) and not introduced(vm) end
 if id>=0x7F48 and id<=0x7F4C then return firstWon(vm) and not flag(vm,LINK) end
 if id==0x7F4D then return firstWon(vm) and not networkMeeting(vm) end
 if id==0x7F4E then return firstWon(vm) and networkMeeting(vm) and done(vm,MYSTIC) and not done(vm,FINAL) end
 if id==0x7F44 then return not invited(vm) end
 return true
end
local function choose(vm,k,b)
 local champ=flag(vm,CHAMP)
 for i=#events,1,-1 do local e=events[i]
  if not done(vm,e.id) and sequence(vm,e) and (not e.pre or not champ) and (not e.post or champ) and b>=(e.badge or 0)
    and (not e.need or flag(vm,e.need)) and (not e.unless or not flag(vm,e.unless)) then
   local match=false;for _,m in ipairs(e.maps) do if m==k then match=true;break end end
   if match and not (e.id==0x7F45 and flag(vm,0x2A3)) then return e end
  end
 end
end
local dirs={{0,-1,'down',1},{1,0,'left',3},{-1,0,'right',2},{0,1,'up',0}}
local movement={up=7,down=8,left=9,right=10}
local function safe(x,y)
 if not C.inBounds(x,y) or not C.isWalkable(x,y) or O.blocks(x,y,nil,3) then return false end
 if C._warps and C._warps[y*1024+x] then return false end
 if C.behavior then local b=C.behavior(x,y);if type(b)=='number' and ((b>=0x60 and b<=0x7F) or (b>=0xA0 and b<=0xA3)) then return false end end
 return true
end
local function plan(x,y,n)
 local out={}
 -- One clear cardinal lane per speaker, at least two tiles from the player.
 -- Refuse a crowded scene rather than putting a trainer inside furniture or water.
 for _,d in ipairs(dirs) do
  if safe(x+d[1],y+d[2]) and safe(x+2*d[1],y+2*d[2]) then
   out[#out+1]={x=x+2*d[1],y=y+2*d[2],facing=d[3],playerFace=d[4]}
   if #out==n then return out end
  end
 end
end
local active,staged,lastVm,lastStore,lastMap,lastX,lastY,failed
local TALK=KEY..'_talk'
local function removeStage()
 local a=staged;staged=nil;if not a then return end
 for _,o in ipairs(a.objects) do pcall(O.removeRuntimeObject,o.id,o.owner) end
end
local function cleanup()
 local a=active;active=nil;if not a then return end
 for i=#a.objects,1,-1 do local o=a.objects[i];pcall(O.removeRuntimeObject,o.id,o.owner) end
 if a.locked then F.unlock(LOCK) end
end
local function cast(who,b)
 local name=who==1 and 'GREEN' or 'RED'
 return {t={name='CELIO'},o={name='OAK'},f={name='MR. FUJI'},c={name=name,gfx=who==1 and 7 or 0,owner='frlg_3d_character_starter_select:third_'..(who==1 and (b>=4 and 'leaf' or 'green') or 'red')},r={name='RUBY',gfx=14,owner='frlg_sevii_chronicles:ruby'},s={name='SAPPHIRE',gfx=15,owner='frlg_sevii_chronicles:sapphire'}}
end
-- The already-used native friendly-trainer bridge supplies real singles.
-- Hoenn species are looked up via the engine's National Dex conversion.
local teams={r={{260,62},{350,60},{262,58},{301,57},{282,60},{351,56}},s={{257,62},{306,60},{357,58},{232,58},{321,59},{369,57}}}
local function opponent(who,round) return ((who==1)==(round==1)) and 'r' or 's' end
local function party(role,round)
 local out={};for _,m in ipairs(teams[role]) do
  local raw
  for i=1,411 do if Pk.national(i)==m[1] then raw=i;break end end
  if not raw then return nil end
  out[#out+1]={species=raw,level=m[2]+(round==2 and 10 or 0),rawIv=128,iv=15}
 end;return out
end
local get=Trainers.get
Trainers.get=function(id,...) if active and active.record and tonumber(id)==active.tid then return active.record end;return get(id,...) end
local function record(a,role,round)
 local tid=role=='r' and 31000 or 31001
 if get(tid) then return false end
 local t=party(role,round);if not t then return false end
 local pack=Trainers.pack and Trainers.pack();local template
 for k,v in pairs(pack and pack.trainers or {}) do
  if tonumber(v.gender)==(role=='s' and 1 or 0) and tonumber(v.class) and tonumber(v.class)<80 and v.pic~=nil and #(v.party or {})>0 then template=get(k);if template then break end end
 end
 if not template then return false end
 local r={};for k,v in pairs(template) do r[k]=v end
 r.id=tid;r.name=role=='r' and 'RUBY' or 'SAPPHIRE';r.className='PKMN TRAINER';r.party=t;r.partySize=#t;r.lastLevel=t[1].level;r.partyFlags=0;r.doubleBattle=false;r.items={0,0,0,0};r.dialogs={};r.aiFlags=3;r.ai={checkBadMove=true,checkViability=true};r.scriptKey=nil;r.introTextKey=nil;r.defeatTextKey=nil;r.victoryTextKey=nil;r.notEnoughTextKey=nil
 a.tid=tid;a.record=r;return true
end
local dispatch=Ops.dispatch
Ops.dispatch=function(vm,row,...)
 if row.op=='frlg_sevii_ticket' then
  local a=active
  if not a or a.vm~=vm or a.store~=vm.store or a.map~=S.mapId or not a.event.ticket then return false end
  local t=Tickets[a.event.ticket]
  local ok,added=Tickets.grant(vm,t,Flags)
  a.rewardOK=ok
  local line=ok and (added and ('Received the '..t.name..'!') or (t.ship and ('Your '..t.name..' is registered for travel.') or ('You already have the '..t.name..'.'))) or ('The ticket could not be added. Make room in your BAG and come back.')
  if t.questFlag then line=ok and (added and 'MR. FUJI entrusted you with the OLD SEA MAP!' or 'Your OLD SEA MAP is already recorded.') or 'The map could not be recorded. Please speak to MR. FUJI again.' end
  vm.text[row.ptr]=Text.fromAscii(line,{dialect='frlg'})
  return false
 elseif row.op=='frlg_sevii_reward_guard' then
  if active and not active.rewardOK then vm:halt(true);return true end
  return false
 elseif row.op=='frlg_sevii_ticket_done' then
  local a=active
  if a and a.vm==vm and a.store==vm.store and a.rewardOK then Flags.setVar(vm.store,vm.ctx,a.event.id,1) end
  return false
 end
 if row.op~='frlg_sevii_single' then return dispatch(vm,row,...) end
 local a=active
 if not a or a.vm~=vm or not a.record then vm:halt(true);return true end
 local ctx=vm.ctx;local ready=false
 Flags.setVar(vm.store,ctx,Ctx.VAR_LAST_TALKED,a.foe.lid);Ctx.selectObject(ctx,a.foe.lid)
 local foe=Trainers.foeFromId(a.tid)
 if not foe or not vm.adapters or not vm.adapters.startTrainerBattle then failed=true;vm:halt(true);return true end
 local function valid() return active==a and S.vm==vm and S.mapId==a.map and vm.store==a.store end
 local function stop() if valid() then vm:halt(true);F.unlock() end end
 ctx.mode='native';ctx.status='waiting';ctx.nativePoll=function() return ready end
 local function done(result)
  if not valid() then return end
  if result~='win' then stop();return end
  Flags.setVar(vm.store,ctx,a.event.id,1);ready=true
 end
 local ok,result=pcall(vm.adapters.startTrainerBattle,foe,done,{trainerId=a.tid,trainerName=a.record.name,trainerPicId=a.record.pic,defeatText=Text.fromAscii('Great battle!',{dialect='frlg'}),cancel=stop,failed=stop})
 if not ok or not result then stop() end
 return true
end
local function stage(vm,e,who,b,x,y)
 local spots=Sites.site(C,Map.currentDef and Map.currentDef(),x,y,function(a,c)return plan(a,c,#e.actors) end)
 if not spots then return end
 local people=cast(who,b)
 local a={vm=vm,map=S.mapId,store=vm.store,event=e,objects={},byRole={}}
 staged=a
 vm.scripts[TALK]={{op='end'}}
 for i,role in ipairs(e.actors) do
  local s,p=spots[i],people[role]
  local id=O.addRuntimeObject(a.map,{x=s.x,y=s.y,graphicsId=p.gfx,movementType=movement[s.facing],facing=s.facing,elevation=3,rangeX=0,rangeY=0,trainerType=0,scriptKey=TALK},p.owner)
  if not id then removeStage();return end
  local o={id=id,owner=p.owner,spot=s};a.objects[#a.objects+1]=o
  for _,d in ipairs(O.runtimeByMap[a.map] or {}) do if d.id==id then o.lid=d.localId;break end end
  if not o.lid or not O.find(o.lid) then removeStage();return end
  a.byRole[role]=o
 end
 return a
end
local function begin(vm,e,who,b,x,y)
 local people=cast(who,b);local a,byRole
 if nativeLid(e) then
  local lid=nativeLid(e)
  local o=O.find(lid);local ox,oy=o and (o.cellX or o.x),o and (o.cellY or o.y)
  if not ox or not oy then return false end
  a={vm=vm,map=S.mapId,store=vm.store,objects={},event=e};byRole={[e.actors[1]]={lid=lid,spot={x=ox,y=oy}}}
  removeStage()
 else
  if not staged or staged.event~=e or staged.vm~=vm or staged.store~=vm.store or staged.map~=S.mapId then return false end
  a=staged;staged=nil;byRole=a.byRole
 end
 active=a
 for _,o in pairs(byRole) do o.spot.playerFace=Sites.face(x,y,o.spot.x,o.spot.y) end
 local lines=e.lines
 if e.id==0x7F47 and flag(vm,LINK) then lines={{'c','You already restored the network! I asked our friends from HOENN to meet us here.'},{'r','I am RUBY. Thank you for helping CELIO with the network.'},{'s','And I am SAPPHIRE! Let us have our first challenge here on ONE ISLAND.'}} end
 if e.battle then
  local role=opponent(who,e.battle);local other=role=='r' and 's' or 'r'
  a.foe=byRole[role]
  if not record(a,role,e.battle) then cleanup();failed=true;return false end
  lines={{'c','I will challenge '..people[other].name..'. You take '..people[role].name..'!'},{role,'Ready? Let us have a singles battle!'}}
 end
 local rows={{op='lockall'}}
 local function add(row) rows[#rows+1]=row end
 local function dialogue(lines,suffix)
 for i,l in ipairs(lines) do
  local o=byRole[l[1]];if not o then cleanup();return false end
  add({op='applymovement',localId=0xFF,movement={o.spot.playerFace,0xFE}});add({op='waitmovement',localId=0xFF})
  local k=KEY..'_'..e.id..'_'..suffix..i
  vm.text[k]=Text.fromAscii((l[3] or people[l[1]].name)..': '..l[2],{dialect='frlg'})
  add({op='message',ptr=k});add({op='waitmessage'});add({op='waitbuttonpress'});add({op='closemessage'})
 end
 return true
 end
 if not dialogue(lines,'pre') then return false end
 if e.battle then
  add({op='frlg_sevii_single'})
  local k=KEY..'_after_'..e.id;vm.text[k]=Text.fromAscii(people.c.name..(e.battle==2 and ': Great battle! Let us talk to RUBY and SAPPHIRE before they leave.' or ': That was a great challenge! Let us keep traveling.'),{dialect='frlg'})
  add({op='message',ptr=k});add({op='waitmessage'});add({op='waitbuttonpress'});add({op='closemessage'})
 elseif e.ticket then
  local k=KEY..'_ticket_'..e.id
  vm.text[k]=Text.fromAscii('Checking ticket...',{dialect='frlg'})
  add({op='frlg_sevii_ticket',ptr=k});add({op='message',ptr=k});add({op='waitmessage'});add({op='waitbuttonpress'});add({op='closemessage'})
  -- Keep reward-dependent farewells out of failed-grant paths via dispatch.
  if e.after then add({op='frlg_sevii_reward_guard'});if not dialogue(e.after,'post') then return false end end
  add({op='frlg_sevii_ticket_done'})
 else add({op='setvar',e.id,1}) end
 add({op='releaseall'});add({op='end'});vm.scripts[KEY]=rows
 F.lock(LOCK);a.locked=true
 if not vm:start(KEY) then cleanup();return false end
 return true
end
local function eligible(vm,k,x,y)
 local reward=rewardScene(vm,k,x,y)
 if nativeLid(reward) then return reward end
 if not identity(vm) then return end
 return reward or choose(vm,k,badges(vm)) or matchBattle(vm,k)
end
local function idle(vm)
 if not F.running or not S.active or not vm or not vm.store or O._mapId~=S.mapId or C._mapId~=S.mapId then return false end
 if vm:isRunning() or F.isLocked() or P.moving or P.boulderPush or P.surfing or (R.uiBusy and R.uiBusy()) then return false end
 local game=F._game;local world=game and (game.overworld or game.world)
 return not ((world and world.mapSetup) or S._pendingOnFrame or S._deferOnFrameForFade or (F.callbackPending and F.callbackPending()))
end
local function healthy()
 local session=R.getSession and R.getSession()
 for _,m in ipairs(session and session.party or {}) do if not m.isEgg and (tonumber(m.hp) or 0)>0 then return true end end
 return false
end
local function tick()
 local vm=S.vm
 if active then if active.vm~=vm or active.store~=(vm and vm.store) or active.map~=S.mapId or not vm:isRunning() then cleanup() end;return end
 if lastVm~=vm or lastStore~=(vm and vm.store) or lastMap~=S.mapId then removeStage();lastVm,lastStore,lastMap=vm,vm and vm.store,S.mapId;lastX,lastY,failed=nil,nil,nil end
 if not idle(vm) then return end
 local x,y=P.cellX,P.cellY;if not x or not y then return end
 local k=mapKey(S.mapId,Map.currentDef and Map.currentDef())
 if lastX~=x or lastY~=y then
  Tickets.authorize(vm,Tickets.mystic,Flags);Tickets.authorize(vm,Tickets.aurora,Flags)
  lastX,lastY=x,y
 end
 local e=eligible(vm,k,x,y)
 -- Native reward NPCs are intercepted only when explicitly spoken to.
 if staged and (not e or staged.event~=e) then removeStage() end
 if not e or nativeLid(e) or failed or staged then return end
 -- Stage once per eligible scene, no automatic dialogue or battle on map entry.
 local ok,a=pcall(stage,vm,e,var(vm,WHO),badges(vm),x,y)
 if not ok or not a then removeStage();failed=true;if not ok then mod.log:warn('Sevii meeting site unavailable: %s',tostring(a)) end end
end
local talk=Vm.startTalk
if type(talk)=='function' then
 Vm.startTalk=function(self,k,lid,facing,...)
  if not active and self==S.vm and self.store and not self:isRunning() and O._mapId==S.mapId and C._mapId==S.mapId then
   local x,y=P.cellX,P.cellY;local mk=mapKey(S.mapId,Map.currentDef and Map.currentDef())
   local e=x and y and eligible(self,mk,x,y)
   local target=false
   if nativeLid(e) then target=tonumber(lid)==nativeLid(e)
   elseif e and staged and staged.event==e and staged.vm==self and staged.store==self.store and staged.map==S.mapId then
    for _,o in ipairs(staged.objects) do if tonumber(lid)==tonumber(o.lid) then target=true;break end end
   end
   if target and (not e.battle or healthy()) then
    local ok,result=pcall(begin,self,e,var(self,WHO),badges(self),x,y)
    if ok and result then return result end
    cleanup();removeStage();if not ok then mod.log:warn('Sevii meeting unavailable: %s',tostring(result)) end
   end
  end
  return talk(self,k,lid,facing,...)
 end
end
-- A render-only companion on outdoor Sevii routes. Temporary scripted
-- actors own their scene; no duplicate companion during dialogue or combat.
local Companion=assert((loadstring or load)(assert(mod:read('selection/sevii_companion.lua')),'@selection/sevii_companion.lua'))()
local trail=Companion.new()
mod.exports.seviiCompanion=function(now)
 local vm=S.vm;local who=vm and vm.store and var(vm,WHO) or 0
 local sp=vm and vm.store and var(vm,THIRD) or 0
 local Battle=require('src.core.game3.battle')
 local allowed=vm and vm.store and F.running and S.active and not active and not staged and not vm:isRunning() and not F.isLocked() and not (Battle.isActive and Battle.isActive()) and not P.surfing and not P.biking and not P.underwater and not P.flyRide and not P.jumping and not P.fishing and not (P.isVisible and not P.isVisible()) and (who==1 or who==2) and (sp==1 or sp==4 or sp==7) and flag(vm,CHAMP) and (var(vm,0x7F46)>0 or var(vm,0x7F47)>0 or var(vm,0x7F4D)>0) and C._mapId==S.mapId and O._mapId==S.mapId
 local game=F._game;local world=game and (game.overworld or game.world)
 if world and world.mapSetup then allowed=false end
 local a,b=Companion.sample(trail,{allowed=allowed,map=S.mapId,store=vm and vm.store,def=Map.currentDef and Map.currentDef(),now=now,x=P.cellX,y=P.cellY,legal=safe})
 if a then a.key=who==1 and 'leaf' or 'red' end
 if b then b.key='ranch_'..tostring(sp+2) end
 return a,b
end
local update=F.update
F.update=function(...)local r=update(...);local ok,err=pcall(tick);if not ok then cleanup();removeStage();failed=true;mod.log:warn('Sevii Chronicles update: %s',tostring(err)) end;return r end
local halt=Vm.halt
Vm.halt=function(self,...)local own=active and active.vm==self;local r=halt(self,...);if own then cleanup() end;return r end
if F.stop then local stop=F.stop;F.stop=function(...)cleanup();removeStage();lastVm,lastStore,lastMap=nil,nil,nil;return stop(...) end end
mod.log:info('FRLG Sevii Chronicles: ordered, talk-activated meetings and singles; Oak Eon Ticket and Fuji Old Sea Map quest reward installed')
return {mapKey=mapKey,choose=choose,cast=cast,plan=plan,events=events,tick=tick,matchBattle=matchBattle,opponent=opponent,party=party,rewardScene=rewardScene,eligible=eligible,sequence=sequence,Tickets=Tickets}
