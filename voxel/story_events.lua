-- Visual observers only. No native script rows, flags, actors or callbacks are written.
local use=...
local Engine=use('engine')
local M={}
local owner,map,kind,start,phase,wasHelped
local current={}
local actorStart,recoverAt,anchor
local legendary={
  articuno={id=144,key="pokemon_articuno",color={.48,.82,1}},
  zapdos={id=145,key="pokemon_zapdos",color={1,.83,.22}},
  moltres={id=146,key="pokemon_moltres",color={1,.39,.12}},
  mewtwo={id=150,key="pokemon_mewtwo",color={.78,.46,1}},
  lugia={id=249,key="ranch_249",color={.55,.83,1}},
  hooh={id=250,key="ranch_250",color={1,.70,.30}},
  deoxys={id=386,key="ranch_386",color={1,.30,.48}}
}
local zones={SEAFOAMISLANDSB4F="articuno",SEAFOAMB4F="articuno",POWERPLANT="zapdos",MTEMBERSUMMIT="moltres",CERULEANCAVEB1F="mewtwo",NAVELROCKSUMMIT="hooh",NAVELROCKBASE="lugia",BIRTHISLANDEXTERIOR="deoxys"}
local function clean(x) return tostring(x or ''):upper():gsub('[^A-Z0-9]',''):gsub('^MAP','') end
local function time() return love.timer.getTime() end
local function mapKind(id,def)
  for _,v in pairs({id,def and def.name,def and def.mapName}) do
    local k=clean(v)
    if k=='DOTTEDHOLESAPPHIREROOM' or k=='SIXISLANDDOTTEDHOLESAPPHIREROOM' then return 'gideon' end
    if k=='SSANNECAPTAINSOFFICE' or k=='SSANNECAPTAINSROOM' then return 'captain' end
    if zones[k] then return zones[k] end
    if k=='BILLSCOTTAGE'  or k=='ROUTE25SEACOTTAGE' or k=='BILLSHOUSE' then return 'bill' end
    if k=='ROUTE12' or k=='ROUTE16' then return 'snorlax' end
    if k=='POKEMONTOWER6F' then return 'ghost' end
    if k:match('^POKEMONTOWER[1-7]F$') then return 'tower' end
  end
  local g,n=tostring(id):match('^(%d+)[:/,](%d+)$');g,n=tonumber(g),tonumber(n)
  local p=tonumber(id)
  local function is(a,b) return g==a and n==b or p and (p==a*256+b or p==b*256+a) end
  if is(1,120) then return 'gideon' end
  if is(1,11) then return 'captain' end
  if is(1,87) then return 'articuno' end
  if is(1,95) then return 'zapdos' end
  if is(1,101) then return 'moltres' end
  if is(1,74) then return 'mewtwo' end
  if is(2,37) then return 'hooh' end
  if is(2,38) then return 'lugia' end
  if is(2,56) then return 'deoxys' end
  if is(30,0) then return 'bill' end
  if is(3,30) or is(3,34) then return 'snorlax' end
  if is(1,93) then return 'ghost' end
  for i=88,94 do if is(1,i) then return 'tower' end end
end
M.mapKind=mapKind
local function ctx()
  local sp=Engine.get('src.core.game3.scripting.space')
  local mp=Engine.get('src.core.game3.map')
  return sp and sp.vm,sp and sp.mapId or mp and mp.current,mp and mp.currentDef and mp.currentDef()
end
local function flag(vm,id)
  local f=Engine.get('src.core.game3.scripting.flags')
  if vm and vm.store and f and f.getFlag then local ok,v=pcall(f.getFlag,vm.store,vm.ctx,id);if ok then return v==true or v==1 end end
end
local function variable(vm,id)
  local f=Engine.get('src.core.game3.scripting.flags')
  if vm and vm.store and f and f.getVar then local ok,v=pcall(f.getVar,vm.store,vm.ctx,id);if ok then return tonumber(v) end end
end
local function running(vm) return vm and vm.isRunning and vm:isRunning() end
local function sync(vm,id,k)
  local store=vm and vm.store
  if owner~=store or map~=id or kind~=k then
    owner,map,kind=store,id,k;start,phase=nil,nil;wasHelped=nil;current={};actorStart,recoverAt,anchor=nil,nil,nil
  end
end
local function rowsHave(rows,op)
  for _,r in ipairs(rows or {}) do if r.op==op then return true end end
  return false
