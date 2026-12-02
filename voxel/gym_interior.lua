-- Approved GLB geometry packed at native tile scale; live puzzle cells override static geometry.
-- No collision or event edits.
local use=...
local G={}
local Placements=use("environment_placements")
local specs={
 {'PEWTERCITYGYM',13,16,'stone',6,2},
 {'CERULEANCITYGYM',17,20,'pool',7,5},
 {'VERMILIONCITYGYM',11,21,'metal',9,6},
 {'CELADONCITYGYM',13,20,'garden',10,16},
 {'FUCHSIACITYGYM',15,23,'dojo',11,3},
 {'SAFFRONCITYGYM',29,25,'psychic',14,3},
 {'CINNABARISLANDGYM',30,25,'fire',12,0},
 {'VIRIDIANCITYGYM',20,24,'earth',5,1},
}
local reader
function G.setReader(fn) reader=fn end
local assets={
  ["pewter"]={{0,0,640},{6,0,661},{11,0,646},{1,2,657},{10,3,669},{1,5,689},{5,5,684},{7,6,694},{0,12,656},{12,12,663},{5,14,643},{7,3,667}},
  ["cerulean"]={{0,0,678},{8,0,660},{15,0,647},{1,2,661},{15,3,671},{7,5,688},{9,6,677},{4,7,689},{12,7,674},{7,8,691},{4,10,673},{9,10,709}},
  ["vermilion"]={{0,0,648},{5,0,714},{10,0,655},{4,2,685},{6,3,695},{4,19,674},{7,1,672},{2,1,713},{9,2,643},{0,3,656},{10,4,663},{0,18,642}},
  ["celadon"]={{0,0,656},{6,0,691},{11,0,658},{1,2,673},{10,2,648},{6,6,695},{1,10,699},{5,11,670},{10,11,682},{1,15,668},{5,18,688},{7,9,685}},
  ["fuchsia"]={{7,0,671},{6,12,643},{8,13,653},{6,21,656},{8,22,668},{4,0,647},{10,0,647},{4,18,648},{10,18,648},{0,0,646},{13,0,665},{2,1,673}},
  ["saffron"]={{14,7,685},{12,10,664},{15,10,667},{13,12,681},{16,12,684},{13,23,645},{15,24,655},{12,19,662},{16,19,662},{9,22,661},{19,22,661},{9,7,660}},
  ["cinnabar"]={{3,0,722},{10,0,707},{12,1,717},{4,3,681},{6,4,691},{21,4,703},{10,22,642},{24,23,684},{0,0,644},{29,0,644},{8,1,712},{15,1,712}},
  ["viridian"]={{2,0,723},{1,2,701},{3,3,719},{11,3,699},{7,6,720},{9,7,716},{14,10,705},{5,14,722},{5,17,650},{3,18,697},{16,22,682},{18,23,692}},
}
local assetNames={"pewter","cerulean","vermilion","celadon","fuchsia","saffron","cinnabar","viridian"}
for j,s in ipairs(specs) do s.asset=assetNames[j] end

