
local mod=...
local function localModule(path,...)
  local source=assert(mod:read('selection/'..path),'missing '..path)
  return assert((loadstring or load)(source,'@selection/'..path))(...)
end
local function install()
  local GV=require('src.core.GameVersion')
  local name=GV.get()
  if name~='firered' and name~='leafgreen' then return end
  local Scene=require('src.ui.game3.new_game_scene')
  local Audio=require('src.core.game3.audio')
  local SE=require('src.core.game3.se_ids')
  if Scene._frlgTurntableV7 then return end
  local show,handle=Scene.Task_OakSpeech_ShowGenderOptions,Scene.Task_OakSpeech_HandleGenderInput
  if type(show)~='function' or type(handle)~='function' then
    mod.log:warn('3D Selection: native gender task unavailable; using vanilla.');return
  end
  local okIntro,errIntro=pcall(localModule,'intro3d.lua',mod)
  if not okIntro then mod.log:warn('Intro 3D unavailable: %s',tostring(errIntro)) end
  local View=localModule('turntable.lua',mod,localModule)
  local Story=localModule('starter_story.lua',mod)
  local okRoute,errRoute=pcall(localModule,'route2_story.lua',mod)
  if not okRoute then mod.log:warn('Route 2 story unavailable: %s',tostring(errRoute)) end
  local okExpanded,errExpanded=pcall(localModule,'expanded_story.lua',mod)
  if not okExpanded then mod.log:warn('Expanded story unavailable: %s',tostring(errExpanded)) end
  local okHome,errHome=pcall(localModule,'home_story.lua',mod)
  if not okHome then mod.log:warn('Opening house story unavailable: %s',tostring(errHome)) end
  local okSevii,errSevii=pcall(localModule,'sevii_story.lua',mod)
  if not okSevii then mod.log:warn('Sevii Chronicles unavailable: %s',tostring(errSevii)) end
  local function warn(err) mod.log:warn('3D Selection fallback: %s',tostring(err)) end
  local function sound(id) if id then pcall(Audio.playSe,id) end end
  -- The carousel order is Bulbasaur / Squirtle / Charmander; the
  -- canonical story choice is Bulbasaur / Charmander / Squirtle.
  local crySpecies={1,4,7}
  local function stopCry(s)
    if s.cryPlaying and type(Audio.stopCry)=='function' then pcall(Audio.stopCry) end
    s.cryPlaying=false
  end
  local function playStarterCry(s,confirm)
    local choice=View.choice(s)
    local species=crySpecies[choice]
    if not species or type(Audio.playCry)~='function' then return end
    -- Don't double-play if A is pressed immediately after the preview.
    if confirm and s.lastCryChoice==choice and s.clock-(s.lastCryAt or -100)<0.8 then return end
    stopCry(s)
    local ok=pcall(Audio.playCry,species)
    if ok then
      s.cryPlaying=true;s.lastCryChoice=choice;s.lastCryAt=s.clock
    end
  end
  local function initialize(self)
    if self._frlgSelect or not self.win or not self.win.menu or self.win.menu.kind~='gender' then return end
    if self._frlgSelectFailed then return end
    local ok,state=pcall(View.new)
    if ok and state then self._frlgSelect=state else self._frlgSelectFailed=true;warn(state) end
  end
  Scene.Task_OakSpeech_ShowGenderOptions=function(self,t)
    Story.reset()
    local r=show(self,t)
    initialize(self)
    return r
  end
  Scene.Task_OakSpeech_HandleGenderInput=function(self,t)
    initialize(self)
    local s=self._frlgSelect
    if not s then return handle(self,t) end
    local p=self.input or {}
    View.step(s,1/59.7275)

    if s.mode=='trainer' then
      local delta=(p.left or p.up) and -1 or ((p.right or p.down) and 1 or 0)
      if delta~=0 then
        View.rotate(s,delta);sound(SE.SE_SELECT)
        return
      end
      if p.a then
        if s.index==3 then s.denied=0.65;sound(SE.SE_FAILURE or SE.SE_HELP_ERROR);return end
        if s.elapsed < s.duration then return end
        if s.starterElapsed < s.duration then return end
        s.mode='starter'; s.phaseTime=0; s.message='starter_intro'; s.messageTimer=0.9
        s.cryPending=true
        sound(SE.SE_SELECT)
        return
      end
    else
      local delta=(p.left or p.up) and -1 or ((p.right or p.down) and 1 or 0)
      if delta~=0 then
        stopCry(s);s.cryPending=true
        View.rotateStarter(s,delta);sound(SE.SE_SELECT)
        return
      end
      if p.b then
        stopCry(s);s.cryPending=false;s.lastCryChoice=nil
        View.backToTrainer(s); sound(SE.SE_SELECT)
        return
      end
      if p.a then
        if s.starterElapsed < s.duration then return end
        s.cryPending=false;playStarterCry(s,true)
        s.chosenStarter=View.choice(s)
        s.message='starter_chosen'; s.messageTimer=0.65
        self._frlgStarterChoice=s.chosenStarter
        Story.confirm(s.chosenStarter,s.index)
        self.win.menu.cursor=s.index-1
        self._frlgSelect=nil
        return handle(self,t)
      end
      -- Once per arrival, not once per frame; only the final destination
      -- cries when multiple directional inputs arrive during the rotation.
      if s.cryPending and s.starterElapsed>=s.duration then
        s.cryPending=false;playStarterCry(s,false)
      end
    end
  end
  local function currentSelection(game)
    if not game or game.phase~='boot' or not game.boot then return end
    local b=game.boot
    local scene=(b.custom and b.custom.newGame) or b.newGame
    if scene and scene._frlgSelect and scene.win and scene.win.menu and scene.win.menu.kind=='gender' then
      return scene
    end
  end
  mod.hooks:wrap('render.hud',function(next,game,viewport)
    local result=next(game,viewport)
    local scene=currentSelection(game)
    if not scene then return result end
    local g=love.graphics
    -- The host/OmniUI owns its font, shader and framebuffer. The selection
    -- scene is only an overlay and must return exactly the incoming state.
    local font=g.getFont and g.getFont() or nil
    local shader=g.getShader and g.getShader() or nil
    g.push('all')
    local ok,err=pcall(View.draw,scene._frlgSelect,viewport)
    g.pop()
    if font and g.getFont and g.setFont and g.getFont()~=font then g.setFont(font) end
    if g.getShader and g.setShader and g.getShader()~=shader then g.setShader(shader) end
    if not ok then
      stopCry(scene._frlgSelect)
      scene._frlgSelect=nil;scene._frlgSelectFailed=true;warn(err)
    end
    return result
  end,1000)
  Scene._frlgTurntableV7=true
  mod.log:info('FRLG 3D Selection V7: starter cries, shared stage and starter story attached')
end
local ok,err=pcall(install)
if not ok then mod.log:warn('3D Selection: %s',tostring(err)) end
