-- FireRed / LeafGreen GLB-derived 3D characters for Diorama 1.33.16 / Test37 / Test40.
-- This module changes only visible actors, never game3 EventObjects or scripting.
-- Original RBY v15 geometry, textures and authored skeletal animation metadata
-- are bundled locally in npc_assets. Matched character sprites are masked
-- independently of 3D draw range, preventing 2D fallback/pop-in.
local Scene = nil
local NPC = {}
local mod, catalog, animator, assetIndex
local enabled, failure = true, nil
local assets, instances, visible, activeMap = {}, {}, {}, nil
local disabledAssets = {}
local lastAudit = {}
local lastWarning = {}
local Seated = nil
local Ranch = nil
local TrainerIdentity = nil
local FreeHeading = nil -- visual-only 360-degree player heading from Test40 movement
local RunState = nil -- read-only visual sprint detection for Test40 free walking
local GaitClock = nil -- independent NPC locomotion animation clock
-- The animation is frozen at the seated hold frame; never loops through
-- rising from a chair (unlike general idle animation sampling).
local sitClips = {}
local lastPlayerGroundZ = 0
local hasLastPlayerGroundZ = false
local lastPlayerAvatarChoice = nil
-- Track a misidentified playable-avatar event through the whole map visit,
-- not only while it is within 5px of the player at a warp arrival.
local suppressedHeroObjects = setmetatable({}, {__mode='k'})

-- Gen3 fly effects are not the ordinary overworld sprite. The native
-- field_effects module maintains fly_out/fly_in and a live bird object.
-- Read its state; never advance or overwrite the game animation timeline.
local FlyVisual
local flyState={}
local flyFrames={}
local function nativeFly(Engine)
  local FE=Engine and Engine.get('src.core.game3.field_effects')
  return FlyVisual and FlyVisual.effect(FE) or nil
end
local function sitHoldTime(key)
  if sitClips[key] ~= nil then return sitClips[key] or nil end
  -- Hold a real GLB Sit clip near its middle, never loop back into the
  -- standing beginning. Original assets include both 1s and 2.1s clips.
  local content=mod and mod:read('assets/runtime/'..tostring(key)..'.lua')
  local duration=content and tonumber(content:match('name="Sit",duration=([%d%.]+)'))
  local hold=duration and duration>0 and math.min(duration*0.5,duration-0.02) or false
  sitClips[key]=hold
  return hold or nil
end
local function hasSitClip(key) return sitHoldTime(key)~=nil end

local function warnOnce(key, message)
  if lastWarning[key] then return end
  lastWarning[key] = true
  if mod and mod.log and mod.log.warn then mod.log:warn('FireRed NPC3D: %s', message) end
end

local function localModule(path, ...)
  local source, err = mod:read(path)
  if not source then return nil end
  local loadFn = loadstring or load
  local chunk, e = loadFn(source, '@' .. path)
  if not chunk then warnOnce(path, tostring(e)); return nil end
  local ok, result = pcall(chunk, ...)
  if not ok then warnOnce(path, tostring(result)); return nil end
  return result
end

-- Real FireRed graphics IDs; the original engine resolves an EventObject's
-- numeric graphicsId and sprite from the cartridge, not from a Gen1 map key.
-- Unknown/unsafe IDs deliberately remain native sprites, not guessed actors.
-- Official FireRed/LeafGreen OBJ_EVENT_GFX IDs (0..151).
-- Missing identities remain original 2D sprites; no wrong-class reassignment.
local byGfx = {
  [0]='red',
  [1]='red_cycling',
  [2]='red_surf',
  [3]='red',
  [4]='red_fishing',
  [5]='red',
  [6]='red_cycling',
  [7]='leaf',
  [8]='leaf_cycling',
  [9]='leaf_surf',
  [10]='leaf',
  [11]='leaf_fishing',
  [12]='leaf',
  [13]='leaf_cycling',
  [14]='brendan', -- Uploaded Brendan GLB; original NPC animation rig
  [15]='may', -- Uploaded May GLB; original NPC animation rig
  [16]='little_boy_new',
  [17]='little_girl_new',
  [18]='youngster',
  [19]='boy',
  [20]='bug_catcher',
  [21]='boy',
  [22]='lass',
  [24]='lass',
  [23]='middle_age_woman_new',
  [25]='gentleman',
  [26]='biker',
  [27]='fat_guy',
  [28]='middle_age_woman_new',
  [29]='beauty',
  [30]='old_man',
  [31]='middle_age_woman_new',
  [32]='old_man',
  [33]='old_guy2',
  [34]='old_man',
  [35]='old_woman',
  [36]='swimmer_submerged_m',
  [37]='swimmer_f',
  [38]='swimmer_m',
  [39]='jr_trainer_m',
  [40]='jr_trainer_f',
  [41]='cooltrainer_m',
  [42]='cooltrainer_f',
  [43]='swimmer_submerged_m',
  [44]='swimmer_submerged_f',
  [45]='swimmer_m',
  [46]='swimmer_f',
  [47]='engineer',
  [48]='employee',
  [49]='rocket_grunt_m',
  [50]='rocket_grunt_f',
  [51]='gameboy',
  [52]='nerd',
  [53]='biker_cycling',
  [54]='karate_minion',
  [55]='scientist_m',
  [56]='hiker',
  [57]='fisherman',
  [58]='shaman',
  [59]='chef',
  [60]='male_guard',
  [61]='gentleman',
  [62]='sailor',
  [63]='captain',
  [64]='nurse_joy',
  [65]='lady_guard',
  [66]='lady_guard',
  [67]='male_guard',
  [68]='employee',
  [69]='employee',
  [70]='informan',
  [71]='oak',
  [72]='blue',
  [73]='bill',
  [74]='lance',
  [75]='agatha_compress_bottom_90_like_breathing',
  [76]='blue_sis',
  [77]='lorelei_compress_bottom_90_like_breathing',
  [78]='old_man',
  [79]='bruno',
  [80]='brock',
  [81]='misty',
  [82]='surge',
  [83]='erika',
  [84]='koga',
  [85]='sabrina',
  [86]='blaine',
  [87]='giovanni',
  [88]='red_mom',
  [89]='celio', -- Uploaded Celio GLB; original Bill animation rig
  [90]='informan',
  [91]='informan',
  [92]='pokeball',
  [109]='pokemon_snorlax',
  [110]='pokemon_spearow',
  [111]='pokemon_cubone',
  [112]='pokemon_poliwrath',
  [113]='pokemon_clefairy',
  [114]='pokemon_pidgeot',
  [115]='pokemon_jigglypuff',
  [116]='pokemon_pidgey',
  [117]='pokemon_chansey',
  [118]='pokemon_omanyte',
  [119]='pokemon_kangaskhan',
  [120]='pokemon_pikachu',
  [121]='pokemon_psyduck',
  [122]='pokemon_nidoran_f',
  [123]='pokemon_nidoran_m',
  [124]='pokemon_nidorino',
  [125]='pokemon_meowth',
  [126]='pokemon_seel',
  [127]='pokemon_voltorb',
  [128]='pokemon_slowpoke',
  [129]='pokemon_slowbro',
  [130]='pokemon_machop',
  [131]='pokemon_wigglytuff',
  [132]='pokemon_doduo',
  [133]='pokemon_fearow',
  [134]='pokemon_machoke',
  [135]='pokemon_lapras',
  [136]='pokemon_zapdos',
  [137]='pokemon_moltres',
  [138]='pokemon_articuno',
  [139]='pokemon_mewtwo',
  -- Missing decorative/event Pokemon use the optional FireRed Ranch bridge.
  -- ID 148/149/150 are all intentionally the NORMAL Ranch Deoxys model.
  [140]='ranch_151',  -- Mew
  [141]='ranch_244',  -- Entei
  [142]='ranch_245',  -- Suicune
  [143]='ranch_243',  -- Raikou
  [144]='ranch_249',  -- Lugia
  [145]='ranch_250',  -- Ho-Oh
  [146]='ranch_251',  -- Celebi
  [148]='ranch_386',  -- Deoxys Defense
  [149]='ranch_386',  -- Deoxys Attack
  [150]='ranch_386',  -- Deoxys Normal
  [147]='pokemon_kabuto',
}
-- v34: verified FRLG decorative Pokemon species IDs. When a bundled GLB
-- model/texture is missing or invalid at runtime, load that SPECIES from
-- the optional, user-imported RanchPack493 provider. No random substitute.
-- This table is intentionally keyed by the already-resolved model name;
-- GFX 140..146/148..150 remain Ranch-first in byGfx above.
local ranchSpeciesByModel={
  ['pokemon_articuno']=144,
  ['pokemon_chansey']=113,
  ['pokemon_clefairy']=35,
  ['pokemon_cubone']=104,
  ['pokemon_doduo']=84,
  ['pokemon_fearow']=22,
  ['pokemon_jigglypuff']=39,
  ['pokemon_kabuto']=140,
  ['pokemon_kangaskhan']=115,
  ['pokemon_lapras']=131,
  ['pokemon_machoke']=67,
  ['pokemon_machop']=66,
  ['pokemon_meowth']=52,
  ['pokemon_mewtwo']=150,
  ['pokemon_moltres']=146,
  ['pokemon_nidoran_f']=29,
  ['pokemon_nidoran_m']=32,
  ['pokemon_nidorino']=33,
  ['pokemon_omanyte']=138,
  ['pokemon_pidgeot']=18,
  ['pokemon_pidgey']=16,
  ['pokemon_pikachu']=25,
  ['pokemon_poliwrath']=62,
  ['pokemon_psyduck']=54,
  ['pokemon_seel']=86,
  ['pokemon_slowbro']=80,
  ['pokemon_slowpoke']=79,
  ['pokemon_snorlax']=143,
  ['pokemon_spearow']=21,
  ['pokemon_voltorb']=100,
  ['pokemon_wigglytuff']=40,
  ['pokemon_zapdos']=145,
}

-- FireRed uses a numeric object-event graphics namespace, not Gen1/Gen2
-- SPRITE_* names. Never guess from a sprite key or NPC's nearby sprite.
-- Dynamic graphics ID 240..255 is a script variable: keep native sprite
-- unless the engine has already exposed a resolved, verified graphics ID.
-- The *live* object graphics ID is authoritative. `resolvedGraphicsId`
-- can be stale after a script changes graphics (Old Man before/after the
-- catching tutorial). A cached alias must never override that live ID.
local function numericGfx(eo)
  local raw=eo.graphicsId or eo.graphics_id or eo.gfxId or eo.gfx_id
  local n=tonumber(raw)
  if n and n>=0 and n<152 then return n end
  local cached=tonumber(eo.resolvedGraphicsId or eo.resolvedGfxId)
  if cached and cached>=0 and cached<152 then return cached end
  return nil
end

-- Never let a mesh assigned by feet proximity claim the Town Map prop in
-- Daisy's house (GFX 93), or the Pokédex/sign/fossil/etc prop IDs. The
-- original ROM actor retains its own sprite; no GLB is assigned.
local inanimateGraphic={}
for i=93,108 do inanimateGraphic[i]=true end
inanimateGraphic[151]=true
local function worldFeet(eo,cell,footInset)
  return (tonumber(eo.px) or 0)+cell/2+(tonumber(eo.raiseX) or 0),
    (tonumber(eo.py) or 0)+cell-footInset+(tonumber(eo.raiseY) or 0)
end
local function protectedPropAt(a,objects,cell,footInset)
  for _,eo in ipairs(objects) do
    local gfx=numericGfx(eo)
    if inanimateGraphic[gfx] and not eo.hidden and not eo.invisible and eo.foreignMap==nil then
      local x,y=worldFeet(eo,cell,footInset)
      if math.abs((a.x or 1e8)-x)<=2.5 and math.abs((a.y or 1e8)-y)<=2.5 then
        return true
      end
    end
  end
  return false