-- Reusable native shop/center layout fingerprints (not map name guesses).
local services={
-- Celadon Department Store native layout fingerprints.
 {"CELADON_DEPARTMENT_1F",13,16,"department",10,0,asset="celadon_department_1f",anchors={{1,0,664},{2,0,643},{3,0,643},{4,0,643},{5,0,644},{6,0,645},{7,0,646},{8,0,647},{9,0,643},{10,0,671},{1,1,688},{2,1,864},{3,1,865},{4,1,651},{5,1,652},{7,1,654},{8,1,655},{9,1,651},{10,1,689},{1,2,688}}},
 {"CELADON_DEPARTMENT_2F",13,15,"department",10,1,asset="celadon_department_2f",anchors={{6,2,656},{1,7,704},{2,7,733},{7,7,792},{8,7,793},{10,7,792},{11,7,793},{0,8,754},{2,8,742},{7,8,800},{8,8,801},{10,8,800},{11,8,801},{0,9,747},{1,9,726},{2,9,750},{7,9,808},{8,9,809},{10,9,808},{11,9,809}}},
 {"CELADON_DEPARTMENT_3F",13,15,"department",10,2,asset="celadon_department_3f",anchors={{6,2,657},{0,4,719},{2,4,737},{10,4,685},{11,4,727},{12,4,727},{10,5,693},{11,5,735},{12,5,735},{2,6,704},{10,6,704},{12,6,743},{1,7,779},{2,7,780},{3,7,745},{4,7,779},{5,7,780},{6,7,746},{7,7,704},{8,7,744}}},
 {"CELADON_DEPARTMENT_4F",13,15,"department",10,3,asset="celadon_department_4f",anchors={{6,2,658},{2,4,687},{1,6,792},{2,6,793},{5,6,776},{7,6,778},{9,6,776},{10,6,761},{11,6,762},{1,7,800},{2,7,801},{3,7,701},{5,7,768},{6,7,769},{7,7,770},{8,7,701},{9,7,768},{10,7,769},{11,7,770},{12,7,701}}},
 {"CELADON_DEPARTMENT_5F",13,15,"department",10,4,asset="celadon_department_5f",anchors={{6,2,659},{2,7,742},{7,7,791},{8,7,791},{10,7,791},{11,7,791},{1,8,726},{2,8,750},{7,8,799},{8,8,799},{10,8,799},{11,8,799},{1,9,709},{3,9,708},{7,9,807},{8,9,807},{10,9,807},{11,9,807},{1,10,792},{2,10,793}}},
 {"CELADON_DEPARTMENT_ROOF",19,14,"department",10,5,asset="celadon_department_roof",anchors={{0,0,855},{1,0,855},{2,0,855},{3,0,855},{4,0,855},{5,0,855},{6,0,855},{7,0,855},{8,0,855},{9,0,855},{10,0,855},{11,0,855},{12,0,855},{13,0,814},{14,0,815},{15,0,815},{16,0,815},{17,0,847},{18,0,855},{0,1,824}}},
 {"CELADON_DEPARTMENT_ELEVATOR",5,7,"department",10,6,asset="celadon_department_elevator",anchors={{0,0,747},{1,0,744},{2,0,744},{3,0,744},{4,0,748},{0,1,755},{1,1,752},{2,1,752},{3,1,752},{4,1,756},{0,2,763},{1,2,760},{2,2,760},{3,2,760},{4,2,764},{0,3,749},{1,3,750},{2,3,750},{3,3,750},{4,3,750}}},

-- Pokemon Tower and Silph Co. native fingerprints.
 {"POKEMON_TOWER_1F",24,20,"tower",1,88,asset="pokemon_tower_1f",anchors={{20,7,718},{18,8,660},{19,9,662},{18,10,668},{20,10,684},{15,11,713},{18,12,723},{15,13,724},{15,16,720},{10,18,692},{12,18,647},{11,19,27},{16,12,722},{20,12,722},{2,9,645},{17,11,714},{19,11,714},{4,9,642},{3,10,642},{2,11,645}}},
 {"POKEMON_TOWER_2F",24,20,"tower",1,89,asset="pokemon_tower_2f",anchors={{2,8,726},{18,12,737},{5,5,659},{20,12,661},{7,3,728},{15,7,657},{9,8,657},{7,13,657},{3,14,657},{11,14,657},{17,14,657},{3,9,700},{2,10,707},{3,11,716},{9,2,729},{13,2,728},{6,4,728},{20,8,728},{7,7,657},{10,7,657}}},
 {"POKEMON_TOWER_3F",24,20,"tower",1,90,asset="pokemon_tower_3f",anchors={{2,12,738},{4,12,736},{7,3,729},{6,6,657},{8,6,657},{11,6,657},{15,6,657},{18,6,657},{11,9,657},{6,11,657},{16,11,657},{20,12,657},{13,13,657},{5,15,657},{17,15,657},{20,8,703},{2,9,702},{4,9,679},{18,9,660},{3,10,686}}},
 {"POKEMON_TOWER_4F",24,20,"tower",1,91,asset="pokemon_tower_4f",anchors={{2,8,730},{18,12,739},{20,12,740},{16,4,728},{10,5,657},{12,5,657},{10,8,657},{11,15,657},{7,16,657},{12,16,657},{4,6,642},{3,9,700},{2,10,707},{3,11,716},{18,5,728},{20,8,728},{14,4,657},{8,5,657},{16,6,657},{6,7,657}}},
 {"POKEMON_TOWER_5F",24,20,"tower",1,92,asset="pokemon_tower_5f",anchors={{10,8,665},{12,9,675},{10,10,681},{9,4,657},{13,4,657},{15,5,657},{17,5,657},{5,8,657},{16,8,657},{5,11,657},{13,11,657},{10,12,657},{17,13,657},{8,15,657},{15,15,657},{19,12,642},{20,8,703},{2,9,702},{4,9,679},{18,9,660}}},
 {"POKEMON_TOWER_6F",24,20,"tower",1,93,asset="pokemon_tower_6f",anchors={{9,14,691},{10,15,700},{9,16,707},{10,17,716},{19,6,728},{9,5,657},{14,5,657},{17,7,657},{13,8,657},{2,9,657},{10,11,657},{12,11,657},{15,12,657},{18,12,657},{3,13,657},{19,14,657},{14,16,657},{19,8,642},{9,2,729},{4,5,729}}},
 {"POKEMON_TOWER_7F",24,20,"tower",1,94,asset="pokemon_tower_7f",anchors={{9,2,710},{13,2,734},{10,5,654},{9,15,677},{11,15,679},{10,16,686},{9,17,693},{11,17,695},{9,4,727},{13,4,727},{2,9,659},{3,7,732},{2,11,732},{7,4,733},{5,5,733},{14,5,733},{4,6,733},{18,9,657},{20,9,657},{19,10,657}}},
 {"SILPH_CO_1F",36,22,"silph",1,47,asset="silph_co_1f",anchors={{29,0,648},{34,0,652},{30,1,625},{32,1,848},{15,2,862},{29,2,830},{33,2,857},{6,3,868},{16,3,871},{31,3,937},{34,3,839},{6,6,884},{0,7,872},{6,8,882},{7,20,938},{8,21,27},{2,2,861},{12,2,861},{5,5,786},{14,10,990}}},
 {"SILPH_CO_2F",36,22,"silph",1,48,asset="silph_co_2f",anchors={{11,7,668},{11,15,893},{11,17,894},{31,19,698},{4,2,861},{18,2,862},{19,3,871},{8,4,153},{26,12,825},{30,13,862},{13,14,826},{31,14,871},{34,14,891},{8,15,861},{26,15,831},{35,15,900},{0,16,892},{27,16,838},{1,17,899},{29,17,888}}},
 {"SILPH_CO_3F",36,22,"silph",1,49,asset="silph_co_3f",anchors={{32,11,888},{34,11,890},{32,13,707},{33,14,897},{9,2,862},{10,3,871},{0,8,893},{18,8,893},{32,8,906},{34,8,906},{1,9,892},{19,9,892},{33,9,909},{35,9,909},{0,10,894},{11,10,846},{18,10,894},{5,11,877},{7,11,879},{15,11,877}}},
 {"SILPH_CO_4F",36,22,"silph",1,50,asset="silph_co_4f",anchors={{13,5,877},{16,5,879},{13,7,803},{15,7,904},{16,8,887},{24,8,825},{32,9,906},{33,10,909},{32,11,910},{2,12,793},{11,12,891},{12,13,900},{12,2,895},{14,6,796},{4,9,916},{28,9,895},{34,9,893},{10,10,664},{35,10,901},{34,11,894}}},
 {"SILPH_CO_5F",36,22,"silph",1,51,asset="silph_co_5f",anchors={{13,2,861},{16,10,892},{25,10,888},{28,12,699},{30,13,920},{1,17,153},{3,19,915},{23,7,862},{24,8,871},{14,10,891},{28,10,918},{15,11,899},{31,11,855},{13,12,846},{25,14,918},{13,15,846},{6,17,855},{12,17,664},{19,17,664},{20,18,862}}},
 {"SILPH_CO_6F",31,19,"silph",1,52,asset="silph_co_6f",anchors={{25,0,617},{12,1,618},{28,1,623},{9,2,861},{13,2,627},{19,2,832},{21,2,833},{27,2,630},{12,3,634},{14,3,636},{26,3,637},{28,3,639},{15,7,892},{17,9,888},{17,11,699},{24,11,698},{2,13,153},{17,13,896},{24,13,898},{12,14,664}}},
 {"SILPH_CO_7F",31,19,"silph",1,53,asset="silph_co_7f",anchors={{20,0,617},{17,1,852},{28,1,848},{18,2,851},{22,2,832},{24,2,833},{29,2,857},{12,3,868},{17,3,858},{19,3,860},{27,3,937},{18,4,827},{3,5,888},{5,5,890},{8,5,872},{12,5,883},{4,6,697},{20,6,825},{16,7,826},{28,9,948}}},
 {"SILPH_CO_8F",31,19,"silph",1,54,asset="silph_co_8f",anchors={{27,0,617},{14,1,618},{30,1,623},{15,2,627},{21,2,832},{23,2,833},{29,2,630},{9,3,891},{14,3,634},{16,3,636},{28,3,637},{30,3,639},{10,4,900},{1,5,888},{3,5,890},{3,8,708},{19,8,921},{21,8,923},{23,8,954},{20,9,930}}},
 {"SILPH_CO_9F",31,19,"silph",1,55,asset="silph_co_9f",anchors={{17,0,617},{14,1,852},{19,1,848},{15,2,851},{20,2,857},{23,2,832},{25,2,833},{14,3,858},{16,3,860},{18,3,937},{29,11,928},{0,16,921},{3,16,924},{1,17,930},{4,17,955},{3,2,861},{7,2,861},{4,7,847},{7,9,835},{10,9,842}}},
 {"SILPH_CO_10F",17,19,"silph",1,56,asset="silph_co_10f",anchors={{7,0,617},{4,1,618},{10,1,623},{1,2,861},{3,2,830},{5,2,627},{9,2,630},{11,2,831},{13,2,834},{4,3,634},{6,3,636},{8,3,637},{10,3,639},{12,3,840},{14,3,841},{5,4,827},{7,5,825},{10,6,862},{11,7,871},{7,10,668}}},
 {"SILPH_CO_11F",17,20,"silph",1,57,asset="silph_co_11f",anchors={{8,0,617},{5,1,852},{6,2,851},{12,2,832},{14,2,833},{5,3,858},{7,3,860},{4,5,664},{14,5,826},{5,6,1007},{8,6,861},{10,6,863},{9,7,870},{5,8,1015},{8,8,925},{10,8,927},{7,10,933},{11,10,935},{9,11,942},{7,12,949}}},
 {"SILPH_CO_ELEVATOR",5,7,"silph",1,58,asset="silph_co_elevator",anchors={{0,0,747},{4,0,748},{0,2,763},{4,2,764},{1,5,765},{3,5,759},{2,6,27},{0,4,757},{4,4,751},{2,0,744},{1,1,752},{3,1,752},{2,2,760},{2,4,758},{1,3,750},{3,3,750}}},

-- Indigo Plateau lobby and Hall of Fame native map fingerprints.
 {"INDIGO_LOBBY",25,18,"league",-1,-1,asset="indigo_lobby",anchors={{0,0,672},{3,0,818},{5,0,820},{0,2,688},{2,2,866},{6,2,815},{8,3,832},{1,4,816},{1,6,817},{9,6,822},{10,7,823},{13,8,646},{17,8,645},{19,8,662}}},
 {"HALL_OF_FAME",11,13,"league",-1,-1,asset="hall_of_fame",anchors={{0,0,641},{2,0,643},{7,0,645},{10,0,647},{1,1,650},{3,1,652},{8,1,654},{0,2,657},{2,2,659},{7,2,661},{9,2,663},{1,3,689},{3,3,675},{10,3,691}}},

-- Native Elite Four and champion map fingerprints; dynamic gate tiles excluded.
 {"LORELEI",13,13,"league",-1,-1,asset="lorelei",anchors={{4,4,691},{8,4,693},{4,6,702},{8,6,703},{4,9,712},{8,9,714},{2,3,841},{10,3,841},{2,7,834},{10,7,834},{2,5,842},{10,5,842},{2,9,845},{10,9,845}}},
 {"BRUNO",13,13,"league",-1,-1,asset="bruno",anchors={{4,4,731},{8,4,733},{4,6,742},{8,6,743},{4,9,715},{8,9,717},{1,3,837},{3,3,838},{9,3,837},{11,3,838},{2,4,848},{10,4,848},{2,7,849},{10,7,849}}},
 {"AGATHA",13,13,"league",-1,-1,asset="agatha",anchors={{4,4,763},{8,4,765},{4,6,774},{8,6,775},{4,9,718},{8,9,673},{2,3,854},{10,3,854},{2,7,865},{10,7,865},{2,5,852},{10,5,852},{2,9,853},{10,9,853}}},
 {"LANCE",28,24,"league",-1,-1,asset="lance",anchors={{2,6,882},{10,6,883},{4,7,795},{8,7,797},{4,9,806},{8,9,807},{2,10,872},{10,10,873},{4,12,664},{8,12,672},{2,8,880},{10,8,881},{2,12,888},{10,12,889}}},
 {"CHAMPION",13,20,"league",-1,-1,asset="champion",anchors={{1,3,923},{10,3,922},{0,4,901},{2,4,928},{9,4,938},{11,4,917},{1,5,910},{3,5,944},{12,5,926},{2,6,969},{9,6,951},{11,6,971},{10,7,978},{2,10,993}}},

 {"POKEMART",11,9,"service",-1,-1,asset="pokemart",anchors={{0,0,656},{2,0,646},{7,0,658},{9,0,660},{1,1,693},{3,1,661},{8,1,667},{10,1,665},{0,2,672},{4,2,643},{7,2,674},{9,2,676},{1,3,681},{3,3,677}}},
 {"POKEMONCENTER_1F",15,10,"service",-1,-1,asset="pokemoncenter_1f",anchors={{0,0,672},{2,0,713},{7,0,646},{11,0,645},{13,0,663},{1,1,653},{3,1,716},{5,1,682},{8,1,655},{10,1,685},{12,1,670},{14,1,686},{0,2,688},{2,2,717}}},
 {"POKEMONCENTER_2F",15,10,"service",-1,-1,asset="pokemoncenter_2f",anchors={{0,0,672},{14,0,678},{0,2,730},{2,2,807},{4,2,886},{9,2,710},{13,2,743},{3,3,98},{8,3,870},{12,3,871},{14,3,801},{0,4,642},{4,4,872},{6,4,874}}},
 {"ONEISLAND_CENTER",19,11,"service",-1,-1,asset="oneisland_center",anchors={{0,0,672},{5,0,646},{9,0,645},{11,0,663},{18,0,678},{1,1,652},{3,1,682},{6,1,655},{8,1,685},{10,1,670},{12,1,840},{16,1,842},{0,2,688},{2,2,689}}},
}
local matched=setmetatable({}, {__mode="k"})
-- ROM-verified shared Sevii service rooms. The full metatile fingerprint protects against wrong building assignments.
local seviiService={
 ["31:2"]={11,9,2004122638,"pokemart"},
 ["31:3"]={15,10,321354591,"pokemoncenter_1f"},
 ["31:4"]={15,10,51618934,"pokemoncenter_2f"},
 ["32:0"]={19,11,249106080,"oneisland_center"},
 ["32:1"]={15,10,51618934,"pokemoncenter_2f"},
 ["33:2"]={15,10,321354591,"pokemoncenter_1f"},
 ["33:3"]={15,10,51618934,"pokemoncenter_2f"},
 ["34:1"]={15,10,321354591,"pokemoncenter_1f"},
 ["34:2"]={15,10,51618934,"pokemoncenter_2f"},
 ["34:3"]={11,9,2004122638,"pokemart"},
 ["35:1"]={15,10,321354591,"pokemoncenter_1f"},
 ["35:2"]={15,10,51618934,"pokemoncenter_2f"},
 ["35:7"]={11,9,2004122638,"pokemart"},
 ["36:0"]={15,10,321354591,"pokemoncenter_1f"},
 ["36:1"]={15,10,51618934,"pokemoncenter_2f"},
 ["37:0"]={15,10,321354591,"pokemoncenter_1f"},
 ["37:1"]={15,10,51618934,"pokemoncenter_2f"},
 ["37:4"]={11,9,2004122638,"pokemart"},
}
local seviiChecked=setmetatable({}, {__mode="k"})
local function norm(v) return tostring(v or ''):upper():gsub('[^A-Z0-9]',''):gsub('^MAP',''):gsub('^LAYOUT',''):gsub('^FRLG',''):gsub('^FIRERED',''):gsub('^LEAFGREEN',''):gsub('^FR',''):gsub('^LG',''):gsub('LAYOUT$','') end
function G.match(def,id)
 local l=def and def.midLayout
 if not l then return nil end
 local w,h=l.trueWidth or l.width,l.trueHeight or l.height
 -- Silph and Department elevators have the same layout, so resolve the
 -- native map identity before shared layout cache and generic fingerprints.
 if w==5 and h==7 then
  local bank,num=tostring(id):match('^(%d+)[:/,](%d+)$');local n=tonumber(id)
  local function isMap(a,b) return (tonumber(bank)==a and tonumber(num)==b) or (n and (n==a*256+b or n==b*256+a)) end
  local chosen=isMap(1,58) and 'silph_co_elevator' or isMap(10,6) and 'celadon_department_elevator' or nil
  if not chosen then for _,v in pairs({id,def.mapName,def.name,def.displayName}) do local k=norm(v);if k:find('ELEVATOR',1,true) then
   if k:find('SILPH',1,true) then chosen='silph_co_elevator' elseif k:find('DEPARTMENT',1,true) then chosen='celadon_department_elevator' end
  end end end
  if chosen and l.midAt then for _,s in ipairs(services) do if s.asset==chosen then
   local count=0;for _,q in ipairs(s.anchors) do if l:midAt(q[1],q[2])==q[3] then count=count+1 end end
   if count>=math.ceil(#s.anchors*.60) or isMap(s[5],s[6]) then matched[l]=s;return s end
  end end end
 end
 local cached=matched[l];if cached then return cached end
 local sb,sn=tostring(id):match('^(%d+)[:/,](%d+)$')
 local verified=sb and seviiService[sb..':'..sn]
 if verified and l.midAt and w==verified[1] and h==verified[2] then
  local cache=seviiChecked[l];local key=sb..':'..sn
  if not cache or cache.key~=key then
   local hash=17
   for y=0,h-1 do for x=0,w-1 do hash=(hash*131+l:midAt(x,y)+1)%2147483647 end end
   cache={key=key,ok=hash==verified[3]};seviiChecked[l]=cache
  end
  if cache.ok then for _,s in ipairs(services) do if s.asset==verified[4] then matched[l]=s;return s end end end
 end
 for _,s in ipairs(services) do
  if w==s[2] and h==s[3] and l.midAt then
   local count=0;for _,q in ipairs(s.anchors) do if l:midAt(q[1],q[2])==q[3] then count=count+1 end end
   if count>=#s.anchors-1 then matched[l]=s;return s end
  end
 end
 for _,s in ipairs(specs) do
  if w==s[2] and h==s[3] then
   for _,v in pairs({def.mapName,def.name,def.displayName,id,l.name,l.id,l.layoutName,def.layoutName}) do
    if norm(v)==s[1] then matched[l]=s;return s end
   end
   local a,b=tostring(id):match('^(%d+)[:/,](%d+)$')
   if tonumber(a)==s[5] and tonumber(b)==s[6] then matched[l]=s;return s end
   local n=tonumber(id)
   if n==s[5]*256+s[6] or n==s[6]*256+s[5] then matched[l]=s;return s end
   if l.midAt then
    local count=0;local aa=assets[s.asset]
    for _,q in ipairs(aa) do if l:midAt(q[1],q[2])==q[3] then count=count+1 end end
    if #aa>=8 and count>=#aa-1 then matched[l]=s;return s end
   end
  end
 end
end
function G.signature(p)
 local l=p.layout or p.def.midLayout;local w,h=l.trueWidth or l.width,l.trueHeight or l.height
 local t={}
 for y=0,h-1 do for x=0,w-1 do
  t[#t+1]=tostring(l:midAt(x,y))..':'..tostring(l.collAt and l:collAt(x,y) or 0)
 end end
 return table.concat(t,',')
end
-- Live tile art is retained on the floor (including warp pads, arrows, water,
-- switches and invisible walls). Low-poly bevels use a shared procedural paint
-- swatch and per-face baked lighting; no repeated GLB/texture in the ZIP.
local function fallbackMesh(p,s,data,tick,format)
 local w,h=s[2],s[3]; local W,H=w*16,h*16
 local aw,ah=W+32,math.max(H,32)
 local atlas=love.image.newImageData(aw,ah)
 atlas:paste(data,0,0,0,0,W,H)
 for y=0,31 do for x=0,31 do
  local a=.90+.052*math.sin(x*.63+y*.21)+.035*math.cos(y*.73-x*.23)+.015*math.sin(x*2.7+y*3.1)
  atlas:setPixel(W+x,y,a,a,a,1)
 end end
 local cells,walkMids,walkArt={},{},{}
 local function k(x,y) return y*w+x+1 end
 local function get(x,y) if x<0 or y<0 or x>=w or y>=h then return nil end return cells[k(x,y)] end
 for y=0,h-1 do for x=0,w-1 do
  local c=p.cell(x,y);local r,g,b,n,dark=0,0,0,0,0;local art={}
  for yy=2,14,4 do for xx=2,14,4 do
   local a,e,f=data:getPixel(x*16+xx,y*16+yy)
   art[#art+1]=math.floor(a*31+.5)*1024+math.floor(e*31+.5)*32+math.floor(f*31+.5)
   if math.max(a,e,f)<.10 then dark=dark+1 else r,g,b,n=r+a,g+e,b+f,n+1 end
  end end
  local q={c=c,r=r/math.max(1,n),g=g/math.max(1,n),b=b/math.max(1,n),void=dark>=15 and c.kind=='solid',solid=c.kind=='solid' and not c.warpTile and not c.warpDoor}
  q.art=table.concat(art,",");cells[k(x,y)]=q
  if not q.solid then if c.mid~=nil then walkMids[c.mid]=true end;walkArt[q.art]=true end
 end;tick() end
 for y=0,h-1 do for x=0,w-1 do
  local q=get(x,y)
  -- Same tile art as ordinary floor = hidden collision, not a visible wall.
  q.raise=q.solid and not q.void and not walkMids[q.c.mid] and not walkArt[q.art]
  -- Keep all known open/retracted Cinnabar gate tiles at floor level.
  if s[4]=='fire' and ({[0x281]=true,[0x282]=true,[0x289]=true,[0x2C7]=true,[0x2CF]=true,[0x2C6]=true,[0x2CE]=true,[0x2D1]=true})[q.c.mid] then q.raise=false end
 end end
 local v,i={},{}
 local function face(a,b,c,d,uv,tint,shade)
  local start=#v;local rgb=tint or {1,1,1};shade=shade or 1
  for j,pt in ipairs({a,b,c,d}) do
   local u=(j==1 or j==4) and uv[1] or uv[3];local vv=j<=2 and uv[2] or uv[4]
   v[#v+1]={pt[1],pt[2],pt[3],u,vv,0,0,math.min(1,rgb[1]*shade),math.min(1,rgb[2]*shade),math.min(1,rgb[3]*shade),1}
  end
  for _,j in ipairs({1,2,3,1,3,4}) do i[#i+1]=start+j end
 end
 local paint={(W+1)/aw,1/ah,(W+30)/aw,30/ah}
 local function ring(cx,cy,z,rx,ry,n,phase)
  local t={};for j=1,n do local a=phase+(j-1)*math.pi*2/n;t[j]={cx+math.cos(a)*rx,cy+math.sin(a)*ry,z} end;return t
 end
 local function prop(x,y,q,uv)
  local theme=s[4];local n=4;local height,rx,ry=11,7.75,7.75
  local near=0;for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do local a=get(x+d[1],y+d[2]);if a and a.raise then near=near+1 end end
  local edge=(x==0 or y<=1 or x==w-1 or y==h-1)
  local green=q.g>q.r*1.12 and q.g>q.b*1.08
  if not edge and theme=='stone' and near<=2 then n=7;height=13;rx=7.6;ry=7.6
  elseif not edge and theme=='garden' and green then n=8;height=15;rx=7.7;ry=7.7
  elseif not edge and theme=='metal' and near==0 then n=10;height=13;rx=6.6;ry=6.6
  elseif edge then height=(y==h-1 and 4 or 23)
  elseif theme=='pool' then height=8
  elseif theme=='dojo' then height=10
  elseif theme=='psychic' or theme=='fire' then height=15
  elseif theme=='earth' then height=13 end
  local phase=n==4 and math.pi/4 or 0
  if n==4 then rx=rx*math.sqrt(2);ry=ry*math.sqrt(2) end
  local cx,cy=x*16+8,y*16+8
  local bot=ring(cx,cy,0,rx,ry,n,phase);local mid=ring(cx,cy,height-2,rx,ry,n,phase)
  local top=ring(cx,cy,height,rx*.82,ry*.82,n,phase)
  local rgb={math.max(.12,q.r),math.max(.12,q.g),math.max(.12,q.b)}
  for j=1,n do local z=j%n+1;local shade=.70+.19*(.5+.5*math.cos((j-.5)*math.pi*2/n+phase-2.1))
   face(bot[j],bot[z],mid[z],mid[j],paint,rgb,shade)
   face(mid[j],mid[z],top[z],top[j],paint,rgb,shade+.13)
  end
  if n==4 then
   -- Preserve original tile motif across the top of the bevel.
   face(top[3],top[4],top[1],top[2],uv,{1,1,1},.97)
  else
   local center={cx,cy,height+.5};for j=1,n do local z=j%n+1;face(center,top[j],top[z],center,paint,rgb,1.02) end
  end
 end
 for y=0,h-1 do for x=0,w-1 do
  local q=get(x,y);local X,Y=x*16,y*16
  local uv={(X+.35)/aw,(Y+.35)/ah,(X+15.65)/aw,(Y+15.65)/ah}
  if not q.void then
   local shade=1
   for _,d in ipairs({{-1,0},{0,-1}}) do local a=get(x+d[1],y+d[2]);if a and a.raise then shade=shade-.065 end end
   face({X,Y,0},{X+16,Y,0},{X+16,Y+16,0},{X,Y+16,0},uv,{1,1,1},shade)
   if q.raise then prop(x,y,q,uv) end
  end
 end;tick() end
 local tex=love.graphics.newImage(atlas);tex:setFilter('linear','linear');tex:setWrap('clamp','clamp');atlas:release()
 local mesh=love.graphics.newMesh(format,v,'triangles','static');mesh:setVertexMap(i)
 return {{kind='gymInterior',texture=tex,owner=tostring(p.mapId),mesh=mesh,x0=0,y0=0,x1=W,y1=H}},tex,#v,#i/3
end
-- One indexed mesh and one small atlas per room. Static vertices retain the approved
-- GLB colors. Tile groups permit live script changes without retaining old gates.
local function packedMesh(p,s,data,tick,format,roofOnly,sharedTex)
 if not reader then return nil end
 local raw=reader('interiors/gyms/'..s.asset..(roofOnly and '_roof' or '')..'.bin')
 raw=Placements.decode(raw,reader,tick)
 if type(raw)~='string' or #raw<16 or (raw:sub(1,4)~='GYM1' and raw:sub(1,4)~='GYM2' and raw:sub(1,4)~='GYM3') then return nil end
 local function u16(k) local a,b=raw:byte(k,k+1);if not b then return nil end;return a+b*256 end
 local function i16(k) local v=u16(k);return v>=32768 and v-65536 or v end
 local version=raw:sub(1,4)
 local coord=version=='GYM1' and i16 or u16
 local heightCoord=version=='GYM3' and i16 or coord
 local w,h,nv,ng=u16(5),u16(7),u16(9),u16(11)
 local expected=u16(13)+65536*u16(15)
 if w~=s[2] or h~=s[3] or nv<3 or ng<1 or ng>w*h or #raw<16+w*h*2+nv*9+ng*4 then return nil end
 local layout=p.layout or p.def.midLayout;local changed={};local k=17
 for y=0,h-1 do for x=0,w-1 do
  local base=u16(k);k=k+2
  if layout:midAt(x,y)~=base then changed[y*w+x+1]=true end
 end end
 local W,H=w*16,h*16;local aw=W+4;local whU,whV=(W+2.5)/aw,1.5/H
 local v,i={},{}
 for n=1,nv do
  local r,g,b=raw:byte(k+6,k+8)
  v[n]={coord(k)/64,coord(k+2)/64,heightCoord(k+4)/64,whU,whV,0,0,r/255,g/255,b/255,1}
  k=k+9;if n%512==0 then tick() end
 end
 local stableService=s[4]=="service" or s.asset=="celadon_department_elevator" or s.asset=="silph_co_elevator"
 local total,seen=0,{}
 for g=1,ng do
  local cell,ni=u16(k),u16(k+2);k=k+4
  if not ni or cell<1 or cell>w*h or seen[cell] or ni%3~=0 or k+ni*2-1>#raw then return nil end
  seen[cell]=true;total=total+ni
  local keep=roofOnly or stableService or not changed[cell]
  for j=1,ni do
   local id=u16(k);k=k+2;if id<1 or id>nv then return nil end
   if keep then i[#i+1]=id end
  end
  if g%16==0 then tick() end
 end
 if k~=#raw+1 or total~=expected*3 then return nil end
 -- A changed native metatile owns the visual at that coordinate. In particular,
 -- a floor replacing an electric barrier or quiz gate cannot leave the old mesh.
 local function quad(a,b,c,d,uv,shade)
  local st=#v;for j,pt in ipairs({a,b,c,d}) do
   v[#v+1]={pt[1],pt[2],pt[3],(j==1 or j==4) and uv[1] or uv[3],j<=2 and uv[2] or uv[4],0,0,shade,shade,shade,1}
  end
  for _,j in ipairs({1,2,3,1,3,4}) do i[#i+1]=st+j end
 end
 if not roofOnly and not stableService then for cell in pairs(changed) do
  local x=(cell-1)%w;local y=math.floor((cell-1)/w);local X,Y=x*16,y*16
  local c=p.cell(x,y);local uv={(X+.35)/aw,(Y+.35)/H,(X+15.65)/aw,(Y+15.65)/H}
  -- The engine supplies the current native metatile and collision. Never add
  -- a wall to a walkable tile; invisible maze cells stay flat.
  local z=0.04
  if (s[4]=='metal' or s[4]=='fire' or s[4]=='silph') and c.kind=='solid' and not c.warpTile and not c.warpDoor then
   local openFire=s[4]=='fire' and ({[0x281]=true,[0x282]=true,[0x289]=true,[0x2C7]=true,[0x2CF]=true,[0x2C6]=true,[0x2CE]=true,[0x2D1]=true})[c.mid]
   if not openFire then z=12 end
  end
  local leagueGate = (s.asset=='lorelei' or s.asset=='bruno' or s.asset=='agatha' or s.asset=='lance' or s.asset=='champion') and ((x==6 and ((s.asset=='lance' and (y==4 or y==5 or y==13 or y==14)) or (s.asset~='lance' and (y==1 or y==2 or y==s[3]-2 or y==s[3]-1)))) or (s.asset=='lance' and x>=22 and x<=24 and y>=12 and y<=14))
  if leagueGate then
   -- Gate appearance comes from live native collision, never from the door sprite.
   local closed = c.kind=='solid' or (layout.collAt and layout:collAt(x,y)~=0)
   local u0,v0=(W+2.5)/aw,1.5/H
   uv={u0,v0,u0,v0};z=closed and 24 or .04
  end
  quad({X,Y,z},{X+16,Y,z},{X+16,Y+16,z},{X,Y+16,z},uv,leagueGate and .53 or 1)
  if z>1 then
   quad({X,Y,0},{X+16,Y,0},{X+16,Y,z},{X,Y,z},uv,.78)
   quad({X+16,Y,0},{X+16,Y+16,0},{X+16,Y+16,z},{X+16,Y,z},uv,.83)
   quad({X+16,Y+16,0},{X,Y+16,0},{X,Y+16,z},{X+16,Y+16,z},uv,.9)
   quad({X,Y+16,0},{X,Y,0},{X,Y,z},{X,Y+16,z},uv,.84)
  end
 end
 end
 local tex=sharedTex
 if not tex then
 local atlas=love.image.newImageData(aw,H);atlas:paste(data,0,0,0,0,W,H)
 for y=0,3 do for x=W,aw-1 do atlas:setPixel(x,y,1,1,1,1) end end
 tex=love.graphics.newImage(atlas);tex:setFilter('linear','linear');tex:setWrap('clamp','clamp');atlas:release()
 end
 local mesh=love.graphics.newMesh(format,v,'triangles','static');mesh:setVertexMap(i)
 return {{indoorRoof=roofOnly==true,kind='gymInteriorGLB',texture=tex,owner=tostring(p.mapId),mesh=mesh,x0=0,y0=0,x1=W,y1=H}},tex,#v,#i/3
end
function G.mesh(p,s,data,tick,format)
 local batches,tex,nv,tris=packedMesh(p,s,data,tick,format)
 if batches then
  if s[4]=='tower' then
   local rb,_,rv,rt=packedMesh(p,s,data,tick,format,true,tex)
   if rb then for _,b in ipairs(rb) do batches[#batches+1]=b end;nv=nv+rv;tris=tris+rt end
  end
  return batches,tex,nv,tris
 end
 return fallbackMesh(p,s,data,tick,format)
end
return G