end
local function rowValue(r,...) for i=1,select('#',...) do local v=r[select(i,...)];if v~=nil then return tonumber(v) end end end
local function hasSet(rows,op,a,b)
  for _,r in ipairs(rows or {}) do if r.op==op and rowValue(r,'var','varId','flag','flagId',1)==a and (b==nil or rowValue(r,'value',2)==b) then return true end end
  return false
end
function M.classify(k,rows,zone)
  local key=clean(k)
  if zone=='gideon' and (key:match('DOTTEDHOLESAPPHIREROOMEVENTSCRIPTSAPPHIRE$') or (rowsHave(rows,'addobject') and rowsHave(rows,'removeobject') and rowsHave(rows,'setobjectxyperm'))) then return 'theft' end
  if zone=='captain' and (key=='SSANNECAPTAINSOFFICEEVENTSCRIPTCAPTAIN' or key=='SSANNECAPTAINSROOMEVENTSCRIPTCAPTAIN' or (rowsHave(rows,'playfanfare') and rowsHave(rows,'waitfanfare') and hasSet(rows,'setflag',0x237))) then return 'heal' end
  local spec=legendary[zone]
  if spec then
    if key:match('EVENTSCRIPT'..zone:upper()..'$') then return 'legend' end
    local cry,mon=false,false
    for _,r in ipairs(rows or {}) do
      local n=rowValue(r,'species','speciesId','mon',1)
      -- ROM species index for Deoxys can differ from National Dex.
      local match=n==spec.id or (zone=='deoxys' and n==410)
      if match and r.op=='playmoncry' then cry=true end
      if match and (r.op=='setwildbattle' or r.op=='seteventmon') then mon=true end
    end
    if cry and mon then return 'legend' end
  end
  if zone=='snorlax' and (key=='EVENTSCRIPTAWAKENSNORLAX' or (rowsHave(rows,'playfanfare') and rowsHave(rows,'waitfanfare') and rowsHave(rows,'return') and not rowsHave(rows,'giveitem'))) then return 'wake' end
  if zone=='ghost' then
    if key=='POKEMONTOWER6FEVENTSCRIPTDEFEATEDMAROWAKGHOST' or (hasSet(rows,'setvar',0x4059,1) and rowsHave(rows,'playmoncry')) then return 'spirit' end
    if key=='POKEMONTOWER6FEVENTSCRIPTMAROWAKGHOST' then return 'ghost' end
    for _,r in ipairs(rows or {}) do if r.op=='setwildbattle' and rowValue(r,'species','speciesId',1)==105 and rowsHave(rows,'special') and rowsHave(rows,'waitstate') then return 'ghost' end end
  end
end
function M.install()
  local V=Engine.get('src.core.game3.scripting.vm')
  if not V or type(V.setPc)~='function' or M.installed then return end
  local original=V.setPc
  V.setPc=function(self,k,index,...)
    pcall(function()
      local vm,id,def=ctx();if self~=vm then return end
      local zone=mapKind(id,def);sync(vm,id,zone)
      if not zone or (index or 1)~=1 then return end
      local rows=self.scripts and self.scripts[k]
      local c=M.classify(k,rows,zone)
      -- In ROM-derived VMs, script keys may be addresses, not labels.
      local sp=Engine.get('src.core.game3.scripting.space')
      if not c and sp and sp.scriptKey then
        local labels={gideon='SixIsland_DottedHole_SapphireRoom_EventScript_Sapphire',captain='SSAnne_CaptainsOffice_EventScript_Captain',articuno='SeafoamIslands_B4F_EventScript_Articuno',zapdos='PowerPlant_EventScript_Zapdos',moltres='MtEmber_Summit_EventScript_Moltres',mewtwo='CeruleanCave_B1F_EventScript_Mewtwo',hooh='NavelRock_Summit_EventScript_HoOh',lugia='NavelRock_Base_EventScript_Lugia',deoxys='BirthIsland_Exterior_EventScript_Deoxys'}
        if labels[zone] then local ok,resolved=pcall(sp.scriptKey,labels[zone]);if ok and resolved==k then c=M.classify(labels[zone],rows,zone) end end
      end
      -- Object script identity is authoritative for the interactable actor.
      if not c and (zone=='captain' or zone=='gideon' or legendary[zone]) and def then
        local events=def.objectEvents or def.objects or def.object_events
        for _,obj in pairs(type(events)=='table' and events or {}) do
          local lid=tonumber(obj.localId or obj.index)
          local gfx=tonumber(obj.graphicsId or obj.gfxId or obj.graphics_id)
          if obj.scriptKey==k and ((zone=='captain' and lid==1) or (zone=='gideon' and lid==1) or (zone=='articuno' and gfx==138) or (zone=='zapdos' and gfx==136) or (zone=='moltres' and gfx==137) or (zone=='mewtwo' and gfx==139) or (zone=='lugia' and gfx==144) or (zone=='hooh' and gfx==145)) then
            c=zone=='captain' and 'heal' or zone=='gideon' and 'theft' or 'legend';break
          end
        end
      end
      if c=='theft' or c=='legend' or (c=='heal' and not flag(vm,0x237)) then
        phase,start=c,time();actorStart,recoverAt,anchor=nil,nil,nil
      elseif c=='wake' and flag(vm,0x23D) then
        -- Reject unrelated fanfares unless the selected native object is Snorlax.
        local O=Engine.get('src.core.game3.objects');local lid=variable(vm,0x800F)
        local o=O and O.find and lid and O.find(lid)
        local gfx=o and tonumber(o.graphicsId or o.gfxId or o.resolvedGraphicsId)
        if clean(k)=='EVENTSCRIPTAWAKENSNORLAX' or gfx==109 then phase,start='wake',time() end
      elseif (c=='ghost' or c=='spirit') and variable(vm,0x4059)==0 then phase,start=c,time() end
    end)
    return original(self,k,index,...)
  end
  M.installed=true
