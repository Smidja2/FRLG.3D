-- Static classification; no geometry changes or per-frame flood fills.
local M={}
local coastal={Route19=true,Route20=true,Route21_North=true,Route21_South=true,
 Route12=true,Route13=true,CinnabarIsland=true,VermilionCity=true}
function M.build(name,w,h,cell,tick)
 local result={}
 if not coastal[name] then return result end
 local water,seen={},{}
 for y=0,h-1 do
  for x=0,w-1 do local c=cell(x,y); if c and c.kind=="water" and not c.waterfall then water[y*w+x+1]=true end end
  tick()
 end
 for i=1,w*h do
  if water[i] and not seen[i] then
   local q={i}; seen[i]=true; local head,edge=1,false
   while head<=#q do
    local k=q[head]; head=head+1; local x,y=(k-1)%w,math.floor((k-1)/w)
    if x==0 or y==0 or x==w-1 or y==h-1 then edge=true end
    local function add(j) if water[j] and not seen[j] then seen[j]=true; q[#q+1]=j end end
    if x>0 then add(k-1) end; if x<w-1 then add(k+1) end
    if y>0 then add(k-w) end; if y<h-1 then add(k+w) end
    if head%128==0 then tick() end
   end
   if edge and #q>=24 then for _,k in ipairs(q) do result[k]=true end end
  end
 end
 return result
end
return M
