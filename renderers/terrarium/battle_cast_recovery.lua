-- RBY 3D NPC: Terrarium-only post-battle character-list recovery.
-- Terrarium's OverworldBattle.cullCast temporarily replaces state.entities
-- with { state.player }. If the battle returns without the matching restore,
-- the overworld renderer will correctly draw no NPCs. This guard preserves
-- the pre-battle list and reconciles it against the LIVE state.npcs list.
-- No battle/camera/terrain logic is changed.
local Recovery = {}

function Recovery.install(mod, battle)
  if not (type(battle)=="table" and type(battle.begin)=="function"
      and type(battle.finish)=="function") then return nil end
  if battle.__rbyNpcBattleCastRecovery then
    return battle.__rbyNpcBattleCastRecovery
  end

  local originalBegin, originalFinish = battle.begin, battle.finish
  local pending = nil
  local reportOnce = false

  local function logOnce(level, message)
    if not (mod and mod.log) then return end
    if reportOnce then return end
    reportOnce = true
    local logger = mod.log[level]
    if type(logger)=="function" then
      pcall(logger, mod.log, message)
    end
  end

  local function reconcile(record)
    if not record or not record.state then return false end
    local state = record.state
    if state.map ~= record.map then
      -- An actual map change, blackout, or scripted warp owns its new cast.
      pending=nil
      return false
    end
    if not (type(state.entities)=="table"
      and #state.entities<=1 and state.entities[1]==state.player) then
      return false
    end
    if not (type(state.npcs)=="table" and #state.npcs>0) then
      return false
    end
    if not (record.entities and #record.entities>1) then return false end
    -- The live NPC list decides who is still on the map. This avoids
    -- resurrecting a defeated static encounter or script-removed actor.
    -- Reuse the ORIGINAL entity table, preserving other mods' references.
    local original = record.entities
    local current = {}
    for _,npc in ipairs(state.npcs) do current[npc]=true end
    local seen = {}
    local restored = {state.player}
    seen[state.player]=true
    for _,actor in ipairs(original) do
      if current[actor] and not seen[actor] then
        restored[#restored+1]=actor; seen[actor]=true
      end
    end
    -- Includes newly created roamers or visitors after the snapshot.
    for _,npc in ipairs(state.npcs) do
      if not seen[npc] then restored[#restored+1]=npc; seen[npc]=true end
    end
    if #restored<=1 then return false end
    for k in pairs(original) do
      if type(k)=="number" and k>=1 and k%1==0 then original[k]=nil end
    end
    for i,actor in ipairs(restored) do original[i]=actor end
    state.entities=original
    if record.ghosts and #record.ghosts>0
        and type(state.ghosts)=="table" and #state.ghosts==0 then
      state.ghosts=record.ghosts
    end
    record.recovered=true
    logOnce("warn", "Terrarium post-battle: recovered the live NPC cast after incomplete 3D battle restoration")
    return true
  end

  battle.begin=function(state, battleState, ...)
    local savedEntities = state and state.entities
    local savedGhosts = state and state.ghosts
    local savedMap = state and state.map
    local result = originalBegin(state, battleState, ...)
    if result==true and type(savedEntities)=="table"
        and #savedEntities>1 and state.map==savedMap then
      pending={state=state,map=savedMap,entities=savedEntities,
        ghosts=savedGhosts, finished=false, checked=0}
    end
    return result
  end

  battle.finish=function(...)
    local record=pending
    local a,b,c=originalFinish(...)
    if record then
      record.finished=true
      reconcile(record)
      -- Retain record briefly, because a late battle-exit effect could
      -- still overwrite state.entities after the normal finish callback.
    end
    return a,b,c
  end

  function Recovery.check(state)
    local record=pending
    if not record then return false end
    if state~=record.state or state.map~=record.map then
      pending=nil
      return false
    end
    local gameOK,Game=pcall(require,"src.core.Game")
    if not gameOK or type(Game)~="table" then return false end
    local top=Game.stack and Game.stack.top and Game.stack:top()
    -- Only after control has returned to the overworld. Never reveal NPCs
    -- under a still-active trainer battle or its scripted exit transition.
    if top~=state then return false end
    if state.transitioning then return false end
    if not record.finished then
      -- Repair a missing battle.ended event by using Terrarium's own
      -- finish method, rather than attempting to patch its local session.
      local ok=pcall(battle.finish)
      if not ok then return false end
    end
    local repaired=reconcile(record)
    record.checked=record.checked+1
    if record.checked>=20 then pending=nil end
    return repaired
  end

  function Recovery.status()
    return pending and {active=true,finished=pending.finished,
      checked=pending.checked,recovered=pending.recovered==true}
      or {active=false}
  end

  battle.__rbyNpcBattleCastRecovery=Recovery
  return Recovery
end

return Recovery
