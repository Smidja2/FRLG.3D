-- FRLG trainer identity resolver. ROM trainer ID -> ROM portrait ID -> model.
-- Portrait numbers verified against engine constants/firered/trainer_classes.lua.
-- No changes to EventObjects, scripts, battle state, or collision.
local M={}
local byPic={
  [82]='youngster',
  [83]='bug_catcher',
  [84]='lass',
  [85]='sailor',
  [86]='jr_trainer_m',
  [87]='jr_trainer_f',
  [88]='nerd',
  [89]='nerd',
  [90]='hiker',
  [91]='biker_cycling',
  [92]='burglar',
  [93]='engineer',
  [94]='fisherman',
  [95]='swimmer_m',
  [96]='cueball',
  [97]='gambler',
  [98]='beauty',
  [99]='swimmer_f',
  [100]='psychic_m',
  [101]='biker',
  [102]='biker',
  [103]='cueball',
  [104]='birdkeeper',
  [105]='karate_minion',
  [106]='blue',
  [107]='scientist_m',
  [108]='giovanni',
  [109]='rocket_grunt_m',
  [110]='cooltrainer_m',
  [111]='cooltrainer_f',
  [112]='lorelei_compress_bottom_90_like_breathing',
  [113]='bruno',
  [114]='agatha_compress_bottom_90_like_breathing',
  [115]='lance',
  [116]='brock',
  [117]='misty',
  [118]='surge',
  [119]='erika',
  [120]='koga',
  [121]='blaine',
  [122]='sabrina',
  [123]='gentleman',
  [124]='blue',
  [125]='blue_champion',
  [126]='shaman',
  [132]='oak',
  [137]='rocket_grunt_f',
  [138]='psychic_f',
  [139]='lass',
  [140]='swimmer_f',
  [141]='cooltrainer_f',
  [142]='jr_trainer_m',
  [143]='jr_trainer_f',
  [144]='kimono_girl',
  [145]='hiker',
  [146]='beauty',
  [147]='lass',
}
local byClass={ [57]='youngster',[58]='bug_catcher',[59]='lass',[60]='sailor',[61]='jr_trainer_m',[62]='jr_trainer_f',[63]='nerd',[64]='nerd',[65]='hiker',[66]='biker_cycling',[67]='burglar',[68]='engineer',[69]='fisherman',[70]='swimmer_m',[71]='cueball',[72]='gambler',[73]='beauty',[74]='swimmer_f',[76]='biker',[77]='biker',[78]='cueball',[79]='birdkeeper',[80]='karate_minion',[81]='blue',[82]='scientist_m',[83]='giovanni',[88]='gentleman',[89]='blue',[90]='blue_champion',[91]='shaman',[99]='lass',[103]='kimono_girl',[104]='hiker',[105]='beauty',[106]='lass' }
-- Paired portraits describe two characters, not an individual. Keep each actor's sprite identity.
local pairPic={ [127]=true,[128]=true,[129]=true,[130]=true,[131]=true }
local pairClass={ [92]=true,[93]=true,[94]=true,[95]=true,[96]=true }
local cache={}
local scriptCache=setmetatable({}, {__mode="k"})
local function trainerId(eo,Engine)
  local d=eo.def or {}
  local id=tonumber(eo.trainerId or d.trainerId)
  if id and id>0 then return id end
  local scriptKey=eo.scriptKey or d.scriptKey
  if not scriptKey then return nil end
  local Space=Engine.get('src.core.game3.scripting.space')
  local list=Space and Space.bundle and Space.bundle.scripts and Space.bundle.scripts[scriptKey]
  if type(list)=='table' and scriptCache[list]~=nil then return scriptCache[list] or nil end
  local sight=Engine.get('src.core.game3.trainer_sight')
  if not sight or not sight.getTrainerId then return nil end
  -- Native resolver caches on its input; use a copy to avoid mutating gameplay.
  local tmp={def=d,scriptKey=eo.scriptKey,trainerType=eo.trainerType}
  local ok,v=pcall(sight.getTrainerId,tmp)
  if ok then
    id=tonumber(v);if not id or id<=0 then id=false end
    if type(list)=='table' then scriptCache[list]=id end
    return id or nil
  end
end
function M.reset() cache={};scriptCache=setmetatable({}, {__mode="k"}) end
function M.resolve(eo,gfx,base,Engine,index)
  -- Never reinterpret avatar, named story NPC, props, or decorative Pokemon.
  if not gfx or gfx<16 or gfx>62 or not Engine then return base end
  local tid=trainerId(eo,Engine)
  if not tid then return base end
  local row=cache[tid]
  if not row then
    local T=Engine.get('src.core.game3.scripting.trainers')
    if not T or not T.get then return base end
    local ok,v=pcall(T.get,tid)
    if not ok or type(v)~='table' then return base end
    row=v;cache[tid]=row
  end
  local pic,cls=tonumber(row.pic),tonumber(row.class)
  if pairPic[pic] or pairClass[cls] then return base end
  local key=byPic[pic] or byClass[cls]
  if key=='swimmer_m' and (gfx==36 or gfx==43) then key='swimmer_submerged_m' end
  if key=='swimmer_f' and gfx==44 then key='swimmer_submerged_f' end
  if key and index[key] then return key end
  return base
end
return M
