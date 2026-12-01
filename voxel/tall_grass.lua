local G={}
G.model={v={{-8.8,0.0,-0.7,0,1},{8.8,0.0,-0.7,1,1},{8.8,0.0,10.8,1,0},{-8.8,0.0,10.8,0,0},{0.0,-8.2,-0.7,0,1},{0.0,8.2,-0.7,1,1},{0.0,8.2,10.1,1,0},{0.0,-8.2,10.1,0,0},{-6.7,-6.7,-0.7,0,1},{6.7,6.7,-0.7,1,1},{6.7,6.7,9.6,1,0},{-6.7,-6.7,9.6,0,0},{6.3,-6.3,-0.7,0,1},{-6.3,6.3,-0.7,1,1},{-6.3,6.3,9.1,1,0},{6.3,-6.3,9.1,0,0},{-7.6,2.8,-0.7,0,1},{-2.2,7.2,-0.7,1,1},{-2.2,7.2,7.4,1,0},{-7.6,2.8,7.4,0,0},{2.4,-7.4,-0.7,0,1},{7.4,-2.4,-0.7,1,1},{7.4,-2.4,7.9,1,0},{2.4,-7.4,7.9,0,0}},i={1,2,3,1,3,4,5,6,7,5,7,8,9,10,11,9,11,12,13,14,15,13,15,16,17,18,19,17,19,20,21,22,23,21,23,24}}
-- FireRed primary tall-grass art-- FireRed primary tall-grass art: 0x00A..0x00D, native behavior 0x02.
function G.isGrass(c)
  if not c or c.border or c.tree or c.canopy or c.kind=='solid' or c.kind=='water' then return false end
  if c.mid~=0x00A and c.mid~=0x00B and c.mid~=0x00C and c.mid~=0x00D then return false end
  return c.beh==0x02 or c.kind=='grass'
end
function G.matchGround(grid,data,tick)
  for i,o in ipairs(grid.foliageInstances or {}) do
    if tick and i%32==0 then tick() end
    if o.type=='tallGrass' then
      local r,g,b,w=0,0,0,0
      for dy=-5,5,2 do for dx=-5,5,2 do
        local x,y=math.floor(o.x+dx),math.floor(o.y+dy)
        if x>=0 and y>=0 and x<data:getWidth() and y<data:getHeight() then
          local pr,pg,pb,pa=data:getPixel(x,y)
          if pa>.5 then
            local wt=(dx==0 and dy==0) and 4 or ((math.abs(dx)<=2 and math.abs(dy)<=2) and 2 or 1)
            r,g,b,w=r+pr*wt,g+pg*wt,b+pb*wt,w+wt
          end
        end
      end end
      if w>0 then
        local rr,gg,bb=r/w,g/w,b/w
        local l=(rr+gg+bb)/3
        local boost=0.05
        o.groundTint={math.min(1,rr*(1-boost)+l*boost),math.min(1,gg+0.03),math.min(1,bb*(1-boost)+l*boost)}
      else
        o.groundTint={0.49,0.70,0.31}
      end
    end
  end
  if tick then tick() end
end
function G.populate(grid,provider,w,h,owner,surfaceAt,tick)
  if provider.family~='frlg' or provider.kind=='indoor' or provider.kind=='cave' then return 0 end
  grid.foliageInstances=grid.foliageInstances or {}
  local count=0
  for y=0,h-1 do
    for x=0,w-1 do
      local k=y*w+x+1; local c=provider.cell(x,y)
      if G.isGrass(c) and not (grid.coastalCoverage and grid.coastalCoverage[k]) and not (grid.openDeck and grid.openDeck[k]) then
        local wx,wy=x*16+8,y*16+8; local z=surfaceAt(grid,wx,wy,true)
        if z~=nil then
          grid.foliageInstances[#grid.foliageInstances+1]={type='tallGrass',owner=tostring(owner),x=wx,y=wy,z=z,corners=grid.surface[k],mid=c.mid}
          count=count+1
        end
      end
    end
    if tick then tick() end
  end
  return count
end
return G