end
-- Explicit civilian casting; native object identity and ROM terrain signature.
-- Render-only: never write graphicsId, movement, flags, scripts or EventObjects.
local outdoorCasting={
  {w=24,h=20,lid=1,gfx=23,x=3,y=10,model='lass',samples={{2,2,678},{2,7,686},{2,11,686},{2,16,686},{8,2,654},{8,7,673},{8,11,644},{8,16,662},{14,2,654},{14,7,672},{14,11,697},{14,16,647},{20,2,654},{20,7,662},{20,11,686},{20,16,662}}},
  {w=48,h=40,lid=5,gfx=31,x=20,y=12,model='lass',samples={{5,4,113},{5,14,178},{5,24,117},{5,34,114},{17,4,231},{17,14,31},{17,24,206},{17,34,228},{29,4,357},{29,14,8},{29,24,1},{29,34,228},{41,4,359},{41,14,9},{41,24,367},{41,34,1}}},
  {w=48,h=40,lid=1,gfx=23,x=22,y=11,model='lass',samples={{5,4,281},{5,14,299},{5,24,299},{5,34,467},{17,4,399},{17,14,299},{17,24,342},{17,34,460},{29,4,682},{29,14,42},{29,24,763},{29,34,272},{41,4,29},{41,14,244},{41,24,657},{41,34,281}}},
  {w=60,h=40,lid=5,gfx=28,x=18,y=22,model='beauty',samples={{7,4,731},{7,14,367},{7,24,374},{7,34,9},{22,4,730},{22,14,366},{22,24,358},{22,34,763},{36,4,30},{36,14,366},{36,24,358},{36,34,30},{51,4,31},{51,14,414},{51,24,359},{51,34,16}}},
  {w=108,h=20,lid=1,gfx=23,x=9,y=8,model='lass',samples={{13,2,75},{13,7,209},{13,11,217},{13,16,217},{40,2,117},{40,7,16},{40,11,16},{40,16,108},{66,2,9},{66,7,1},{66,11,212},{66,16,8},{93,2,220},{93,7,135},{93,11,220},{93,16,228}}},
}
local outdoorCastingCache=setmetatable({}, {__mode='k'})
local function outdoorCivilianModel(eo,gfx,Engine)
  if not eo or eo.runtime or eo._frlgBattleStageLand or not Engine then return nil end
  if gfx~=23 and gfx~=28 and gfx~=31 then return nil end
  local d=eo.def or {}
  if (tonumber(eo.trainerType or d.trainerType) or 0)~=0 or (tonumber(eo.trainerId or d.trainerId) or 0)>0 then return nil end
  local def=eo._npc3dMapDef
  if eo._npc3dNeighbor and not def then return nil end
  if not def then
    local M=Engine.get('src.core.game3.map')
    def=M and M.currentDef and M.currentDef()
  end
  local L=def and def.midLayout
  if not L or not L.midAt then return nil end
  local r=outdoorCastingCache[L]
  if r==nil then
    r=false
    local w,h=L.trueWidth or L.width,L.trueHeight or L.height
    for _,candidate in ipairs(outdoorCasting) do
      if candidate.w==w and candidate.h==h then
        local match=true
        for _,s in ipairs(candidate.samples) do
          if L:midAt(s[1],s[2])~=s[3] then match=false;break end
        end
        if match then r=candidate;break end
      end
    end
    outdoorCastingCache[L]=r
  end
  if not r or gfx~=r.gfx then return nil end
  -- Stable local ID survives wandering. If absent use original template coordinates.
  local lid=tonumber(eo.localId or d.localId)
  if lid then if lid~=r.lid then return nil end
  elseif type(d.x)=='number' and type(d.y)=='number' then
    if d.x~=r.x or d.y~=r.y then return nil end
  else
    -- The target graphics ID occurs exactly once in this verified native map.
    -- Reject ambiguous runtime-created actors above; do not use current position.
    if eo.def==nil then return nil end
  end
  return r.model
end

local function modelFor(eo,Engine)
  if not eo or eo.foreign or eo.foreignMap or eo.invisible or eo.hidden then return nil end
  local gfx=numericGfx(eo)
  local key=outdoorCivilianModel(eo,gfx,Engine) or (gfx and byGfx[gfx])
  if gfx==120 or gfx==115 then
    local M=Engine.get('src.core.game3.map');local d=M and M.currentDef and M.currentDef()
    local L=d and d.midLayout
    -- Exact Copycat bedroom fingerprint and native event coordinates.
    if L and (L.trueWidth or L.width)==12 and (L.trueHeight or L.height)==9 and L.midAt
       and L:midAt(1,0)==256 and L:midAt(4,0)==171 and L:midAt(7,1)==249 and L:midAt(3,2)==190 and L:midAt(10,2)==220 and L:midAt(6,5)==205 and L:midAt(11,7)==245 then
      local x=tonumber(eo.cellX) or (eo.px and math.floor(eo.px/16+.5))
      local y=tonumber(eo.cellY) or (eo.py and math.floor(eo.py/16+.5))
      if gfx==120 and x==4 and y==6 then return 'copycat_pikachu_doll_event' end
      if gfx==115 and x==7 and y==2 then return 'copycat_jigglypuff_doll_event' end
    end
  end
  if gfx==7 and eo.runtime==true and eo.owner=='frlg_3d_character_starter_select:third_green' then key='green' end
  if TrainerIdentity then key=TrainerIdentity.resolve(eo,gfx,key,Engine,assetIndex or {}) end
  if gfx==7 and eo.runtime==true and eo.owner=='frlg_3d_character_starter_select:third_leaf' then key='leaf' end
  if eo._frlgBattleStageLand then
    if key=='swimmer_submerged_m' then key='swimmer_m' elseif key=='swimmer_submerged_f' then key='swimmer_f' end
  end
  if key and key:match('^ranch_%d+$') then
    -- A mapped Ranch species stays MAPPED even if the optional provider or
    -- imported pack is unavailable. NPC.audit reports a missing ASSET instead
    -- of incorrectly treating this as an unmapped Pokemon identity.
    return key
  end
  if key and assetIndex and assetIndex[key] then return key end
  local species=key and ranchSpeciesByModel[key]
  return species and Ranch and Ranch.hasProvider() and ('ranch_'..species) or nil
end

local function u32(s, i)
  local a,b,c,d = s:byte(i,i+3)
  if not d then return nil end
  return a+b*256+c*65536+d*16777216
end
local function s32(s, i)
  local n=u32(s,i)
  return n and (n >= 2147483648 and n-4294967296 or n) or nil
end
local function u16(s, i)
  local a,b=s:byte(i,i+1)
  return b and a+b*256 or nil
end
local function meshSource(path)
  local b=mod:read(path)
  if not b or #b < 8 then return nil end
  local nv,ni=u32(b,1),u32(b,5)
  if not nv or not ni or nv < 1 or nv > 65000 or ni < 3 or ni > 150000
      or #b ~= 8+nv*24+ni*2 then return nil end
  local vertices,indices={},{}
  local off=9
  for i=1,nv do
    local v={}
    for j=1,6 do v[j]=s32(b,off+(j-1)*4)/1000000 end
    vertices[i]=v
    off=off+24
  end
  for i=1,ni do
    indices[i]=u16(b,off)
    off=off+2
    if not indices[i] or indices[i]<1 or indices[i]>nv then return nil end
  end
  return vertices,indices
end
-- Test52: animated smooth-surf mesh topology.  The binary stores a
-- one-level Loop-style subdivision as weights over the *original* GLB
-- vertices.  Evaluate the original rig first, then apply these weights.
-- This keeps Surf clips intact and avoids trying to skin newly inserted
-- vertices with fabricated bone weights.  Only the two player Surf rigs
-- use these prepared files; NPC and bike triangles are unchanged.
local function smoothSurfSource(key, originalCount)
  if key~='leaf_surf' and key~='red_surf' then return nil end
  local b=mod:read('assets/render/'..key..'_smooth46.bin')
  if not b or b:sub(1,4)~='S46S' then return nil end
  local nv,ni=u32(b,5),u32(b,9)
  if not nv or nv<originalCount or nv>32000 or not ni or ni<3 or ni>150000
     or ni%3~=0 then return nil end
  local out={}
  local off=13
  for i=1,nv do
    local n=b:byte(off)
    if not n or n<1 or n>64 then return nil end
    local uv=s32(b,off+1)
    local vv=s32(b,off+5)
    local light=s32(b,off+9)
    if not uv or not vv or not light then return nil end
    off=off+13
    local row={weights={},u=uv/1000000,v=vv/1000000,shade=light/1000000}
    local total=0
    for k=1,n do
      local source=u16(b,off)
      local weight=s32(b,off+2)
      if not source or source<1 or source>originalCount or not weight then return nil end
      row.weights[k]={source,weight/1000000}
      total=total+weight
      off=off+6
    end
    if total~=1000000 then return nil end
    out[i]=row
  end
  if #b~=off-1+2*ni then return nil end
  local ix={}
  for i=1,ni do
    local idx=u16(b,off)
    if not idx or idx<1 or idx>nv then return nil end
    ix[i]=idx
    off=off+2
  end
  return {vertices=out,indices=ix}
end

-- Use Gen1Recomp's documented, sandbox-safe mod asset loader.
-- Mod sandboxes intentionally reject love.filesystem, including a mere
-- property read.  v21/v22 tried love.filesystem.newFileData here; the
-- resulting exception escaped NPC.prepare and left every actor a sprite.
-- mod.assets:image resolves this mod's mounted ZIP path and caches textures.
local function texture(path)
  if not (mod and mod.assets and type(mod.assets.image)=='function') then
    warnOnce('texture_api','mod.assets:image unavailable; cannot load 3D NPC textures')
    return nil
  end
  local ok,img=pcall(mod.assets.image,mod.assets,path)
  if not ok or not img then
    warnOnce('texture:'..tostring(path),'Cannot load 3D NPC texture '..tostring(path)..': '..tostring(img))
    return nil
  end
  if type(img.setFilter)=='function' then pcall(img.setFilter,img,'nearest','nearest') end
  if type(img.setWrap)=='function' then pcall(img.setWrap,img,'clamp','clamp') end
  return img
end
-- v34: the existing Ranch provider owns the user's imported RPK2 asset pack.
-- It is optional; no WAD, model bytes or Pokemon identity is fabricated here.
-- Failed loads are memoized for this map, then retried after a Fly/warp.
local function ranchFallback(key,reason)
  local species=ranchSpeciesByModel[key]
  if not species then return nil end
  if not (Ranch and Ranch.hasProvider()) then
    warnOnce('ranch-provider',
      'Ranch fallback requires RANCH_FIRE_RED_MODELS plus imported RanchPack493.pack')
    return nil
  end
  local a=Ranch.assetFor('ranch_'..species)
  if a then
    warnOnce('ranch-used:'..key,
      'Using Ranch species #'..species..' for '..key..' ('..tostring(reason)..')')
    return a
  end
  warnOnce('ranch-unavailable:'..key,
    'Ranch species #'..species..' unavailable for '..key..'; 2D fallback remains disabled')
  return nil
