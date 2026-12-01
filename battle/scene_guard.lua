-- The native FRLG sequencer skips Anim.launchMove when Battle Scene is OFF.
-- Retain its normal playback events in active overworld battles with visuals on.
-- No saved option writes; no changes to combat rules, event contents or RNG.
local M={}
local unpack=table.unpack or unpack
local function pack(...) return {n=select('#',...),...} end
function M.install(seq,wants)
  if not seq then return end
  for _,key in ipairs({'begin','beginEvents'}) do
    local original=seq[key]
    if type(original)=='function' then
      seq[key]=function(...)
        local results=pack(original(...))
        if seq._steps and wants() then seq._scene=true end
        return unpack(results,1,results.n)
      end
    end
  end
end
return M
