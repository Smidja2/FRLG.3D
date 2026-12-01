-- Isolated Sevii height lookup. No mainland names or tables are modified.
local use = ...
local S = {}
local data = use("sevii_heights")
local cache = setmetatable({}, {__mode="k"})
local function decode(e)
  local rows={}
  for y,line in ipairs(e.rows) do
    local r={}
    for v,n in line:gmatch("(%-?%d+)%*(%d+)") do
      for i=1,tonumber(n) do r[#r+1]=tonumber(v) end
    end
    if #r~=e.w then return false end
    rows[y]=r
  end
  if #rows~=e.h then return false end
  return rows
end
local function match(L)
  if not (L and L.midAt) then return false end
  local w,h=L.trueWidth or L.width,L.trueHeight or L.height
  local best,score,tie=nil,0,false
  for _,e in ipairs(data) do
    if e.w==w and e.h==h then
      local hits,n=0,0
      for i,mid in e.sample:gmatch("(%d+):(%d+)") do
        i=tonumber(i); n=n+1
        local ok,v=pcall(L.midAt,L,i%w,math.floor(i/w))
        if ok and v==tonumber(mid) then hits=hits+1 end
      end
      local ratio=n>0 and hits/n or 0
      if ratio>=0.95 then
        if ratio>score then best,score,tie=e,ratio,false
        elseif ratio==score then tie=true end
      end
    end
  end
  if not best or tie then return false end
  if not best.decoded then best.decoded=decode(best) end
  return best.decoded and best or false
end
function S.nameForLayout(L)
  if not L then return nil end
  local e=cache[L]
  if e==nil then e=match(L);cache[L]=e end
  return e and e.name or nil
end
function S.at(info)
  if not info or info.border or not info.lay or info.lx==nil or info.ly==nil then return nil end
  local e=cache[info.lay]
  if e==nil then e=match(info.lay);cache[info.lay]=e end
  if not e then return nil end
  local row=e.decoded[info.ly+1]
  return row and row[info.lx+1] or nil
end
return S
