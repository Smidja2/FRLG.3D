return function(mod)
  local ok,GV=pcall(require,'src.core.GameVersion')
  if not ok or not GV or type(GV.get)~='function' then return end
  local game=GV.get()
  if game~='firered' and game~='leafgreen' then return end
  mod.options:define({
    {key="indoorCamera",label="INDOOR CAMERA",type="choice",default="thirdperson",choices={{"THIRD PERSON","thirdperson"},{"CINEMATIC / FIXED","cinematic"}}},
    {key="battleEnvironment",label="BATTLE ENVIRONMENT",type="choice",default="overworld",choices={{"OVERWORLD BATTLE","overworld"},{"3D BATTLE SCENE","stage"}}},
    {key="battleCinematic",label="BATTLE CINEMATICS",type="choice",default="on",choices={{"ON","on"},{"OFF","off"}}},
{ key = "quality", label = "RENDER QUALITY", type = "choice", default = "auto",
      choices = { { "AUTO", "auto" }, { "ULTRA", "ultra" }, { "HIGH", "high" }, { "BALANCED", "balanced" }, { "LOW", "potato" } } },
    { key = "daynight", label = "DAY/NIGHT", type = "choice", default = "game",
      choices = { { "GAME CLOCK", "game" }, { "DEVICE CLOCK", "device" }, { "ALWAYS DAY", "noon" }, { "ALWAYS NIGHT", "night" } } },
    { key = "fogRange", label = "DISTANCE FOG", type = "choice", default = "normal",
      choices = { { "OFF", "off" }, { "VERY NEAR", "verynear" }, { "NEAR", "near" }, { "NORMAL", "normal" }, { "FAR", "far" }, { "VERY FAR", "veryfar" }, { "EXTREME", "extreme" } } },
    { key = "ditherLevel", label = "N64 DITHERING (DESKTOP)", type = "choice", default = "medium",
      choices = { { "OFF", "off" }, { "LIGHT", "light" }, { "MEDIUM", "medium" }, { "STRONG", "strong" } } },
    { key = "crt", label = "CRT EFFECT", type = "choice", default = "light",
      choices = { { "OFF", "off" }, { "LIGHT", "light" }, { "MEDIUM", "medium" }, { "STRONG", "strong" } } },
    { key = "fireflies", label = "FIREFLIES", type = "choice", default = "medium",
      choices = { { "OFF", "off" }, { "LOW", "low" }, { "MEDIUM", "medium" }, { "HIGH", "high" } } },
{key='render_style',type='choice',label='3D CHARACTER SHADING',default='n64',
   choices={{'N64','n64'},{'TOON','toon'},{'TOON CEL','toon_cel'},
            {'SMOOTH','smooth'},{'LOW POLY','low_poly'}}},
  {key='player_model_scale',type='choice',label='PLAYER SIZE',default='1.0',
   choices={{'1.0X','1.0'},{'1.1X','1.1'},{'1.2X','1.2'},
            {'1.3X','1.3'},{'1.5X','1.5'},{'2.0X','2.0'}}},
  {key='npc_model_scale',type='choice',label='NPC SIZE',default='1.0',
   choices={{'1.0X','1.0'},{'1.1X','1.1'},{'1.2X','1.2'},
            {'1.3X','1.3'},{'1.5X','1.5'},{'2.0X','2.0'}}},
  {key='npc_draw_distance',type='choice',label='RENDER VIEW RANGE',default='12',
   choices={{'8 CELLS','8'},{'12 CELLS','12'},{'16 CELLS','16'},
            {'24 CELLS','24'},{'UNLIMITED','off'}}}
})
  local function run(path,...)
    local source=assert(mod:read(path),'missing '..path)
    return assert((loadstring or load)(source,'@'..mod.path..'/'..path))(...)
  end
  run('world_main.lua')(mod)
  assert(type(mod.exports.setNPCActorDraw)=='function' and type(mod.exports.setBattleView)=='function','FireRed 3D world exports unavailable')
  run('gameplay_main.lua',mod)
end
