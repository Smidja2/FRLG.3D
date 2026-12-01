local mod = ...
local ok,GV=pcall(require,'src.core.GameVersion')
if not ok or not GV or type(GV.get)~='function' then return end
local game=GV.get()
if game~='firered' and game~='leafgreen' then return end

local function run(path,...)
  local src=assert(mod:read(path),'missing '..path)
  return assert((loadstring or load)(src,'@'..mod.path..'/'..path))(...)
end
local function attach(name,fn)
  local success,result=pcall(fn)
  if not success then mod.log:error('%s: %s',name,tostring(result)) end
  return success,result
end
local success,ready=attach('3D Characters',function() return run('renderers/voxel_diorama_gen3/adapter.lua',mod) end)
if success and ready==true then
  attach('Overworld Battles',function() return run('battle/main.lua')(mod,true) end)
else
  mod.log:warn('Overworld Battles skipped: character adapter unavailable.')
end
attach('Character & Starter Selection',function() return run('selection/main.lua',mod) end)