end
local function smooth(t) t=math.max(0,math.min(1,t));return t*t*(3-2*t) end
function M.sample(name,t)
  local vm,id,def=ctx();local k=mapKind(name) or mapKind(id,def);sync(vm,id,k)
  if not vm or not vm.store then current={};return current end
  if k=='bill' then
    local helped=flag(vm,0x233);local hidden=flag(vm,0x033)
    if wasHelped==false and helped and hidden and running(vm) then phase,start='transform',t end
    wasHelped=helped
    if phase=='transform' and (not running(vm) or t-start>35) then phase,start=nil,nil end
  elseif phase and not running(vm) then phase,start=nil,nil;actorStart,recoverAt,anchor=nil,nil,nil end
  if k=='captain' and flag(vm,0x237) and not recoverAt then recoverAt=t end
  local B=Engine.get('src.core.game3.battle')
  if phase=='legend' and B and B.isActive and B.isActive() then phase,start=nil,nil;anchor=nil end
  if k=='ghost' and variable(vm,0x4059)==1 then phase,start=nil,nil end
  if anchor and actorStart then
    local age=math.max(0,t-actorStart)
    if age>(anchor.kind=='dust' and .95 or 2.2) then anchor=nil else anchor.t=age end
  end
  local dt=start and math.max(0,t-start) or 0
  current={kind=k,phase=phase,t=dt,now=t,
    anchor=anchor, captainSick=k=="captain" and not flag(vm,0x237),
    awake=k=='snorlax' and phase=='wake' and smooth((dt-.3)/1.45) or 0}
  return current
end
function M.current() return current end
-- A restrained temporary framing change: retain the collision-safe eye,
-- only rotate its look target. No persistent camera settings are touched.
function M.camera(s,cam,Camera)
  local a=s and s.anchor
  if not a or s.phase~='legend' or not cam.placed or not cam.lookAt or not cam.eye then return cam end
  if a.t>=2.2 then return cam end
  local e=.45*smooth(a.t/.45)*(1-smooth((a.t-1.35)/.85))
  local function bound(n,m) return math.max(-m,math.min(m,n)) end
  local target={cam.lookAt[1]+e*bound(a.x-cam.lookAt[1],28),cam.lookAt[2]+e*bound(a.y-cam.lookAt[2],28),cam.lookAt[3]+e*bound(a.z+12-cam.lookAt[3],18)}
  local copy={};for k,v in pairs(cam) do copy[k]=v end
  copy.lookAt=target
  return Camera.solve(copy)
