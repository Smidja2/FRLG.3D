-- The packed stage library is independent of native map collision and game state.
return function(mod)
 local index=assert((loadstring or load)(assert(mod:read('battle/stages/index.lua'))))()
 -- Compact only the larger standalone arenas. Models and native battle state
 -- retain their original scale; stage coordinates are transformed once at load.
 local stageScales={}
 for name,d in pairs(index) do
  local scale=d.radius>=192 and .70 or 1
  stageScales[name]=scale
  if scale~=1 then
   d.radius=d.radius*scale;d.terrain=d.terrain*scale
   for _,p in pairs(d.markers) do for i=1,3 do p[i]=p[i]*scale end end
   for _,p in ipairs(d.shore or {}) do p[1]=p[1]*scale;p[2]=p[2]*scale end
  end
 end
 local S={index=index};local cache,images={},{}
 local lg=love.graphics
 local format={{'VertexPosition','float',3},{'VertexTexCoord','float',2},{'BillOffset','float',2},{'VertexColor','byte',4}}
 local function image(name)
  if not images[name] then
   local f=love.filesystem.newFileData(assert(mod:read('battle/stages/tex/'..name)),name)
   local im=lg.newImage(f);im:setFilter('linear','linear');im:setWrap('clamp','clamp');images[name]=im
  end
  return images[name]
 end
 function S.load(name)
  if cache[name] then return cache[name] end
  local d=assert(index[name]);local batches={};local scale=stageScales[name]
  for _,b in ipairs(d.batches) do
   local raw=assert(mod:read('battle/stages/'..b.file))
   local nv,ni,k=love.data.unpack('<I4I4',raw);assert(#raw==8+20*nv+2*ni and ni%3==0)
   local rows,idx={},{};local c=b.color
   for i=1,nv do local x,y,z,u,v;x,y,z,u,v,k=love.data.unpack('<fffff',raw,k);rows[i]={x*scale,y*scale,z*scale,u,v,0,0,c[1],c[2],c[3],c[4]} end
   for i=1,ni do local v;v,k=love.data.unpack('<I2',raw,k);idx[i]=v+1;assert(idx[i]<=nv) end
   local mesh=lg.newMesh(format,rows,'triangles','static');mesh:setVertexMap(idx)
   batches[#batches+1]={mesh=mesh,tex=image(b.tex),water=b.water,cut=b.cut}
  end
  local result={info=d,batches=batches,mask=d.mask and image(d.mask)};cache[name]=result;return result
 end
 local aliases={
  {'VIRIDIANFOREST','Forest_Viridian'},{'BERRYFOREST','Berry_Forest'},{'PATTERNBUSH','Pattern_Bush'},{'MTMOON','Cave_Mt_Moon'},
  {'ROCKTUNNEL','Cave_Rock_Tunnel'},{'SEAFOAM','Cave_Seafoam'},{'CERULEANCAVE','Cave_Cerulean'},{'VICTORYROAD','Cave_Victory_Road'},
  {'DIGLETT','Cave_Diglett'},{'ICEFALLCAVE','Cave_Icefall'},{'LOSTCAVE','Cave_Lost'},{'ALTERINGCAVE','Cave_Altering'},
  {'SILPH','Silph_Co'},{'POKEMONTOWER','Pokemon_Tower'},{'ROCKETHIDEOUT','Rocket_Hideout'},{'POKEMONMANSION','Pokemon_Mansion'},
  {'POWERPLANT','Power_Plant'},{'SSANNEEXTERIOR','SS_Anne_Deck'},{'SSANNEDECK','SS_Anne_Deck'},{'SSANNE','SS_Anne_Interior'},{'OAKSLAB','Pokemon_Laboratory'},{'LABORATORY','Pokemon_Laboratory'},
  {'FIGHTINGDOJO','Fighting_Dojo'},{'SAFARIZONE','Safari_Zone'},{'ROCKETWAREHOUSE','Rocket_Warehouse'},{'TRAINERTOWER','Trainer_Tower'},
  {'TANOBY','Tanoby_Chambers'},{'SEVAULTCANYON','Sevault_Canyon'},{'BIRTHISLAND','Birth_Island'},
  {'PEWTERCITYGYM','Gym_Pewter'},{'CERULEANCITYGYM','Gym_Cerulean'},{'VERMILIONCITYGYM','Gym_Vermilion'},
  {'CELADONCITYGYM','Gym_Celadon'},{'FUCHSIACITYGYM','Gym_Fuchsia'},{'SAFFRONCITYGYM','Gym_Saffron'},{'CINNABARISLANDGYM','Gym_Cinnabar'},{'VIRIDIANCITYGYM','Gym_Viridian'},
  {'LORELEI','Elite4_Lorelei'},{'BRUNO','Elite4_Bruno'},{'AGATHA','Elite4_Agatha'},{'LANCE','Elite4_Lance'},{'CHAMPION','Champion_Indigo'},
  {'ROUTE16','Cycling_Road'},{'ROUTE17','Cycling_Road'},{'ROUTE18','Cycling_Road'},{'ROUTE19','Sea_Land_Bridge'},{'ROUTE20','Sea_Land_Bridge'},{'ROUTE21','Sea_Land_Bridge'},
 }
 local gyms={pewter='Gym_Pewter',cerulean='Gym_Cerulean',vermilion='Gym_Vermilion',celadon='Gym_Celadon',fuchsia='Gym_Fuchsia',saffron='Gym_Saffron',cinnabar='Gym_Cinnabar',viridian='Gym_Viridian',lorelei='Elite4_Lorelei',bruno='Elite4_Bruno',agatha='Elite4_Agatha',lance='Elite4_Lance',champion='Champion_Indigo'}
 function S.select(def,id,wet,interior,lab,gym,recognizedName)
  def=def or {};local l=def.midLayout or {};local t=tonumber(def.mapType)
  if lab then return 'Pokemon_Laboratory' end
  if gym and gyms[gym] then return gyms[gym] end
  for _,n in pairs({def.mapName,def.name,def.displayName,def.layoutName,l.name,l.layoutName,id,recognizedName}) do
   local k=tostring(n):upper():gsub('[^A-Z0-9]','')
   if k:find('MTEMBER',1,true) then return t==4 and 'Cave_Mt_Ember' or 'Mt_Ember' end
   if k:find('NAVELROCK',1,true) then return t==4 and 'Cave_Navel_Rock' or 'Navel_Rock' end
   -- Water on inland routes uses a fresh water arena, never the sea shader.
   for _,q in ipairs(aliases) do if k:find(q[1],1,true) then
    if wet and q[2]=='Sea_Land_Bridge' then return q[2] end
    if wet and q[2]=='Cave_Seafoam' then return 'Cave_Icefall' end
    if wet and q[2]=='Cave_Cerulean' then return 'Freshwater_Pond' end
    return q[2]
   end end
  end
  if t==6 or (wet and t==5) then return 'Sea_Land_Bridge' end
  if wet then return 'Freshwater_Pond' end
  if t==4 then return 'Cave_Rock_Tunnel' end
  if interior or t==8 or t==9 then return 'Generic_Building' end
  if t==1 or t==2 then return 'City_Street' end
  return 'Grass_Route'
 end
 local function inside(poly,x,y)
  if not poly or #poly<3 then return true end
  local hit=false;local j=#poly
  for i=1,#poly do local a,b=poly[i],poly[j];if (a[2]>y)~=(b[2]>y) and x<(b[1]-a[1])*(y-a[2])/(b[2]-a[2])+a[1] then hit=not hit end;j=i end
  return hit
 end
 local function pt(v) return {x=v[1],y=v[2],z=v[3]} end
 local function set(list) local t={};for _,n in ipairs(list) do t[n]=true end;return t end
 -- Physical locomotion, not elemental typing. Unlisted species use land.
 local aquatic=set({72,73,90,91,98,99,116,117,118,119,120,121,129,130,131,170,171,211,223,224,226,230,318,319,320,321,339,340,349,350,366,367,368,369,370,382})
 local aerial=set({6,12,15,16,17,18,21,22,41,42,49,81,82,92,93,94,109,110,142,144,145,146,149,151,163,164,165,166,169,177,178,187,188,189,193,198,200,201,207,225,227,249,250,251,267,269,276,277,278,279,284,291,292,329,330,333,334,337,338,343,344,353,354,355,356,358,373,380,381,384,385,386})
 function S.arena(name,double)
  local d=assert(index[name]);local m=d.markers;local ar={stage=name,info=d,left=pt(m.PLAYER_TRAINER),right=pt(m.ENEMY_TRAINER),center={x=0,y=0},dx=1,dy=0,home={pt(m.PLAYER_POKEMON),pt(m.ENEMY_POKEMON)}}
  ar.span=ar.right.x-ar.left.x;ar.compact=false
  local mixed=m.PLAYER_POKEMON_WATER~=nil and #d.shore>=3
  function ar.legal(x,y) return x*x+y*y<=(d.radius*.91)^2 end
  function ar:inside(x,y) return self.legal(x,y) end
  function ar.land(x,y) return #d.shore<3 or inside(d.shore,x,y) end
  function ar.ground(x,y) return ar.land(x,y) and ar.left.z or 0 end
  function ar.class(id) return aerial[id] and 'air' or aquatic[id] and 'water' or 'land' end
  function ar.spawn(i,id)
   local prefix=i%2==1 and 'PLAYER_POKEMON' or 'ENEMY_POKEMON';local class=ar.class(id);local key=prefix
   if class=='water' and mixed then key=prefix..'_WATER'..(i>2 and '_ALT' or '') end
   local p=pt(m[key] or m[prefix]);if double and not(class=='water' and mixed) then p.y=p.y+(i>2 and -16 or 16) end
   if class=='land' and not ar.land(p.x,p.y) then p=pt(m[prefix]) end
   return p,class
  end
  function ar.allowed(mo,x,y)
   if not ar.legal(x,y) then return false end
   if mo.locomotion=='air' or (mo.locomotion=='water' and not mixed) then return true end
   -- Land stays on the deck/sand. Aquatic movement stays on a connected water flank.
   if mixed and mo.locomotion=='water' then return not ar.land(x,y) end
   return ar.land(x,y)
  end
  function ar.altitude(mo) if mo.locomotion=='air' then return math.max(10,math.min(28,(mo.bodyHeight or 16)*.65)) end;if mo.locomotion=='water' and not mixed then return 5 end;return 0 end
  if double then ar.home[3]=ar.spawn(3,0);ar.home[4]=ar.spawn(4,0);ar.home[1]=ar.spawn(1,0);ar.home[2]=ar.spawn(2,0) end
  return ar
 end
 return S
end
