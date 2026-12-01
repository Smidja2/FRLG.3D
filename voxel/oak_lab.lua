local use=...
local Engine=use('engine')
local Lab={}
function Lab.matches(def,id)
  if not def then return false end
  for _,name in pairs({def.mapName,def.name,def.displayName,id,def.midLayout and def.midLayout.name,def.midLayout and def.midLayout.id}) do
    local n=tostring(name):upper():gsub('[^A-Z0-9]','')
    if n=='PALLETTOWNPROFESSOROAKSLAB' or n=='MAPPALLETTOWNPROFESSOROAKSLAB' or n=='PROFESSOROAKSLAB' or n=='OAKSLAB' or n=='LAYOUTPALLETTOWNPROFESSOROAKSLAB' or n=='PALLETTOWNPROFESSOROAKSLABLAYOUT' then return true end
  end
  local sp=Engine.get('src.core.game3.scripting.space')
  local events=sp and sp.bundle and sp.bundle.events
  local e=events and (events[id] or events[tostring(id)])
  if not e and events and sp.mapId~=nil and tostring(sp.mapId)==tostring(id) then e=events[sp.mapId] end
  local flags={}
  for _,o in ipairs(e and (e.objects or e.objectEvents) or {}) do
    local f=tonumber(o.flag or o.flagId)
    if (f==0x28 or f==0x29 or f==0x2A) and o.scriptKey then flags[f]=true end
  end
  return flags[0x28] and flags[0x29] and flags[0x2A] or false
end
-- Require the original native map dimensions before applying fixed art.
function Lab.custom(def,id)
  local l=def and def.midLayout
  return l and (l.trueWidth or l.width)==13 and (l.trueHeight or l.height)==14 and Lab.matches(def,id) or false
end
return Lab
