-- Boot-only baked labels. No newFont/setFont or shared font-atlas mutation.
local mod=...
local g=love.graphics
local T={}
local atlas,quads=nil,{}
local rects={
  ["POKÉMON"] = {0,0,553,112},
  ["FIRERED 3D"] = {0,114,317,56},
  ["LEAFGREEN 3D"] = {0,172,403,56},
  ["PRESS START"] = {0,230,242,40},
  ["GAME FREAK  /  FRLG 3D"] = {0,272,303,29},
  ["CHOOSE YOUR TRAINER"] = {0,303,389,36},
  ["CHOOSE YOUR POKEMON"] = {0,341,413,36},
  ["PROF. OAK: Which trainer will you be?"] = {0,379,439,31},
  ["PROF. OAK: Choose your first partner Pokemon!"] = {0,412,550,31},
  ["PROF. OAK: Blue is your rival. Choose another trainer."] = {0,445,620,31},
  ["Red"] = {0,478,73,40},
  ["Green"] = {0,520,114,40},
  ["Blue / RIVAL"] = {0,562,222,42},
  ["Bulbasaur"] = {0,606,185,40},
  ["Squirtle"] = {0,648,144,45},
  ["Charmander"] = {0,695,228,40},
  ["LEFT / RIGHT   -   A: CONFIRM"] = {0,737,328,27},
  ["LEFT / RIGHT   -   A: CHOOSE   -   B: BACK"] = {0,766,459,27},
 }
function T.draw(str,y,x)
  local r=rects[str];if not r then return false end
  if not atlas then atlas=assert(mod.assets:image('selection/assets/textures/scene_labels.png'));atlas:setFilter('linear','linear') end
  local q=quads[str]
  if not q then local w,h=atlas:getDimensions();q=g.newQuad(r[1],r[2],r[3],r[4],w,h);quads[str]=q end
  g.draw(atlas,q,(x or 120)-r[3]/8,y,0,.25,.25)
  return true
end
return T
