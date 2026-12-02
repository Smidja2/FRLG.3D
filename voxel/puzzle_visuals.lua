-- Visual-only, no puzzle flags, tile changes, warps or movement writes.
local use=...
local Engine=use('engine')
local M={}
local oldMap,oldX,oldY,oldBeh,fx
local function clean(s) return tostring(s or ''):upper():gsub('[^A-Z0-9]','') end
function M.kind(name,beh)
  name=clean(name)
  -- FRLG MB_REGULAR_WARP=0x67, MB_THIN_ICE=0x26, MB_CRACKED_ICE=0x27.
  if name:find('SILPH',1,true) and beh==0x67 then return 'portal' end
  if name:find('ICEFALL',1,true) and (beh==0x26 or beh==0x27 or beh==0x66) then return 'ice' end
end
function M.reset() oldMap,oldX,oldY,oldBeh,fx=nil,nil,nil,nil,nil end
function M.sample(provider,name,groundAt,t)
  local P=Engine.get('src.core.game3.player')
  if not(P and provider and provider.cell and type(P.cellX)=='number' and type(P.cellY)=='number') then M.reset();return end
  local id=tostring(provider.mapId);local x,y=P.cellX,P.cellY
  local c=provider.cell(x,y);local beh=c and c.beh
  local k=M.kind(name,beh)
  if id~=oldMap then oldMap,oldX,oldY,oldBeh,fx=id,x,y,beh,nil end
  local entered=x~=oldX or y~=oldY
  local changed=beh~=oldBeh
  local wx,wy=x*16+8,y*16+8
  local function floor()
    local ok,z=pcall(groundAt,wx,wy);return ok and type(z)=='number' and z or 0
  end
  if k=='portal' then
    -- Pads glow while occupied, with a brief rising spiral on native warp.
    local W=Engine.get('src.core.game3.warp')
    local busy=W and W.isBusy and W.isBusy()
    if entered or not fx or fx.kind~='portal' then fx={kind=k,x=wx,y=wy,z=floor(),start=t} end
    fx.busy=not not busy
  elseif k=='ice' and (entered or changed) then
    -- Ice effect only from the native thin/cracked/fall tile underfoot.
    fx={kind=k,x=wx,y=wy,z=floor(),start=t,cracked=beh~=0x26}
  elseif fx and fx.kind=='portal' then fx=nil end
  if fx and fx.kind=='ice' and t-fx.start>0.85 then fx=nil end
  oldX,oldY,oldBeh=x,y,beh
  if fx then
    return {kind=fx.kind,x=fx.x,y=fx.y,z=fx.z,t=math.max(0,t-fx.start),busy=fx.busy,cracked=fx.cracked}
  end
end
function M.particles(a,cam)
  local v,idx={},{};if not a or not cam or not cam.xa or not cam.ya then return v,idx end
  local function puff(x,y,z,r,alpha,col)
    local hx,hy=cam.xa[1]*r,cam.xa[2]*r
    local ux,uy,uz=cam.ya[1]*r,cam.ya[2]*r,cam.ya[3]*r
    local n=#v;local c,d,e=col[1],col[2],col[3]
    v[n+1]={x-hx-ux,y-hy-uy,z-uz,0,16,0,0,c,d,e,alpha}
    v[n+2]={x+hx-ux,y+hy-uy,z-uz,16,16,0,0,c,d,e,alpha}
    v[n+3]={x+hx+ux,y+hy+uy,z+uz,16,0,0,0,c,d,e,alpha}
    v[n+4]={x-hx+ux,y-hy+uy,z+uz,0,0,0,0,c,d,e,alpha}
    for _,j in ipairs({1,2,3,1,3,4}) do idx[#idx+1]=n+j end
  end
  if a.kind=='portal' then
    local t=a.t;local col={.38,.86,1}
    for n=0,7 do local ang=n*math.pi/4+t*2.6
      local h=a.busy and 2+((n*3+t*21)%24) or 1.5
      puff(a.x+math.cos(ang)*6,a.y+math.sin(ang)*6,a.z+h,a.busy and 2.4 or 1.5,a.busy and .42 or .2,col)
    end
    puff(a.x,a.y,a.z+1,8,.18+.08*math.sin(t*5),col)
  elseif a.kind=='ice' then
    local f=math.min(1,a.t/.85);local col={.70,.92,1}
    for n=0,7 do local ang=n*math.pi/4;local r=2+f*(a.cracked and 12 or 7)
      puff(a.x+math.cos(ang)*r,a.y+math.sin(ang)*r,a.z+1+math.sin(f*math.pi)*(a.cracked and 7 or 3),1.5+(n%2)*.7,.55*(1-f),col)
    end
  end
  return v,idx
end
return M