end
-- Only already visible native actors are animated. No extra NPCs, no flags,
-- no movement writes. Called after the normal model resolver and before draw.
function M.actor(o,eo,cell,groundAt,t)
  local vm,id,def=ctx();local k=mapKind(id,def)
  if not k or not vm or not o or not eo then return end
  sync(vm,id,k)
  local now=t or time();local unit=cell or 16
  if k=='captain' and o.key=='captain' then
    local healed=flag(vm,0x237)
    if phase=='heal' and tostring(eo.facing or ''):lower()~='up' and now-(start or now)>.5 then recoverAt=recoverAt or now end
    if healed then recoverAt=recoverAt or now end
    local lean=recoverAt and (1-smooth((now-recoverAt)/.65)) or 1
    if healed and not phase then lean=0 end
    if lean>.001 then o.sleepTilt=-.28*lean+.035*lean*math.sin(now*3.6);o.sleepBreath=.018*lean*math.sin(now*3.6) end
    return
  end
  if phase~='theft' and phase~='legend' then return end
  if not running(vm) then return end
  local spec=legendary[k]
  local thief=k=='gideon' and o.key=='scientist_m' and tonumber(eo.localId or (eo.def and (eo.def.localId or eo.def.index)) or eo.index)==2
  local target=spec and (o.key==spec.key or o.key=='ranch_'..spec.id)
  if not thief and not target then return end
  actorStart=actorStart or now
  local dt=math.max(0,now-actorStart)
  local floor=o.z or 0
  if type(groundAt)=='function' then local ok,v=pcall(groundAt,o.x,o.y);if ok and type(v)=='number' then floor=v end end
  if thief then
    local f=math.min(1,dt/.65)
    o.z=math.max(o.z,floor+unit*2.0*(1-f*f))
    if dt<.95 then anchor={x=o.x,y=o.y,z=floor,t=dt,kind='dust',color={.75,.66,.51}} else anchor=nil end
  elseif target then
    local e=math.sin(math.pi*math.min(1,dt/1.35))
    if k=='articuno' or k=='zapdos' or k=='moltres' or k=='lugia' or k=='hooh' then
      o.z=o.z+unit*.32*e
      o.scale=(o.scale or 1)*(1+.055*e)
    else
      o.scale=(o.scale or 1)*(1+.04*e)
    end
    anchor={x=o.x,y=o.y,z=floor,t=dt,kind=k,color=spec.color}
  end
end

-- Build chamber light from a reusable puff texture. Each position is the
-- actual native teleporter doorway; no extra collision or permanent props.
function M.particles(s,cam)
  local v,i={},{}
  if not s then return v,i end
  local a=s.anchor
  if not a and (s.kind~='bill' or s.phase~='transform') then return v,i end
  local function puff(x,y,z,r,alpha,col)
    col=col or {.35,.88,1};local cr,cg,cb=col[1],col[2],col[3]
    local hx,hy=cam.xa[1]*r,cam.xa[2]*r
    local ux,uy,uz=cam.ya[1]*r,cam.ya[2]*r,cam.ya[3]*r
    local n=#v
    v[n+1]={x-hx-ux,y-hy-uy,z-uz,0,16,0,0,cr,cg,cb,alpha}
    v[n+2]={x+hx-ux,y+hy-uy,z-uz,16,16,0,0,cr,cg,cb,alpha}
    v[n+3]={x+hx+ux,y+hy+uy,z+uz,16,0,0,0,cr,cg,cb,alpha}
    v[n+4]={x-hx+ux,y-hy+uy,z+uz,0,0,0,0,cr,cg,cb,alpha}
    for _,j in ipairs({1,2,3,1,3,4}) do i[#i+1]=n+j end
  end
  if a then
    if a.kind=='dust' then
      if a.t<.5 or a.t>.95 then return v,i end
      local f=(a.t-.5)/.45
      for n=0,7 do local ang=n*math.pi/4;local r=3+f*9
        puff(a.x+math.cos(ang)*r,a.y+math.sin(ang)*r,a.z+2+f*3,2+f*2,.25*(1-f),a.color) end
    elseif a.t<2.2 then
      local e=math.sin(math.pi*math.min(1,a.t/2.2))
      for n=0,7 do local ang=n*math.pi/4+a.t*2;local r=7+a.t*4
        puff(a.x+math.cos(ang)*r,a.y+math.sin(ang)*r,a.z+3+((n*3+a.t*11)%18),2.2,e*.40,a.color) end
    end
    return v,i
  end
  local e=math.min(1,s.t/.5)
  for _,x in ipairs({56,168}) do
    for n=0,6 do local a=s.t*5+n*math.pi*2/7;local h=3+((s.t*17+n*4)%25)
      puff(x+math.cos(a)*5,58+math.sin(a)*3,h,3.2,e*(.15+.15*math.sin(a)^2)) end
    puff(x,58,12,9,e*(.22+.12*math.sin(s.t*7)))
  end
  return v,i
end
return M