end
local function assetFor(key)
  if assets[key] ~= nil then return assets[key] or nil end
  if disabledAssets[key] then return nil end
  -- Existing FireRed-only Ranch species (Mew, beasts, Lugia, etc.).
  if key and key:match('^ranch_%d+$') then
    local a=Ranch and Ranch.assetFor(key) or nil
    assets[key]=a or false
    if not a then warnOnce('missing:'..key,
      'Mapped Ranch model '..key..' not available; import RanchPack493.pack in RANCH_FIRE_RED_MODELS') end
    return a
  end
  local entry=assetIndex and assetIndex[key]
  if not entry then
    local a=ranchFallback(key,'no bundled model')
    assets[key]=a or false
    return a
  end
  local base,idx=meshSource('assets/render/'..entry.mesh)
  -- Avoid decoding a texture when its mesh already failed validation.
  local tex=base and texture('assets/textures/'..entry.tex) or nil
  if not base or not tex then
    local a=ranchFallback(key,'bundled model or texture failed')
    assets[key]=a or false
    if not a then warnOnce(key,
      'Missing or invalid model/texture for '..key..'; 2D character billboard stays hidden') end
    return a
  end
  -- Bounds are used only to rotate lying figures around their visual center
  -- and to ground-align the horizontal model, never to move the NPC event.
  local minY,maxY,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
  for _,v in ipairs(base) do
    minY=math.min(minY,v[2]);maxY=math.max(maxY,v[2])
    minZ=math.min(minZ,v[3]);maxZ=math.max(maxZ,v[3])
  end
  -- Bilinear filtering on the two smooth Surf mounts only; all other
  -- N64/palette character textures retain their original nearest filter.
  if (key=='leaf_surf' or key=='red_surf') and type(tex.setFilter)=='function' then
    pcall(tex.setFilter,tex,'linear','linear')
  end
  local result={base=base,indices=idx,tex=tex,key=key,anim=entry.anim,
    midHeight=(minY+maxY)*0.5, minHeight=minY, minDepth=minZ, maxDepth=maxZ}
  result.surfSmooth=smoothSurfSource(key,#base)
  if (key=='leaf_surf' or key=='red_surf') and not result.surfSmooth then
    warnOnce('smooth:'..key, 'Smooth Surf topology unavailable; using original model')
  end
  -- Test50: Playable bikes have TWO separate wheels. RED's exported
  -- rear/front wheel vertices overlap in the unused vertex portion, but
  -- their TRIANGLES reference disjoint segments. Test49 incorrectly
  -- mistook those segments for duplicates and removed the entire front
  -- wheel. Preserve the original face index map, and use each wheel's
  -- triangle-referenced coordinates to measure its own spinning axle.
  if (key=='red_cycling' and #base==4453)
      or (key=='leaf_cycling' and #base==3532) then
    local sections=(key=='red_cycling')
      and {{2226,3339},{3340,4453}}
      or {{2267,2884},{2885,3532}}
    local wheels={}
    for _,bounds in ipairs(sections) do
      local first,last=bounds[1],bounds[2]
      local used={}
      for k=1,#idx,3 do
        local i,j,l=idx[k],idx[k+1],idx[k+2]
        if i>=first and i<=last and j>=first and j<=last
            and l>=first and l<=last then
          used[i]=true;used[j]=true;used[l]=true
        end
      end
      local minY,maxY,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
      local count=0
      for i=first,last do
        if used[i] then
          local v=base[i]
          minY=math.min(minY,v[2]);maxY=math.max(maxY,v[2])
          minZ=math.min(minZ,v[3]);maxZ=math.max(maxZ,v[3])
          count=count+1
        end
      end
      if count>0 then
        wheels[#wheels+1]={first=first,last=last,
          pivotY=(minY+maxY)*0.5,pivotZ=(minZ+maxZ)*0.5,
          bottom=minY}
      end
    end
    if #wheels==2 then
      result.bikeWheels=wheels
      -- Only RED's original bike root is above ground; LEAF is already
      -- properly grounded. Use the actual visible tire bottoms.
      result.bikeGroundLift=(key=='red_cycling')
        and math.min(wheels[1].bottom,wheels[2].bottom) or 0
    end
  end
  assets[key]=result
  return result
end

local function clipFor(key,moving,running)
  local meta=catalog and catalog[key]
  if not meta then return nil end
  -- Test48: RED and LEAF bicycles use two distinct animations. Bike_Idle
  -- contains subtle torso breathing but NO animated wheel/pedal cycling.
  -- Their Bike_Ride clips are evaluated only while the player travels.
  if key=='red_cycling' then
    -- Sample Red's authored ride poses individually, rather than blending
    -- adjacent full-body morph snapshots into visible double images.
    return moving and 'Bike_Ride_Crisp' or 'Bike_Idle'
  elseif key=='leaf_cycling' then
    -- Like RED, LEAF's morph frames must be discrete. Blending them makes
    -- body/bicycle parts look duplicated even though only one GLB is drawn.
    return moving and 'Bike_Ride_Crisp' or 'Bike_Idle'
  end
  local groups={}
  if moving then
    if running then groups[1]=meta.run end
    groups[#groups+1]=meta.walk
  end
  groups[#groups+1]=meta.idle
  for _,rows in ipairs(groups) do
    if type(rows)=='table' and #rows>0 then
      -- First prefer the approved smooth Run/Walk and calm breathing clips.
      local needle = moving and (running and 'Run' or 'Walk') or 'Breathing'
      for _,v in ipairs(rows) do if v.name==needle then return v.name end end
      if not moving then
        for _,v in ipairs(rows) do
          local name=v.name or ''
          if name:find('Idle_11',1,true) or name:find('Idle_7',1,true)
              or name:find('Idle_02',1,true) then return name end
        end
        for _,v in ipairs(rows) do
          if not (v.name or ''):find('Idle_03',1,true) then return v.name end
        end
      end
      return rows[1].name
    end
  end
  return nil
end

function NPC.init(m, scene)
  mod=m
  Scene=scene
  assetIndex=localModule('assets/model_index.lua') or {}
  catalog=localModule('assets/animation_catalog.lua') or {}
  Seated=localModule('renderers/voxel_diorama_gen3/seating.lua')
  FreeHeading=localModule('renderers/voxel_diorama_gen3/free_heading.lua')
  RunState=localModule('renderers/voxel_diorama_gen3/run_state.lua')
  GaitClock=localModule('renderers/voxel_diorama_gen3/npc_gait_clock.lua')
  FlyVisual=localModule('renderers/voxel_diorama_gen3/fly_visual.lua')
  Ranch=localModule('renderers/voxel_diorama_gen3/ranch_missing.lua',m,scene)
  TrainerIdentity=localModule('renderers/voxel_diorama_gen3/trainer_identity.lua')
  animator=localModule('assets/runtime/animation_engine.lua',m,localModule)
  if not animator or not animator.hasRuntime then
    warnOnce('anim','Original GLB skeletal evaluator unavailable; static models remain supported')
    animator=nil
  end
  if not (love and love.graphics and love.graphics.newMesh) then
    enabled=false
    warnOnce('gpu','No Love2D dynamic mesh support; native sprites retained')
  end
end

function NPC.enabled() return enabled and not NPC.failed end

local function clearMap()
  if FreeHeading then FreeHeading.reset() end -- no stale heading after Fly/warp
  -- Map-scoped GPU meshes belong to us and may be released on warp.
  -- GLB texture images do NOT: mod.assets:image caches the same Image object
  -- process-wide in Loader.imageCache.  Releasing one here poisons the cache:
  -- the next map reuses an already-released texture and NPC.draw disables
  -- that character globally, so Fly away -> Fly back leaves native sprites.
  for _,i in pairs(instances) do
    if i.mesh and i.mesh.release then pcall(i.mesh.release,i.mesh) end
    if Ranch and i.parts then Ranch.releaseCache(i) end
  end
  instances={}
  if GaitClock then GaitClock.reset() end
  visible={}
  flyState={}
  lastAudit={}
  lastPlayerGroundZ=0
  hasLastPlayerGroundZ=false
  suppressedHeroObjects=setmetatable({}, {__mode='k'})
  -- Static GLB meshes and shared texture Images are reusable across maps.
  -- Only Ranch's independently owned rigs and failed lookup sentinels reset.
  for k,a in pairs(assets) do
    if a and a.ranch and Ranch then
      Ranch.release(a)
      assets[k]=nil
    elseif a==false then
      assets[k]=nil
    end
  end
  -- A transient GPU failure on one map must not blacklist an asset forever.
  disabledAssets={}
  if animator and animator.releaseMapModels then pcall(animator.releaseMapModels) end
end

function NPC.invalidateMap()
  if TrainerIdentity then TrainerIdentity.reset() end
  -- Called on actual FireRed warp/reload events as well as map-id changes.
  -- It does not touch any event object, player movement, or renderer state.
  clearMap()
  activeMap=nil
end

-- FireRed's field_view captures actors from ALL connected maps, not only
-- Objects.forDraw() on the current map. It draws both live Ghosts pools and
-- fallback template sprites from Space.bundle when a pool is not loaded.
-- v31 knew only the current map, so the distant actors in connected routes
-- had no EventObject match and their native billboards remained visible.
-- Mirror the same connected-map actor positions *read-only* for matching.
-- Do not edit engine lists or objects, and limit work to captured actors.
local function appendConnectedMapObjects(all,shown,Engine,cell,currentMapId)
  local Map=Engine.get('src.core.game3.map')
  if not Map or type(Map.world)~='table' then return 0 end
  local Ghosts=Engine.get('src.core.game3.ghosts')
  local Space=Engine.get('src.core.game3.scripting.space')
  local currentDef=type(Map.currentDef)=='function' and Map.currentDef() or nil
  local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
  for _,a in ipairs(shown or {}) do
    if type(a.x)=='number' and type(a.y)=='number' then
      if a.x<minX then minX=a.x end
      if a.x>maxX then maxX=a.x end
      if a.y<minY then minY=a.y end
      if a.y>maxY then maxY=a.y end
    end
  end
  if maxX==-math.huge then return 0 end
  local count=0
  local function add(src,x,y,gfx,entry,lid)
    if type(x)~='number' or type(y)~='number' then return end
    -- Same world-feet convention as field_view: actor px/py + 8/12.
    local fx=x+cell/2+(tonumber(src.raiseX) or 0)
    local fy=y+cell-4+(tonumber(src.raiseY) or 0)
    if fx<minX-12 or fx>maxX+12 or fy<minY-12 or fy>maxY+12 then return end
    local o={}
    for k,v in pairs(src) do o[k]=v end
    o.px,o.py=x,y
    o.graphicsId=gfx
    -- A neighboring map is not a foreign/custom avatar. Keep its identity
    -- for model selection but never mutate the source object or template.
    o.foreign=nil
    o.foreignMap=nil
    o._npc3dNeighbor=true
    o._npc3dMapId=entry.id
    o._npc3dMapDef=entry.def
    o._npc3dId='connected:'..tostring(entry.id)..':'..tostring(lid)
    all[#all+1]=o
    count=count+1
  end
  for _,entry in ipairs(Map.world) do
    if entry.id~=nil and tostring(entry.id)~=tostring(currentMapId)
        and entry.def~=currentDef then
      local offX=(tonumber(entry.ox) or 0)*cell
      local offY=(tonumber(entry.oy) or 0)*cell
      local live=nil
      if Ghosts and type(Ghosts.forDraw)=='function' then
        local ok,result=pcall(Ghosts.forDraw,entry.id)
        if ok and type(result)=='table' then live=result end
      end
      if live then
        -- Mirrors field_view.collectNeighborActors live Ghosts branch.
        for _,eo in ipairs(live) do
          if type(eo)=='table' and not eo.hidden and not eo.invisible
              and eo.visible~=false and not eo.foreign then
            local x=(tonumber(eo.px) or (tonumber(eo.cellX) or 0)*cell)+offX
            local y=(tonumber(eo.py) or (tonumber(eo.cellY) or 0)*cell)+offY
            local gid=numericGfx(eo)
            if gid then add(eo,x,y,gid,entry,eo.localId or eo.index) end
          end
        end
      else
        -- Mirrors field_view's fallback when no Ghosts pool exists yet.
        local ev=Space and Space.bundle and Space.bundle.events
          and Space.bundle.events[entry.id]
        local defs=ev and (ev.objects or ev.objectEvents)
        if type(defs)~='table' then defs=entry.def and entry.def.objects end
        local state=nil
        if Space and type(Space.neighborObjectState)=='function' then
          local ok,result=pcall(Space.neighborObjectState,entry.id)
          if ok then state=result end
        end
        local perm=state and state.perm or {}
        local bounds=entry.def and entry.def.midLayout
        for i,obj in ipairs(type(defs)=='table' and defs or {}) do
          if type(obj)=='table' and tonumber(obj.movementType)~=0x4C then
            local lid=tonumber(obj.localId or obj.index) or i
            local p=perm[lid]
            local cx=tonumber(p and p.x or obj.x) or 0
            local cy=tonumber(p and p.y or obj.y) or 0
            local out=bounds and (cx< -16 or cy< -16
              or cx>=bounds.width+16 or cy>=bounds.height+16)
            local visible=true
            if Space and type(Space.objectVisible)=='function' then
              local ok,result=pcall(Space.objectVisible,obj)
              if ok then visible=result~=false end
            end
            if not out and visible then
              local gid=tonumber(obj.graphicsId or obj.graphics)
              if Space and type(Space.resolveObjectGraphicsId)=='function' then
                local ok,result=pcall(Space.resolveObjectGraphicsId,obj,state)
                if ok then gid=tonumber(result) end
              end
              -- Unresolved dynamic graphics IDs must not be guessed.
              if gid and gid>=0 and gid<152 then
                local x=offX+cx*cell
                local y=offY+cy*cell
                local record={def=obj,graphicsId=gid,localId=lid,
                  facing=obj.facing,visible=true,hidden=false}
                add(record,x,y,gid,entry,lid)
              end
            end
          end
        end
      end
    end
  end
  return count
end

-- v37: The Game3 Player controller has no gender field in Gen1Recomp 0.4.8.
-- The save's choice lives in Runtime.session.gender (0 boy / 1 girl),
-- exactly as used by field_view.playerSpriteName and OwSprites.playerGraphicsId.
-- Reading Player.gender silently returned nil in v36, selecting Red always.
local function readGender(value)
  if value == nil then return nil end
  if type(value)=='boolean' then return value end
  if type(value)=='number' then
    if value==1 then return true end
    if value==0 then return false end
  end
  if type(value)=='string' then
    local v=value:lower()
    if v=='female' or v=='f' or v=='girl' or v=='1' then return true end
    if v=='male' or v=='m' or v=='boy' or v=='0' then return false end
  end
  return nil
end

-- Pure read-only selector. Do not alter the session, save, avatar sprites,
-- gameplay movement, or the ROM's gender selection.
function NPC.playerAvatarChoice(Engine,Player)
  local Runtime=Engine and Engine.get and Engine.get('src.core.game3.runtime')
  local game=Runtime and Runtime._game
  local session=nil
  if Runtime then
    if type(Runtime.getSession)=='function' then
      local ok,v=pcall(Runtime.getSession)
      if ok and type(v)=='table' then session=v end
    end
    if not session and type(Runtime.session)=='table' then session=Runtime.session end
  end
  local sex=readGender(session and session.gender)
  if sex~=nil then return sex,'runtime.session' end
  sex=readGender(game and game.session and game.session.gender)
  if sex~=nil then return sex,'game.session' end
  local save=game and game.save
  if save then
    sex=readGender(save.gender)
    if sex==nil and type(save.player)=='table' then
      sex=readGender(save.player.gender)
    end
    if sex~=nil then return sex,'game.save' end
  end
  -- If session access is unavailable, ask the same native avatar selector
  -- that Game3 uses to draw its player billboard. 7..13 are Leaf's GFX.
  local Ow=Engine and Engine.get and Engine.get('src.core.game3.ow_sprites')
  if Ow and (game or session) and type(Ow.playerGraphicsId)=='function' then
    local ok,gfx=pcall(Ow.playerGraphicsId,game or {session=session},Player)
    if ok then
      local id=tonumber(gfx)
      if id and id>=7 and id<=13 then return true,'native-gfx-'..id end
      if id and id>=0 and id<=6 then return false,'native-gfx-'..id end
    end
  end
  -- Older engine compatibility: these are not present on Game3 Player 0.4.8.
  if type(Player)=='table' then
    for _,key in ipairs({'gender','sex','playerGender','genderId'}) do
      sex=readGender(Player[key])
      if sex~=nil then return sex,'player-compat' end
    end
    local id=tonumber(Player.graphicsId or Player.graphics_id or Player.gfxId)
    if id and id>=7 and id<=13 then return true,'player-gfx-'..id end
    if id and id>=0 and id<=6 then return false,'player-gfx-'..id end
    local sprite=tostring(Player.sprite or Player.spriteName or ''):lower()
    if sprite:find('leaf',1,true) or sprite:find('green',1,true)
       or sprite:find('girl',1,true) or sprite:find('kris',1,true) then
      return true,'player-sprite'
    end
  end
  return false,'unknown-default-boy'
end

-- Select one of the existing, unchanged male/female model assets. Match
-- Game3's native fishing > surf > bike priority if a transition overlaps.
function NPC.playerAvatarModel(Engine,Player,index)
  local female,source=NPC.playerAvatarChoice(Engine,Player)
  local prefix=female and 'leaf' or 'red'
  local key=prefix
  if Player and Player.fishing and index[prefix..'_fishing'] then
    key=prefix..'_fishing'
  elseif Player and (Player.surfing or Player.surf) and index[prefix..'_surf'] then
    key=prefix..'_surf'
  elseif Player and Player.biking and index[prefix..'_cycling'] then
    key=prefix..'_cycling'
  end
  return key,female,source
end

-- v38: Suppress only the separate native 2D Surf blob while the matching
-- 3D player Surf model is available. FieldEffects.drawBehind invokes
-- FieldEffects.drawSurfBlob; actor sprite suppression alone cannot hide it.
-- This query is read-only: do not alter Surf bobbing, physics or field FX.
function NPC.canReplaceNativeSurf(Engine)
  if not NPC.enabled() or not assetIndex then return false end
  local P=Engine and Engine.get and Engine.get('src.core.game3.player')
  if not P or not P.surfing or P.dismounting then return false end
  if type(P.isVisible)=='function' and not P.isVisible() then return false end
  local key=NPC.playerAvatarModel(Engine,P,assetIndex)
  if key~='leaf_surf' and key~='red_surf' then return false end
  return assetFor(key)~=nil and not disabledAssets[key]
end

-- Assign a Gen3 live object to its captured field billboard by feet position;
-- only the currently visible, renderer-approved actors are replaced.
-- No object creation/deletion and no override of FireRed's native events.
-- Decorative Chansey assistant for native FRLG healing rooms only.
-- Shared layout fingerprints plus the live Nurse GFX avoid map-name aliases,
-- scripted duplicates, upstairs link rooms and unrelated nurse-like NPCs.
local function prepareCenterAssistant(all,provider,settings,Engine,cell,counts)
  local def=provider and provider.def
  if not def then
    local Map=Engine.get('src.core.game3.map')
    def=Map and Map.currentDef and Map.currentDef()
  end
  local l=def and def.midLayout
  if not (l and l.midAt) then return end
  local w,h=l.trueWidth or l.width,l.trueHeight or l.height
  local nx,ny
  if w==15 and h==10 then nx,ny=7,2
  elseif w==19 and h==11 then nx,ny=5,2
  elseif w==25 and h==18 then nx,ny=13,10
  else return end
  if l:midAt(nx-1,ny-1)~=0x2ab or l:midAt(nx-3,ny+1)~=0x2b9
      or l:midAt(nx+3,ny+1)~=0x2bd then return end
  local nurse
  for _,o in ipairs(all) do
    if not o._npc3dNeighbor and not o.foreignMap and not o.hidden and not o.invisible
        and type(o.px)=='number' and type(o.py)=='number' then
      local gfx=numericGfx(o)
      local dx,dy=o.px/cell-nx,o.py/cell-ny
      if gfx==64 and math.abs(dx)<0.5 and math.abs(dy)<0.5 then nurse=o end
      -- A native Chansey in the service bay owns its own rendering.
      if gfx==117 and math.abs(dx)<=2 and math.abs(dy)<=1 then return end
    end
  end
  if not nurse then return end
  local a=assetFor('pokemon_chansey')
  if not a then return end
  -- Center of the free tile immediately to Joy's right, behind the desk.
  -- A 70% scale leaves a gap to Joy, the PC and the counter front.
  local scale=0.70*math.max(0.5,math.min(1.07,tonumber(settings.npcModelScale) or 1))
  local x,y=(nx+1.5)*cell,(ny+0.46)*cell
  local lr,lg,lb=1,1,1
  for _,v in ipairs(visible) do
    if v.key=='nurse_joy' and math.abs(v.x-(nx+0.5)*cell)<cell then
      lr,lg,lb=v.lr or 1,v.lg or 1,v.lb or 1;break
    end
  end
  visible[#visible+1]={id='center_chansey:'..tostring(provider and provider.mapId),
    key='pokemon_chansey',asset=a,x=x,y=y,z=-(a.minHeight or 0)*scale,
    lr=lr,lg=lg,lb=lb,facing='down',moving=false,running=false,scale=scale,
    t=(love.timer and love.timer.getTime and love.timer.getTime()) or 0}
  counts.centerChansey=1
end

function NPC.prepare(shown,playerActor,provider,settings,Engine,cell,footInset)
  visible={}
  NPC.style=settings.npcShading or 'n64'
  if not NPC.enabled() or settings.npc3d == false then return end
  local GameVersion=Engine.get('src.core.GameVersion')
  local gameName=GameVersion and GameVersion.get and GameVersion.get()
  if gameName and gameName~='firered' and gameName~='leafgreen' then return end
  local mapId=provider and provider.mapId
  if activeMap ~= mapId then clearMap(); activeMap=mapId end
  local Obj=Engine.get('src.core.game3.objects')
  local Player=Engine.get('src.core.game3.player')
  local all={}
  if Obj and type(Obj.forDraw)=='function' then
    local ok,list=pcall(Obj.forDraw)
    if ok and type(list)=='table' then
      -- Objects.forDraw() returns an engine-owned reused list. Never append
      -- neighboring objects directly into it or the next game tick breaks.
      for _,o in ipairs(list) do all[#all+1]=o end
    end
  end
  local connectedCount=appendConnectedMapObjects(all,shown,Engine,cell,mapId)
  -- GFX 34 is not in the host's Gen2 fallback lookup. A streamed-ROM
  -- miss previously left an already-created EO.sprite as YOUNGSTER.
  -- Repair only this exact FireRed object, without changing other sprites
  -- or the original Gen1 character mapping tables.
  for _,o in ipairs(all) do
    if numericGfx(o)==34 and o.sprite=='SPRITE_YOUNGSTER' then
      o.sprite='SPRITE_GRAMPS'
    end
  end
  local used={}
  local range=tonumber(settings.npcDrawDistance) or 12
  local playerX=Player and Player.px and Player.px+cell/2 or nil
  local playerY=Player and Player.py and Player.py+cell-footInset or nil
  -- Player sprite positions shift during Gen3 ledge hops and HM Fly.
  -- Diorama additionally moves the hopping billboard back onto the ledge's
  -- ground plane and puts the hop height into a.z. A fixed 2.5px radial
  -- search therefore loses Red halfway through the jump. Use the actual
  -- Player.jumping flag and score both the unshifted feet and sprite offset.
  -- Wider Y tolerance is *only* allowed for an active native jump, and X
  -- stays narrow so another NPC one tile away cannot become the player.
  local bx,by=playerX,playerY
  -- v38: Fishing shifts the drawn avatar, NOT the actual player world feet.
  -- Prefer the exact offset supplied by FireRed's Field.fishingPose, before
  -- the unchanged v37 normal/jump association logic below.
  if not playerActor and bx and by and Player and Player.fishing then
    local Field=Engine.get('src.core.game3.field')
    local frame,fishX,fishY=nil,0,0
    if Field and type(Field.fishingPose)=='function' then
      local ok,f,x,y=pcall(Field.fishingPose)
      if ok and f~=nil then
        frame=f;fishX=tonumber(x) or 0;fishY=tonumber(y) or 0
      end
    end
    local function matchFishing(x,y)
      local best,bestD,second=nil,16,math.huge
      for _,a in ipairs(shown or {}) do
        if not a.fx and type(a.x)=='number' and type(a.y)=='number' then
          local dx,dy=a.x-x,a.y-y
          if math.abs(dx)<4 and math.abs(dy)<4 then
            local d=dx*dx+dy*dy
            if d<bestD then second=bestD;bestD=d;best=a
            elseif d<second then second=d end
          end
        end
      end
      if best and second-bestD>=0.75 then return best end
      return nil
    end
    if frame then
      local sx=(tonumber(Player.spriteXOffset) or 0)
      local sy=(tonumber(Player.spriteYOffset) or 0)
      playerActor=matchFishing(bx+fishX+sx,by+fishY+sy)
      if not playerActor then playerActor=matchFishing(bx+fishX,by+fishY) end
    else
      -- Only when the host does not expose the native fishingPose offsets.
      -- Avoid expanding the search radius around unrelated nearby NPCs.
      for _,delta in ipairs({{8,0},{-8,0},{0,8},{0,-8}}) do
        playerActor=matchFishing(bx+delta[1],by+delta[2])
        if playerActor then break end
      end
    end
  end
  if not playerActor and bx and by and Player then
    local hopping=Player.jumping==true
    local shiftX=tonumber(Player.spriteXOffset) or 0
    local shiftY=tonumber(Player.spriteYOffset) or 0
    local jumpY=0
    if hopping and type(Player.jumpSpriteY)=='function' then
      local ok,j=pcall(Player.jumpSpriteY)
      if ok and type(j)=='number' then jumpY=j end
    end
    local candidates={
      {x=bx,y=by},
      {x=bx+shiftX,y=by+shiftY+jumpY},
    }
    local scoreLimit=hopping and 23*23 or 4.0*4.0
    local best=scoreLimit
    local second=math.huge
    for _,a in ipairs(shown or {}) do
      if not a.fx and type(a.x)=='number' and type(a.y)=='number' then
        local score=math.huge
        for _,p in ipairs(candidates) do
          local dx=a.x-p.x
          local dy=a.y-p.y
          if math.abs(dx)<(hopping and 3.5 or 4.0)
             and math.abs(dy)<(hopping and 23 or 4.0) then
            local d=dx*dx+dy*dy
            if d<score then score=d end
          end
        end
        if score<best then second=best;best=score;playerActor=a
        elseif score<second then second=score end
      end
    end
    -- If both slots are indistinguishable, do not hide a random field FX
    -- and then render Red in its place. Diorama's shadow effect can be close
    -- to the player during a hop, but its location is normally not exact.
    if playerActor and second-best<0.75 then playerActor=nil end
  end
  -- Field effects can occupy the exact same feet location as a character.
  -- The public mesh does not mark those slots as effects. If more than one
  -- atlas slot occupies the same pixel, retain native sprites for BOTH.
  local duplicates={}
  for i,a in ipairs(shown or {}) do
    if a.x and a.y then
      for j=i+1,#(shown or {}) do
        local b=shown[j]
        if b.x and b.y and math.abs(a.x-b.x)<0.75 and math.abs(a.y-b.y)<0.75 then
          duplicates[a]=true;duplicates[b]=true
        end
      end
    end
  end
  local counts={total=#(shown or {}),matched=0,replaced=0,ambiguous=0,
    unsupported=0,noObject=0,duplicated=0,player=0,missingAssets=0,
    unmappedGfx={},missingAssetGfx={},missingRanchGfx={},
    hiddenNative=0,connectedCandidates=connectedCount,connectedHidden=0}
  for _,a in ipairs(shown or {}) do
    -- A GLB may be out of draw range, still loading, or temporarily unable
    -- to render. Its original 2D billboard must not become a fallback.
    -- Recompute each frame; the host reuses actor slots across Fly/warps.
    a.npc3d=nil
    a.hideNativeSprite=nil
    if a.x and a.y and a.z and not a.fx then
      local eo,modelKey,scale
      if a==playerActor and Player and (not Player.isVisible or Player.isVisible()) then
        -- Game3's real save/session gender, not the genderless Player controller.
        local female,genderSource
        modelKey,female,genderSource=NPC.playerAvatarModel(Engine,Player,assetIndex)
        local visualChoice=modelKey..'/'..genderSource
        if visualChoice~=lastPlayerAvatarChoice then
          lastPlayerAvatarChoice=visualChoice
          if mod and mod.log and mod.log.info then
            mod.log:info('FireRed 3D player: '..(female and 'GIRL' or 'BOY')
              ..' via '..genderSource..' -> '..modelKey)
          end
        end
        eo=Player
        scale=tonumber(settings.playerModelScale) or 1
        -- Test50: LEAF's proven Surf size is unchanged. RED is authored
        -- smaller and partially BELOW its model origin; give RED its own
        -- larger combined rider+mount scale, without affecting on-foot size.
        if modelKey=='leaf_surf' then scale=scale*1.45 end
        if modelKey=='red_surf' then scale=scale*1.70 end
        a.hideNativeSprite=true -- never fall back to Red's 2D billboard
        counts.player=counts.player+1
      elseif duplicates[a] then
        counts.duplicated=counts.duplicated+1
      elseif protectedPropAt(a,all,cell,footInset) then
        -- Never hide the inanimate original with a human GLB, even when
        -- another actor's feet are nearly the same after rounding.
        counts.unsupported=counts.unsupported+1
      else
        -- Stable one-to-one object association. Use EXACT event positions,
        -- including FireRed's scripted raise offsets, and reject ties.
        local best=5*5
        local second=1e9
        for _,o in ipairs(all) do
          if not used[o] and type(o)=='table' and o.px and o.py
            and not o.foreign and not o.foreignMap and not o.hidden
            and not o.invisible then
            local ox,oy=worldFeet(o,cell,footInset)
            local d=(a.x-ox)^2+(a.y-oy)^2
            if d<best then second=best;best,eo=d,o
            elseif d<second then second=d end
          end
        end
        if eo and (second-best)<=2.25 then
          counts.ambiguous=counts.ambiguous+1
          eo=nil
        end
        -- The lying Old Man (GFX 34) has a special wide/horizontal
        -- ROM sprite, so its captured billboard feet may shift. An isolated
        -- matching event may have up to 10px horizontal/14px vertical
        -- tolerance, but NEVER take a slot already accurately matched to
        -- another event, and reject competing candidates.
        if not eo then
          local special, specialD, rivals=nil,1e9,0
          for _,o in ipairs(all) do
            if not used[o] and type(o)=='table' and o.px and o.py
              and not o.foreign and not o.foreignMap and not o.hidden
              and not o.invisible and numericGfx(o)==34 then
              local x,y=worldFeet(o,cell,footInset)
              local dx,dy=math.abs(a.x-x),math.abs(a.y-y)
              if dx<=10 and dy<=14 then
                local d=dx*dx+dy*dy
                rivals=rivals+1
                if d<specialD then special,specialD=o,d end
              end
            end
          end
          if rivals==1 then
            -- Only if there is no OTHER event object at a closer
            -- conventional feet position: no more arbitrary Youngsters.
            local competing=false
            for _,o in ipairs(all) do
              if o~=special and not used[o] and o.px and o.py
                and not o.foreignMap and not o.hidden and not o.invisible then
                local x,y=worldFeet(o,cell,footInset)
                if (a.x-x)^2+(a.y-y)^2<=specialD+2.25 then competing=true;break end
              end
            end
            if not competing then eo=special end
          end
        end
        if eo then
          used[eo]=true
          counts.matched=counts.matched+1
          modelKey=modelFor(eo,Engine)
          -- The mask is independent of modelKey, texture availability and
          -- draw distance. All positively identified human NPC events
          -- (GFX 0..91) are 3D-only, including currently unmapped people.
          -- Also hide mapped decorative GLB replacements, but NEVER hide
          -- props/Pokeballs/Town Map (GFX 92..108,151), unmatched effects,
          -- ambiguous/overlapping slots, or gameplay object sprites.
          local gfx=numericGfx(eo)
          if gfx and gfx~=92 and not inanimateGraphic[gfx]
              and ((gfx>=0 and gfx<=91) or modelKey~=nil) then
            a.hideNativeSprite=true
            if eo._npc3dNeighbor then
              counts.connectedHidden=counts.connectedHidden+1
            end
          end
          if not modelKey then
            counts.unsupported=counts.unsupported+1
            local gfx=numericGfx(eo)
            -- A human/event NPC without a matching authored GLB is a
            -- genuine unmapped identity.  Do not miscast props as humans.
            if gfx and gfx<=92 and not inanimateGraphic[gfx] then
              counts.unmappedGfx[gfx]=(counts.unmappedGfx[gfx] or 0)+1
            end
          end
          scale=tonumber(settings.npcModelScale) or 1
          if modelKey=="pokemon_snorlax" or modelKey=="snorlax" then scale=scale*3 end
        else
          counts.noObject=counts.noObject+1
        end
      end
      local near=(playerX==nil or playerY==nil or eo==Player
        or range<0 or ((a.x-playerX)^2+(a.y-playerY)^2 <= (range*cell)^2))
      -- A connected-map ghost/template may transiently reuse the playable
      -- avatar graphics at the warp arrival tile. Do not render a second
      -- Red/Leaf GLB on top of the authoritative live Player.
      local heroGraphic=(modelKey=='red' or modelKey=='leaf'
        or modelKey=='red_cycling' or modelKey=='leaf_cycling'
        or modelKey=='red_surf' or modelKey=='leaf_surf'
        or modelKey=='red_fishing' or modelKey=='leaf_fishing')
      -- GFX 0..13 are the game's playable RED/LEAF avatar variants, not
      -- independent field NPCs. A stale event from a connected map can
      -- follow the player and create a moving afterimage. Only the live
      -- Player table may draw these eight+ player-specific appearances.
      local thirdActor=eo and eo~=Player and eo.runtime==true and (eo.owner=='frlg_3d_character_starter_select:third_green' or eo.owner=='frlg_3d_character_starter_select:third_red' or eo.owner=='frlg_3d_character_starter_select:third_leaf')
      if eo and eo~=Player and not thirdActor then
        local gfx=numericGfx(eo)
        if gfx and gfx>=0 and gfx<=13 then
          modelKey=nil
          counts.duplicated=counts.duplicated+1
        end
      end
      if eo~=Player and heroGraphic and eo and not thirdActor then
        local nearLivePlayer=playerX and playerY
          and math.abs(a.x-playerX)<=5 and math.abs(a.y-playerY)<=5
        if eo._npc3dNeighbor or suppressedHeroObjects[eo] or nearLivePlayer then
          -- A connected-map template should never create an extra walking
          -- Red/Leaf; if a local false-positive is seen at arrival, remember
          -- that exact EventObject so it stays suppressed as the player leaves.
          if not eo._npc3dNeighbor then suppressedHeroObjects[eo]=true end
          modelKey=nil
          counts.duplicated=counts.duplicated+1
        end
      end
      if modelKey and near then
        local asset=assetFor(modelKey)
        if not asset then
          counts.missingAssets=counts.missingAssets+1
          local gfx=eo and numericGfx(eo)
          if gfx then
            counts.missingAssetGfx[gfx]=(counts.missingAssetGfx[gfx] or 0)+1
            if modelKey:match('^ranch_%d+$') or ranchSpeciesByModel[modelKey] then
              counts.missingRanchGfx[gfx]=(counts.missingRanchGfx[gfx] or 0)+1
            end
          end
        end
        if asset then
          local id=eo==Player and 'player' or (eo._npc3dId or tostring(eo))
          local pose=nil
          if eo~=Player and Seated and type(Seated.poseFor)=='function' then
            local map=Engine.get('src.core.game3.map')
            local ok,result=pcall(Seated.poseFor,eo,map,eo._npc3dMapId or mapId,cell,numericGfx(eo))
            if ok then pose=result end
          end
          -- Native Sitting Boy always uses the actual Boy's Sit animation.
          -- The lying Old Man uses his original GLB rotated horizontally.
          if pose=='sit' and (not asset.anim or not hasSitClip(asset.anim)) then
            -- Keep 3D standing model when no authored Sit clip exists; do not fall back to a sprite.
            pose=nil
          end
          if modelKey then
            -- Test40's continuous controller exposes REAL world displacement
            -- (dx,dy), not a yaw angle. v27 asked for fw.yaw (always nil),
            -- leaving the GLB snapped to FireRed's four sprite facings.
            -- Only Red's GLB visual heading uses this vector. Gameplay,
            -- camera, collisions, warps and native NPC facings are untouched.
            local fw=(eo==Player and type(settings.freeWalk)=='table')
                and settings.freeWalk or nil
            local freeMoving=fw and fw.active==true
                and (math.abs(fw.dx or 0)+math.abs(fw.dy or 0)>0.005)
            local nativeMoving=eo and eo.moving==true and eo.jumping~=true
            -- Test48: the native P.moving flag can stay true between free-
            -- walk ticks on a bicycle, even after the movement vector is 0.
            -- Use real travel for the two playable bike GLBs. This is VISUAL
            -- ONLY; it does not affect gameplay movement, warps or terrain.
            local bikeAvatar=(eo==Player and
              (modelKey=='red_cycling' or modelKey=='leaf_cycling'))
            local actualMoving=nativeMoving or freeMoving or false
            if bikeAvatar and fw and fw.active==true then
              actualMoving=freeMoving -- keep FALSE; no and/or boolean fallthrough
            end
            local now=(love.timer and love.timer.getTime and love.timer.getTime()) or 0
            local heading=(eo==Player and FreeHeading)
                and FreeHeading.sample(fw,now) or nil
            -- Rocket arrow floors: native forced movement remains authoritative.
            -- Rotate the model continuously without altering player facing or collision.
            if eo==Player and Player.spinning and Player.spinning~=0 and not Player.biking and not Player.surfing then
              heading=(now*math.pi*4)%(math.pi*2)
              actualMoving=false;freeMoving=false;nativeMoving=false
            end
            -- The battle renderer sets this only for its temporary trainer
            -- draw, then restores the actor. Override stale free-walk yaw.
            if eo and type(eo._frlgBattleHeading)=='number' then
              heading=eo._frlgBattleHeading
              actualMoving=false;freeMoving=false;nativeMoving=false
            end
            -- The fishing sprite offset is a 2D frame-alignment trick,
            -- not a world-space step. Keep the complete 3D fishing rod +
            -- Leaf/Red model anchored at the player's actual world feet.
            local renderX,renderY,renderZ=a.x,a.y,a.z
            if settings.paintedLab and modelKey=='pokeball' and eo and eo~=Player then
              local bx,by=worldFeet(eo,cell,footInset)
              if bx>=128 and bx<176 and by>=64 and by<80 then
                renderX,renderY,renderZ=bx,by-4,8.87500
              end
            end
            -- v41: During a city/route warp the captured actor atlas may
            -- briefly contain a player billboard at the OLD map position.
            -- The gameplay Player is authoritative. Never park a 3D avatar
            -- on the stale capture after the save/session has already warped.
            if eo==Player and playerX and playerY then
              renderX,renderY=playerX,playerY
              -- Follow actual terrain elevation at the destination instead
              -- of a stale map capture. Leave native jump/Surf/Fly heights
              -- alone so ledge hops and mounted models keep their animation.
              if not (Player.jumping or Player.surfing or Player.underwater
                      or Player.flyRide or Player.surfHopping) then
                local floorAt=settings.playerGroundAt
                if type(floorAt)=='function' then
                  local ok,z=pcall(floorAt,playerX,playerY)
                  if ok and type(z)=='number' then renderZ=z end
                end
              end
            end
            -- Test50: Surf rider/mount should follow the WATER surface
            -- elevation, not the native bobbing 2D sprite's captured Z.
            -- The mesh itself owns the visual swim/bob motion.
            if eo==Player and Player.surfing and playerX and playerY then
              local floorAt=settings.playerGroundAt
              if type(floorAt)=='function' then
                local ok,z=pcall(floorAt,playerX,playerY)
                if ok and type(z)=='number' then renderZ=z end
              end
            end
            if eo==Player and Player.fishing and playerX and playerY then
              renderX,renderY=playerX,playerY
              -- Test46: the native 2D fishing frame can shift up to 8px
              -- into a DIFFERENT terrain cell (e.g., shore water at -6px).
              -- Voxel samples a.z at that displaced sprite instead of
              -- the real player feet. Query the actual world floor, not
              -- the shifted Fishing_Idle_Breathe GLB or sprite position.
              local floorAt=settings.playerGroundAt
              local realFloor=nil
              if type(floorAt)=='function' then
                local ok,z=pcall(floorAt,playerX,playerY)
                if ok and type(z)=='number' then realFloor=z end
              end
              if realFloor~=nil then
                renderZ=realFloor
              elseif hasLastPlayerGroundZ then
                -- Compatible with Test45: fishing is stationary; keep the
                -- last grounded player Z instead of the displaced frame's Z.
                renderZ=lastPlayerGroundZ
              end
            end
            a.npc3d={id=id,key=modelKey,asset=asset,x=renderX,y=renderY,z=renderZ,
              lr=a.lr,lg=a.lg,lb=a.lb,
              pose=pose, facing=eo and eo.facing or 'down',heading=heading,
              moving=pose and false or actualMoving,
              -- Native running flags can be cleared between Test40's
              -- continuous movement tick and our visual draw. Use actual
              -- dx/dy as a read-only backup (walk=1, sprint=2 px/tick).
              -- The existing authored Run clip is used; no mesh or engine
              -- movement code is modified.
              running=not pose and RunState and RunState.isRunning(
                eo==Player,eo,fw,nativeMoving or freeMoving) or false,
              scale=scale or 1,
              t=now}
            if modelKey=='pokemon_snorlax' or modelKey=='snorlax' then
              local st=mod.exports.storyEventVisual and mod.exports.storyEventVisual() or {}
              if st.kind=='snorlax' then
                a.npc3d.sleepTilt=(1-(st.awake or 0))*math.pi*.43
                a.npc3d.sleepBreath=.025*math.sin(now*2.4)*(1-(st.awake or 0))
                a.npc3d.moving=false
              end
            end
            if eo~=Player and mod.exports.storyEventActor then
              pcall(mod.exports.storyEventActor,a.npc3d,eo,cell,settings.playerGroundAt,now)
            end
            a.npc3d.thirdActor=thirdActor
            -- Native human object IDs and custom human story actors only.
            local gfx=numericGfx(eo)
            a.npc3d.humanGait=eo~=Player and (thirdActor or (gfx and gfx>=0 and gfx<=91)) or false
            visible[#visible+1]=a.npc3d
            if eo==Player then
              if not Player.fishing or type(settings.playerGroundAt)=='function' then
                lastPlayerGroundZ=tonumber(renderZ) or lastPlayerGroundZ
                hasLastPlayerGroundZ=true
              end
            end
            counts.replaced=counts.replaced+1
            if pose=='sit' then counts.seated=(counts.seated or 0)+1 end
            if pose=='lie' then counts.lying=(counts.lying or 0)+1 end
          end
        end
      end
    end
    if a.hideNativeSprite then counts.hiddenNative=counts.hiddenNative+1 end
  end
  -- Test47: A map arrival can contain two indistinguishable actor slots
  -- (or only the prior map's capture), so proximity matching deliberately
  -- rejects both. The native atlas is hidden by the 3D-only renderer; draw
  -- exactly ONE model from the authoritative live Player instead of leaving
  -- the player invisible or reusing the previous map's stationary mesh.
  if counts.player==0 and Player and playerX and playerY
      and (not Player.isVisible or Player.isVisible()) then
    local key=NPC.playerAvatarModel(Engine,Player,assetIndex)
    local asset=key and assetFor(key)
    local floor=nil
    if type(settings.playerGroundAt)=='function' then
      local ok,z=pcall(settings.playerGroundAt,playerX,playerY)
      if ok and type(z)=='number' then floor=z end
    end
    if floor==nil then
      for _,a in ipairs(shown or {}) do
        if a.z and not a.fx and math.abs((a.x or 1e9)-playerX)<6
           and math.abs((a.y or 1e9)-playerY)<6 then
          floor=a.z
          break
        end
      end
    end
    if floor==nil and hasLastPlayerGroundZ then floor=lastPlayerGroundZ end
    if asset and floor~=nil then
      local fw=(type(settings.freeWalk)=='table') and settings.freeWalk or nil
      local now=(love.timer and love.timer.getTime and love.timer.getTime()) or 0
      local heading=FreeHeading and FreeHeading.sample(fw,now) or nil
      if type(Player._frlgBattleHeading)=='number' then heading=Player._frlgBattleHeading end
      local movingFallback=(fw and fw.active==true and
        (math.abs(fw.dx or 0)+math.abs(fw.dy or 0)>0.005)) or
        Player.moving==true
      if (key=='red_cycling' or key=='leaf_cycling') and fw and fw.active==true then
        -- Unlike normal walking, idle bicycles must ignore stale native
        -- animation flags when the authoritative travel delta is zero.
        movingFallback=(math.abs(fw.dx or 0)+math.abs(fw.dy or 0)>0.005)
      end
      if type(Player._frlgBattleHeading)=='number' then movingFallback=false end
      visible[#visible+1]={id='player',key=key,asset=asset,
        x=playerX,y=playerY,z=floor,lr=1,lg=1,lb=1,
        facing=Player.facing or 'down',heading=heading,
        moving=movingFallback,
        running=Player.running==true,
        scale=(tonumber(settings.playerModelScale) or 1)*
          (key=='leaf_surf' and 1.45 or (key=='red_surf' and 1.70 or 1)),
        t=now}
      counts.player=1
      counts.replaced=counts.replaced+1
      lastPlayerGroundZ=floor
      hasLastPlayerGroundZ=true
    end
  end
  -- Explicit battle participants are owned by the battle renderer, not the
  -- native sprite capture. Replace any ordinary matched row, and submit the
  -- same existing model even when the native actor atlas omitted it.
  for _,b in ipairs(settings.battleTrainerCast or {}) do
    local e=b.actor
    local rival=TrainerIdentity and TrainerIdentity.rivalModel(b.trainerId,e and numericGfx(e),b.mapId or mapId,Engine)
    local named=TrainerIdentity and TrainerIdentity.storyModel(b.trainerId,assetIndex or {})
    local key=rival or named or b.model or (e and modelFor(e,Engine)) or
      (TrainerIdentity and TrainerIdentity.battleModel(b.trainerId,Engine,assetIndex or {}))
    local asset=key and assetFor(key)
    local floor=nil
    if type(settings.playerGroundAt)=='function' then
      local ok,z=pcall(settings.playerGroundAt,b.x,b.y)
      if ok and type(z)=='number' then floor=z end
    end
    if asset and floor~=nil then
      local id=e and (e._npc3dId or tostring(e)) or ('battle-trainer:'..tostring(b.slot))
      for i=#visible,1,-1 do if visible[i].id==id then table.remove(visible,i) end end
      visible[#visible+1]={id=id,key=key,asset=asset,x=b.x,y=b.y,z=floor,
        lr=1,lg=1,lb=1,heading=b.heading,facing=e and e.facing or 'down',
        moving=false,running=false,scale=tonumber(settings.npcModelScale) or 1,
        thirdActor=e and e.runtime==true and (e.owner=='frlg_3d_character_starter_select:third_green' or e.owner=='frlg_3d_character_starter_select:third_red' or e.owner=='frlg_3d_character_starter_select:third_leaf'),
        t=(love.timer and love.timer.getTime and love.timer.getTime()) or 0}
      counts.battleTrainerCast=(counts.battleTrainerCast or 0)+1
      counts.battleTrainerModels=counts.battleTrainerModels or {};counts.battleTrainerModels[b.slot]=key
    end
  end
  -- Test50: single authoritative hero per draw. No afterimage from a
  -- stale, previously captured player or an actor with avatar graphics.
  do
    local seenPlayer=false
    for i=#visible,1,-1 do
      local row=visible[i]
      if row.id=='player' then
        if seenPlayer then table.remove(visible,i) else seenPlayer=true end
      elseif not row.thirdActor and (row.key=='red' or row.key=='leaf'
          or row.key=='red_cycling' or row.key=='leaf_cycling'
          or row.key=='red_surf' or row.key=='leaf_surf'
          or row.key=='red_fishing' or row.key=='leaf_fishing') then
        table.remove(visible,i)
      end
    end
  end
  -- Single-owner FireRed Fly: the same live avatar is either on the
  -- ground, on the mount, or absent. Never create a second hero.
  local effect=nativeFly(Engine)
  local mount=effect and assetFor('pokemon_pidgeot') or nil
  local flyNow=(love.timer and love.timer.getTime and love.timer.getTime()) or 0
  if FlyVisual and effect and mount and mount.base and mount.indices and Player and playerX and playerY
      and not disabledAssets.pokemon_pidgeot then
    local isVisible=not Player.isVisible or Player.isVisible()
    local action
    flyState,action=FlyVisual.sample(flyState,effect,isVisible,Player.flyRide,flyNow)
    local hero=nil
    for i=#visible,1,-1 do
      if visible[i].id=='player' then
        hero=visible[i]
        if not action.foot then table.remove(visible,i) end
      end
    end
    local ground=hasLastPlayerGroundZ and lastPlayerGroundZ or 0
    local floorAt=settings.flyGroundAt or settings.playerGroundAt
    if type(floorAt)=='function' then
      local ok,z=pcall(floorAt,playerX,playerY)
      if ok and type(z)=='number' then ground=z end
    end
    local seconds=flyNow
    if action.foot and not hero then
      local female=NPC.playerAvatarChoice(Engine,Player)
      local key=female and 'leaf' or 'red'
      local asset=assetFor(key)
      if asset and not disabledAssets[key] then
        hero={id='player',key=key,asset=asset,x=playerX,y=playerY,z=ground,
          lr=1,lg=1,lb=1,facing=Player.facing or 'down',moving=false,
          running=false,scale=tonumber(settings.playerModelScale) or 1,t=seconds}
        visible[#visible+1]=hero
      end
    end
    -- Preserve native jump lift during approach/dismount, not native XY
    -- sprite offsets that would otherwise shift the avatar on the floor.
    if action.foot and hero then
      local lift=0
      if Player.jumping and type(Player.jumpSpriteY)=='function' then
        local ok,j=pcall(Player.jumpSpriteY)
        if ok and type(j)=='number' then lift=math.max(0,-j) end
      end
      lift=math.max(lift,math.max(0,-(tonumber(Player.spriteYOffset) or 0)))
      hero.z=math.max(hero.z or ground,ground+lift)
    end
    if action.mount then
      local bird=action.bird
      local sx=(tonumber(bird.x) or 120)+(tonumber(bird.x2) or 0)
      local sy=(tonumber(bird.y) or 72)+(tonumber(bird.y2) or 0)
      local dx,dy=sx-120,sy-72
      -- Direction follows native bird travel; hold the last valid heading
      -- while hovering. Do not restart the wing animation on boarding.
      local direction=flyState.direction or 'left'
      if flyState.lastSX and math.abs(sx-flyState.lastSX)>0.1 then
        direction=sx>flyState.lastSX and 'right' or 'left'
      end
      flyState.direction,flyState.lastSX=direction,sx
      local mx,my=playerX+dx,playerY+dy*0.18
      local mz=ground+math.max(6,12-dy*0.32)
      local scale=1.8
      local frame=math.floor(seconds*12)%12
      if flyFrames[frame]==nil then
        local verts,indices=meshSource(('assets/render/custom_pidgeot_fly_%02d_rest.bin'):format(frame))
        local valid=verts and #verts==#mount.base and #indices==#mount.indices
        if valid then for i,n in ipairs(indices) do if n~=mount.indices[i] then valid=false;break end end end
        flyFrames[frame]=valid and verts or false
      end
      visible[#visible+1]={id='fly_mount',key='pokemon_pidgeot',asset=mount,
        x=mx,y=my,z=mz,lr=1,lg=1,lb=1,facing=direction,flying=true,
        flyFrame=flyFrames[frame] or nil,moving=false,running=false,scale=scale,t=seconds}
      counts.flyMount=1
      if action.rider then
        local female=NPC.playerAvatarChoice(Engine,Player)
        local key=female and 'leaf' or 'red'
        local rider=assetFor(key)
        if rider and not disabledAssets[key] then
          -- Existing genuine Red/Leaf sitting poses, attached to the
          -- same bird transform. The bird-local saddle is 8 up, -5 back.
          local theta=direction=='right' and math.pi/2 or -math.pi/2
          local saddleBack=-5*scale
          visible[#visible+1]={id='player',key=key,asset=rider,
            x=mx+saddleBack*math.sin(theta),y=my+saddleBack*math.cos(theta),
            z=mz+8*scale,lr=1,lg=1,lb=1,facing=direction,heading=theta,
            pose='sit',moving=false,running=false,flying=true,
            scale=tonumber(settings.playerModelScale) or 1,t=seconds}
          counts.flyRider=1
        end
      end
    end
  elseif FlyVisual and Player then
    local action
    flyState,action=FlyVisual.sample(flyState,nil,
      not Player.isVisible or Player.isVisible(),Player.flyRide,flyNow)
    if not action.foot then
      for i=#visible,1,-1 do
        if visible[i].id=='player' then table.remove(visible,i) end
      end
    end
  else
    flyState={}
  end
  local story=mod.exports.storyEventVisual and mod.exports.storyEventVisual() or {}
  if story.kind=='ghost' and (story.phase=='ghost' or story.phase=='spirit') and playerX and playerY then
    local B=Engine.get('src.core.game3.battle')
    if not (B and B.isActive and B.isActive()) and story.t<8 then
      local key=story.phase=='spirit' and 'ranch_105' or 'ghost'
      local a=assetFor(key)
      if not a then key='ghost';a=assetFor(key) end
      local x,y=11*cell+cell*.5,16*cell+cell*.5
      local z
      if type(settings.playerGroundAt)=='function' then local ok,v=pcall(settings.playerGroundAt,x,y);if ok then z=v end end
      if a and type(z)=='number' then
        local fade=math.min(1,story.t/.45)* (story.phase=='spirit' and math.max(0,1-story.t/3.5) or 1)
        if fade>0.03 then
          visible[#visible+1]={id='story:tower:spirit',key=key,asset=a,x=x,y=y,z=z+3+math.sin(story.now*2.5)*1.4+(story.phase=='spirit' and story.t*3 or 0),lr=.72,lg=.84,lb=1,
            scale=.9*math.max(.2,fade),storyAlpha=.75*fade,facing='up',moving=false,running=false,t=story.now}
          counts.storyGhost=1
        end
      end
    end
  end
  if mod.exports.seviiCompanion and not effect and #(settings.battleTrainerCast or {})==0 then
    local ok,trainer,mon=pcall(mod.exports.seviiCompanion,flyNow)
    if ok then
      for i,q in pairs({[1]=trainer,[2]=mon}) do
        local a=assetFor(q.key)
        local x,y=q.x*cell+cell/2,q.y*cell+cell-footInset
        local floor
        if type(settings.playerGroundAt)=='function' then local yes,z=pcall(settings.playerGroundAt,x,y);if yes then floor=z end end
        if a and type(floor)=='number' then
          visible[#visible+1]={id='sevii-companion:'..i,key=q.key,asset=a,x=x,y=y,z=floor,lr=1,lg=1,lb=1,facing=q.facing,moving=q.moving,running=q.running,scale=i==1 and (tonumber(settings.npcModelScale) or 1) or 1,t=flyNow,thirdActor=true,humanGait=i==1}
        end
      end
    end
  end
  prepareCenterAssistant(all,provider,settings,Engine,cell,counts)
  counts.map=mapId
  lastAudit=counts

end

-- Used only by our FireRed-only native bird draw guard. Never suppress the
-- stock sprite when the Pidgeot GLB is unavailable or renderer is inactive.
function NPC.canReplaceNativeFly(Engine)
  if not NPC.enabled() or not nativeFly(Engine) then return false end
  local P=Engine.get('src.core.game3.player')
  if not P or not P.px or not P.py then return false end
  local female=NPC.playerAvatarChoice(Engine,P)
  local key=female and 'leaf' or 'red'
  local mount=assetFor('pokemon_pidgeot')
  local rider=assetFor(key)
  return mount and mount.base and mount.indices and not disabledAssets.pokemon_pidgeot
    and rider and rider.base and not disabledAssets[key] or false
end

local function poseFor(actor)
  if actor.flyFrame then return actor.flyFrame end
  local a=actor.asset
  if not animator or not a.anim then return nil end
  if actor.pose=='lie' then return nil end -- rotate the original rest model
  if actor.pose=='sit' then
    -- Real GLB Sit clip; the hold frame does not loop through a stand-up.
    local ok,result=pcall(animator.evaluate,a.anim,'Sit',sitHoldTime(a.anim) or 0.5)
    if not ok then warnOnce('sit:'..a.anim,tostring(result)); return nil end
    return result and #result==#a.base and result or nil
  end
  local clip=clipFor(a.anim,actor.moving,actor.running)
  if not clip then return nil end
  local t=actor.t
  if not actor.moving then
    local seed=0
    for i=1,#actor.id do seed=(seed+actor.id:byte(i)*i)%120 end
    t=t+seed/47
  end
  -- Test54: bike motion is visually obvious on a small overworld character.
  -- 30 Hz keeps the wheels / rider in sync without changing other actors'
  -- original 20-Hz animation cap or the player's free-walk controls.
  local cycle=(a.key=='red_cycling' or a.key=='leaf_cycling')
  -- Test55: RED's distinct morph topology must use the stable Test53/
  -- pre-Test54 20-Hz sample cadence. LEAF's approved 30-Hz ride is intact.
  local hz=(a.key=='leaf_cycling') and 30 or 20
  local tick=math.floor(t*hz)/hz
  -- Only authored human NPC locomotion: no player, Pokemon, cycling,
  -- special poses, or idle/gesture clip retiming. Faster foot cadence
  -- leaves the engine's native movement and event timing untouched.
  if GaitClock and actor.humanGait and actor.id~='player' then
    tick=GaitClock.sample(actor,clip,catalog and catalog[a.anim],tick)
  end
  local ok,result=pcall(animator.evaluate,a.anim,clip,tick)
  if not ok then warnOnce('clip:'..a.anim, tostring(result));return nil end
  if not result or #result~=#a.base then return nil end
  local wheels=a.bikeWheels
  if wheels and actor.moving then
    -- Original bicycle wheel channels animate their centers in a wide
    -- orbit. Rotate both wheels from immutable rest coordinates about
    -- their OWN axles instead. Do not duplicate/remove triangles and do
    -- not touch rider/body/pedal animation. Apply identically to RED/LEAF.
    local angle=((tick % 0.75)/0.75)*(math.pi*2)
    local cs,sn=math.cos(angle),math.sin(angle)
    for _,w in ipairs(wheels) do
      for i=w.first,w.last do
        local v=a.base[i]
        local dy,dz=v[2]-w.pivotY,v[3]-w.pivotZ
        result[i]={v[1],w.pivotY+dy*cs-dz*sn,
          w.pivotZ+dy*sn+dz*cs}
      end
    end
  end
  -- Test54: BOTH avatars need a visible rider action, not just rotating
  -- wheels. Leaf's original Bike_Ride has no animated upper-rider nodes,
  -- which makes her rigid as the free-walk controller moves the bike.
  -- Deform ONLY the single already-evaluated player mesh; no second draw,
  -- no mesh cloning, no accumulating vertices, no changes to bike physics.
  -- 0.75s matches the authored bike pedaling / wheel cycle.
  -- Test55: Test54's deformation ranges are LEAF-specific. Applying them
  -- to RED's differently mapped ride nodes produced wheel-looking overlays
  -- when he turns. Keep LEAF's entire motion implementation untouched.
  if a.key=='leaf_cycling' and actor.moving then
    local phase=((tick % 0.75)/0.75)*2*math.pi
    local pedal=math.sin(phase)
    local lift=math.cos(phase)
    local bob=0.15*(1-math.cos(phase*2))*0.5
    local sway=0.22*pedal
    local lean=0.11*math.sin(phase+0.6)
    -- Slow breathing is independent of the faster pedaling cycle.
    local inhale=0.5-0.5*math.cos((actor.t % 3.2)*2*math.pi/3.2)
    -- Render-space units (model scale is baked into each runtime pose).
    local leaf=(a.key=='leaf_cycling')
    local waist=leaf and 10.3 or 11.7
    local hip=leaf and 5.5 or 6.2
    local chest=leaf and 13.0 or 15.0
    -- Preserve the entire bicycle geometry / handlebar / wheels, and
    -- exclude morph-only pedal parts from this overlay.
    local rider=leaf and {{190,542},{543,951}}
       or {{126,791},{1191,1911},{1032,1190},{2070,2225}}
    local function clamp01(x)
      if x<0 then return 0 elseif x>1 then return 1 end
      return x
    end
    local function smooth(x)
      x=clamp01(x)
      return x*x*(3-2*x)
    end
    for _,range in ipairs(rider) do
      for i=range[1],range[2] do
        local v=result[i]
        if v then
          local x,y,z=v[1],v[2],v[3]
          -- Torso gently rocks with each pedal stroke; head follows. The
          -- hands stay near the handlebar because displacement stays small.
          local body=smooth((y-waist)/(chest-waist))
          local rideBlend=0.35+0.65*body
          x=x+sway*rideBlend
          y=y+bob*rideBlend
          z=z+lean*body
          -- Opposing legs follow the cranks. The blend fades toward the
          -- hip so the legs remain joined to the seated torso. Avoid hard
          -- left/right cuts at the central seam by blending across X=0.
          if y<waist then
            local leg=smooth((waist-y)/(waist-hip))
            local side=math.max(-1,math.min(1,x/1.5))
            y=y+0.50*lift*side*leg
            z=z+0.75*pedal*side*leg
          end
          -- Torso breathing remains active while the bike is in motion.
          if body>0 then
            local breath=0.009*inhale*body
            x=x*(1+0.45*breath)
            y=chest+(y-chest)*(1+breath)
          end
          result[i]={x,y,z}
        end
      end
    end
  end
  -- RED: restore his pre-Test54 (Test53) moving-bike breathing unchanged.
  -- Crucially, do not transform RED's morphology sections as though they
  -- used LEAF's vertex topology, and never shift the bicycle or wheel sets.
  if a.key=='red_cycling' and actor.moving then
    local inhale=0.5-0.5*math.cos((actor.t % 3.2)*2*math.pi/3.2)
    local chestScale=1+0.010*inhale
    local sideScale=1+0.004*inhale
    local centerY=6.25
    local sections={{1032,1190},{2070,2225}}
    for _,range in ipairs(sections) do
      for i=range[1],range[2] do
        local v=result[i]
        if v then
          v[1]=v[1]*sideScale
          v[2]=centerY+(v[2]-centerY)*chestScale
          v[3]=v[3]*sideScale
        end
      end
    end
  end
  return result
end

local function shade(value,kind)
  local l=math.max(0.5,math.min(1,value or 1))
  if kind=='smooth' then return l end
  if kind=='toon' then return l>0.77 and 1 or 0.7 end
  if kind=='toon_cel' then return l>0.83 and 1 or l>0.66 and 0.83 or 0.65 end
  if kind=='low_poly' then return l>0.7 and 0.9 or 0.7 end
  return math.floor(l*5+0.5)/5
end

-- Test44: queue each model's *actual animated GLB mesh* once, then draw
-- behind-wall silhouettes using the host voxel depth buffer before drawing
-- normal visible models. The 2D sprite atlas is never used for silhouettes.
function NPC.draw(send,style,enableSilhouettes,playerOpacity)
  if not enabled then return end
  love.graphics.setDepthMode('lequal',true)
  love.graphics.setColor(1,1,1,1)
  send('uTerrain',0)
  send('uLit',0)
  send('uActors',1)
  send('uEdge',0)
  send('uCutout',0.12)
  send('uOrigin',{0,0})
  send('uSize',{1,1})
  local queue={}
  for _,o in ipairs(visible) do
    local cache=instances[o.id]
    local a=o.asset
    if not cache or cache.key~=o.key then
      if cache and cache.mesh and cache.mesh.release then pcall(cache.mesh.release,cache.mesh) end
      if cache and cache.parts and Ranch then Ranch.releaseCache(cache) end
      cache={key=o.key}
      instances[o.id]=cache
    end
    local ok,err=pcall(function()
      if a.ranch then
        -- Ranch decorative Pokemon keep their original model draw path.
        queue[#queue+1]={o=o,cache=cache,ranch=true}
      else
        local position=poseFor(o)
        local theta=o.heading or (({up=math.pi,down=0,left=-math.pi/2,right=math.pi/2})[tostring(o.facing):lower()] or 0)
        if o.pose=='lie' then
          -- GFX 34 only: face-up lying Old Man, 90 degrees clockwise.
          theta=theta-math.pi/2
        end
        local cs,sn=math.cos(theta),math.sin(theta)
        local sc=o.scale or 1
        local sleepS,sleepC,sleepFloor
        if o.sleepTilt then
          sleepS,sleepC=math.sin(o.sleepTilt),math.cos(o.sleepTilt)
          sleepFloor=math.huge
          for _,v in ipairs(a.base) do
            sleepFloor=math.min(sleepFloor,(v[2]-a.midHeight)*sleepC+v[3]*sleepS)
          end
        end
        local shadeR,shadeG,shadeB=o.lr or 1,o.lg or 1,o.lb or 1
        local vertices={}
        local smooth=a.surfSmooth
        -- All surfaces are deformed by the original animator first. For
        -- surf, derive each subdivided position from that one pose, so the
        -- rider and the mount can still use their authored bone animation.
        local original=position or a.base
        local drawRows=smooth and smooth.vertices or a.base
        for i,v in ipairs(drawRows) do
          local x,y,z,u,vv,lit
          if smooth then
            x,y,z=0,0,0
            for _,weight in ipairs(v.weights) do
              local p=original[weight[1]]
              local w=weight[2]
              x=x+p[1]*w; y=y+p[2]*w; z=z+p[3]*w
            end
            u,vv,lit=v.u,v.v,v.shade
          else
            local p=original[i]
            x,y,z=p[1],p[2],p[3]
            u,vv,lit=v[4],v[5],v[6]
          end
          local sx,sy,up
          if o.pose=='lie' then
            sx=-x*sc
            sy=(y-(a.midHeight or 7))*sc
            up=(z-(a.minDepth or -4))*sc
          else
            sx,sy,up=x*sc,z*sc,y*sc
            if sleepS then
              local h=y-a.midHeight
              sy=(z*sleepC-h*sleepS)*sc
              up=(h*sleepC+z*sleepS-sleepFloor)*sc*(1+(o.sleepBreath or 0))
            end
          end
          local lx=shade(lit,style)
          -- RED bike was exported with the lowest tyre 3.98 model units
          -- above its root. Keep the native player feet on the terrain and
          -- lower only this mesh so the wheel actually touches the ground.
          local bikeLift=(o.key=='red_cycling' and a.bikeWheels)
            and (a.bikeGroundLift or 0)*sc or 0
          -- RED_SURF extends below its GLB origin unlike LEAF_SURF.
          -- Rest it on the actual water surface, not halfway through it.
          local surfLift=(o.key=='red_surf')
            and math.max(0,-(a.minHeight or 0))*sc+0.5 or 0
          vertices[i]={o.x+sx*cs+sy*sn,o.y-sx*sn+sy*cs,
            o.z+up-bikeLift+surfLift,
            u,vv,0,0,shadeR*lx,shadeG*lx,shadeB*lx,o.storyAlpha or 1}
        end
        if not cache.mesh then
          cache.mesh=love.graphics.newMesh(Scene.FORMAT,vertices,'triangles','dynamic')
          cache.mesh:setVertexMap(smooth and smooth.indices or a.indices)
        else
          cache.mesh:setVertices(vertices)
        end
        queue[#queue+1]={o=o,cache=cache,mesh=cache.mesh,tex=a.tex}
      end
    end)
    if not ok then
      disabledAssets[o.key]=true
      assets[o.key]=false
      if cache and cache.mesh and cache.mesh.release then pcall(cache.mesh.release,cache.mesh) end
      instances[o.id]=nil
      warnOnce('renderfail:'..o.key,
        '3D asset '..o.key..' failed: '..tostring(err)..'; native 2D character remains hidden')
    end
  end

  -- Depth GREATER: draw only 3D fragments physically hidden behind terrain.
  -- Draw before the normal GLB pass so self-occlusion never creates ghost
  -- outlines. Disable depth writes: the terrain's depth stays authoritative.
  if enableSilhouettes then
    local ok,err=pcall(function()
      love.graphics.setDepthMode('greater',false)
      love.graphics.setBlendMode('alpha','alphamultiply')
      local playerOnly=playerOpacity~=nil
      send('uSilhouette',playerOnly and {0.73,0.82,0.94,playerOpacity}
        or {0.57,0.69,0.89,0.31})
      for _,q in ipairs(queue) do
        -- Clean World: only the live player, using the exact same posed mesh
        -- as the visible pass. Before normal model depth writes, not after.
        -- Older hosts retain their NPC-only silhouette behavior.
        if (playerOnly and q.o.id=='player') or (not playerOnly and q.o.id~='player') then
          if q.mesh then
            send('uTex',q.tex)
            love.graphics.draw(q.mesh)
          elseif q.ranch and Ranch then
            Ranch.draw(q.o,send,Scene,q.cache,style)
          end
        end
      end
    end)
    -- Always restore the host shader uniform and depth mode, even on error.
    send('uSilhouette',{0,0,0,0})
    love.graphics.setDepthMode('lequal',true)
    if not ok then warnOnce('glb-silhouette', '3D silhouette pass failed: '..tostring(err)) end
  end

  -- Visible characters: original shaded GLB rendering, depth tested.
  -- The FireRed v33 adapter independently disables all native 2D actor billboards.
  for _,q in ipairs(queue) do
    local o,cache=q.o,q.cache
    local ok,err=pcall(function()
      if q.ranch then
        assert(Ranch and Ranch.draw(o,send,Scene,cache,style),'Ranch GPU draw failed')
      else
        send('uTex',q.tex)
        love.graphics.draw(q.mesh)
      end
    end)
    if not ok then
      disabledAssets[o.key]=true
      assets[o.key]=false
      if cache and cache.mesh and cache.mesh.release then pcall(cache.mesh.release,cache.mesh) end
      instances[o.id]=nil
      warnOnce('renderfail:'..o.key,
        '3D asset '..o.key..' failed: '..tostring(err)..'; native 2D character remains hidden')
    end
  end
  send('uActors',0)
end

function NPC.hasVisibleFly()
  for _,o in ipairs(visible) do
    if o.id=='fly_mount' then return true end
  end
  return false
end

function NPC.audit() return lastAudit end

return NPC
