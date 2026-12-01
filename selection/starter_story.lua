-- FRLG 0.4.8: reserve intro choice in the engine's per-save variable store.
-- Do not set native VAR_STARTER_MON or SYS_POKEMON_GET before the native gift.
local mod=...
local M={}
local STORE=0x7F31 -- outside native FRLG variable allocation; JSON save/Space persist it
local MAGIC=0x5A30
local SCENE=0x4055
local GOT=0x828
local ballFlags={[0x28]=1,[0x29]=3,[0x2A]=2}
local species={[1]=1,[2]=4,[3]=7}
local nativeNum={[1]=0,[2]=2,[3]=1}
local THIRD=0x7F32 -- remaining starter species, 0 until received
local IDENTITY=0x7F33 -- 1 Green, 2 Red
local pending,pendingIdentity
local function valid(n) return n==1 or n==2 or n==3 end
function M.confirm(n,i) if valid(n) then pending=n;pendingIdentity=(i==1 or i==2) and i or nil end end
function M.reset() pending=nil;pendingIdentity=nil end
local function install()
  local Game=require('src.core.Game3')
  local Space=require('src.core.game3.scripting.space')
  local Flags=require('src.core.game3.scripting.flags')
  local Vm=require('src.core.game3.scripting.vm')
  local Opcodes=require('src.core.game3.scripting.opcodes')
  local TextIR=require('src.core.game3.scripting.text_ir')
  assert(type(Game._enterField)=='function' and type(Vm.startTalk)=='function' and type(Vm.setPc)=='function' and type(Vm.start)=='function' and type(TextIR.fromAscii)=='function','starter story hooks unavailable')
  if Game._frlgStarterStoryV6 then return end
  local enter=Game._enterField
  Game._enterField=function(self,session,reason,...)
    local n,identity=pending,pendingIdentity; M.reset()
    if reason=='new_game' and valid(n) and type(session)=='table' then
      session.vars=session.vars or {}
      session.vars[tostring(STORE)]=MAGIC+n
      if identity then session.vars[tostring(IDENTITY)]=identity end
    end
    return enter(self,session,reason,...)
  end
  if type(Game.returnToTitle)=='function' then
    local ret=Game.returnToTitle
    Game.returnToTitle=function(self,...) M.reset(); return ret(self,...) end
  end
  local function choice(vm)
    if not vm or vm~=Space.vm or not vm.store then return end
    local n=Flags.getVar(vm.store,vm.ctx,STORE)-MAGIC
    if not valid(n) or Flags.getFlag(vm.store,vm.ctx,GOT) then return end
    local scene=Flags.getVar(vm.store,vm.ctx,SCENE)
    if scene~=1 and scene~=2 then return end
    return n
  end
  -- Identify the lab from its three unique native ball event flags, not from
  -- ambiguous string map names or hard-coded local object indices.
  local function lab()
    local events=Space.bundle and Space.bundle.events
    local e=events and events[Space.mapId]
    local defs=e and (e.objects or e.objectEvents)
    if type(defs)~='table' then return end
    local balls={}
    for _,d in ipairs(defs) do
      local n=ballFlags[tonumber(d.flag or d.flagId)]
      local id=tonumber(d.localId or d.index)
      if n and id and d.scriptKey then balls[n]={id=id,key=d.scriptKey,x=tonumber(d.x),y=tonumber(d.y)} end
    end
    if balls[1] and balls[2] and balls[3] then return balls end
  end
  local function key(vm,k)
    if type(k)=='table' then if (k.index or 1)~=1 then return nil end;k=k.listKey end
    if type(k)=='number' then k=Opcodes.key(k) end
    if type(k)~='string' then return nil end
    local resolved=Space.scriptKey and Space.scriptKey(k)
    return resolved or (vm.scripts[k] and k or nil)
  end
  local function has(vm,k,op)
    for _,row in ipairs(vm.scripts[k] or {}) do if row.op==op then return true end end
    return false
  end
  local function branches(vm,k)
    local list={}
    for _,row in ipairs(vm.scripts[k] or {}) do
      local t
      if row.op=='goto_if' then t=row.target or row[2]
      elseif row.op=='goto' then t=row.target or row[1] end
      local dest=key(vm,t)
      if dest then list[#list+1]=dest end
    end
    return list
  end
  -- Resolve the native award using verified script structure. Label names are
  -- optional on imported ROMs; the graph fallback recognizes native ball ->
  -- preview -> confirm -> actual award. Never synthesize a gift or rival branch.
  local function route(vm,ball)
    ball=key(vm,ball); if not ball then return end
    local function gift(k) return k and has(vm,k,'givemon') and has(vm,k,'removeobject') and has(vm,k,'copyvar') end
    local prefix='PalletTown_ProfessorOaksLab_EventScript_'
    local confirm=key(vm,prefix..'ConfirmStarterChoice')
    local award=key(vm,prefix..'ChoseStarter')
    if confirm and has(vm,confirm,'showmonpic') and gift(award) then return confirm,award end
    for _,c in ipairs(branches(vm,ball)) do
      if has(vm,c,'showmonpic') then
        for _,p in ipairs(branches(vm,c)) do
          for _,a in ipairs(branches(vm,p)) do
            if gift(a) then return c,a end
          end
        end
      end
    end
  end
  local mon={'BULBASAUR','CHARMANDER','SQUIRTLE'}
  local rivals={2,3,1}
  local prefix='__frlg_v6_handoff_'
  local remaining={3,1,2}
  local flagsByChoice={0x28,0x2A,0x29}
  local function identity(vm)
    local id=Flags.getVar(vm.store,vm.ctx,IDENTITY)
    if id==1 or id==2 then return id end
    local ok,R=pcall(require,'src.core.game3.runtime')
    local sess=ok and R.getSession and R.getSession()
    local gender=sess and sess.gender
    if gender==0 or gender=='male' or gender=='boy' then return 1 end
    if gender==1 or gender=='female' or gender=='girl' then return 2 end
  end
  local function clone(row)
    local out={}; for k,v in pairs(row) do out[k]=v end; return out
  end
  local function setvar(row,id,value)
    return row.op=='setvar' and tonumber(row.var or row[1])==id and tonumber(row.value or row[2])==value
  end
  local function sceneRow(rows,value)
    for i,row in ipairs(rows or {}) do if setvar(row,SCENE,value) then return i end end
  end
  local function say(vm,tag,txt)
    local k=prefix..'text_'..tag
    vm.text[k]=TextIR.fromAscii(txt,{dialect='frlg'})
    return k
  end
  -- Imported msgbox expands to loadword 0 + callstd; support direct message
  -- records too. Work on cloned rows only, never mutate the ROM script list.
  local function messages(rows)
    local out={}
    for i,row in ipairs(rows or {}) do
      if row.op=='loadword' and tonumber(row.dest or row[1] or 0)==0 and rows[i+1] and rows[i+1].op=='callstd' then
        out[#out+1]=i
      elseif row.op=='message' and (row.ptr or row[1]) and (row.ptr or row[1])~=0 then out[#out+1]=i end
    end
    return out
  end
  local function replaceText(row,k)
    local r=clone(row)
    if r.op=='loadword' then r.value=k;r[2]=k else r.ptr=k;r[1]=k end
    return r
  end
  local function copyRows(rows)
    local out={};for i,row in ipairs(rows) do out[i]=clone(row) end;return out
  end
  local function prepare(vm,n,balls)
    local _,award=route(vm,balls[n].key)
    if not award then return end
    local orig=vm.scripts[award]
    local ai=messages(orig)
    if not orig or not ai[1] or not has(vm,award,'givemon') then return end
    local rival=rivals[n]
    local ak=prefix..'award_'..n
    local startk=prefix..'give_'..n
    local lockedk=prefix..'locked_'..n
    local rows=copyRows(orig)
    -- Native award removes the selected ball. Explicit local ID ensures that
    -- talking to Oak never removes Oak himself. Keep the third ball visible.
    local found=false
    for _,r in ipairs(rows) do
      if r.op=='removeobject' and tonumber(r.localId or r[1])==0x800F then
        r.localId=balls[n].id;r[1]=balls[n].id;found=true
      end
    end
    if not found then return end
    rows[ai[1]]=replaceText(rows[ai[1]],say(vm,'award_'..n,
      'OAK: Take good care of your '..mon[n]..'!\\pYour journey begins today.'))
    vm.scripts[ak]=rows
    local setup={
      {op='textcolor',1},
      {op='setvar',0x4001,nativeNum[n]},
      {op='setvar',0x4002,species[n]},
      {op='setvar',0x4003,species[rival]},
      {op='setvar',0x4004,balls[rival].id},
      {op='setvar',0x800F,balls[n].id},
      {op='goto',target=ak},
    }
    vm.scripts[lockedk]=setup
    local fromTalk={{op='lockall'}}
    local text=say(vm,'collect_'..n,'OAK: I have kept your '..mon[n]..' safe.\\pLet me get it for you, {PLAYER}!')
    fromTalk[#fromTalk+1]={op='message',ptr=text}
    fromTalk[#fromTalk+1]={op='waitmessage'}
    fromTalk[#fromTalk+1]={op='waitbuttonpress'}
    fromTalk[#fromTalk+1]={op='closemessage'}
    fromTalk[#fromTalk+1]={op='goto',target=lockedk}
    vm.scripts[startk]=fromTalk
    return {n=n,give=startk,locked=lockedk,award=ak,balls=balls}
  end
  local function intro(vm,original,plan)
    local rows=vm.scripts[original]
    local stop=sceneRow(rows,2)
    if not stop or not has(vm,original,'lockall') or not has(vm,original,'applymovement') then return end
    local mi=messages(rows)
    if #mi~=4 or mi[4]>=stop then return end
    local n=plan.n
    local speeches={
      '{RIVAL}: Gramps! I have been waiting for you!',
      'OAK: {PLAYER}, I remember your choice.\\pI have been looking after your '..mon[n]..' here.',
      '{RIVAL}: And what about my POKEMON?',
      'OAK: Yours is ready too, {RIVAL}.\\pFirst, {PLAYER}, let me get your '..mon[n]..'!',
    }
    local out={}
    for i=1,stop do out[i]=clone(rows[i]) end
    for j,i in ipairs(mi) do out[i]=replaceText(out[i],say(vm,'intro_'..n..'_'..j,speeches[j])) end
    out[#out+1]={op='closemessage'}
    out[#out+1]={op='goto',target=plan.locked}
    local k=prefix..'intro_'..n
    vm.scripts[k]=out
    return k
  end
  -- The normal on-frame lab scene still walks Oak/player into position.
  -- Only its dialogue and final branch are changed. Award runs while locked.
  local start=Vm.start
  Vm.start=function(self,k,facing,...)
    local n=choice(self)
    local balls=n and lab()
    if balls and Flags.getVar(self.store,self.ctx,SCENE)==1 then
      local original=key(self,k)
      if original and sceneRow(self.scripts[original],2) then
        local plan=prepare(self,n,balls)
        local custom=plan and intro(self,original,plan)
        if custom then
          self._frlgHandoff=plan
          return start(self,custom,facing,...)
        end
        mod.log:warn('3D Selection: lab intro graph differs; use Oak to collect after the intro.')
      end
    end
    return start(self,k,facing,...)
  end
  -- Recovery for V5 saves already at the selection step: talk to Oak or any
  -- ball to receive the reserved Pokemon, with no ball visibility override.
  local startTalk=Vm.startTalk
  Vm.startTalk=function(self,k,lid,facing,...)
    local n=choice(self);local balls=n and lab()
    if balls and Flags.getVar(self.store,self.ctx,SCENE)==2 then
      local id=tonumber(lid)
      local eligible=id==4 -- native lab Oak local ID, after unique lab check
      for _,b in pairs(balls) do if id==b.id and key(self,k)==key(self,b.key) then eligible=true end end
      if eligible then
        local plan=prepare(self,n,balls)
        if plan then
          self._frlgHandoff=plan
          return startTalk(self,plan.give,4,facing,...)
        end
        -- Missing graph: preserve native scripts; deny wrong ball only if
        -- selected ball route can actually be resolved. Never hide objects.
        mod.log:warn('3D Selection: native award graph unavailable; using vanilla interaction.')
      end
    end
    return startTalk(self,k,lid,facing,...)
  end
  -- Build the pickup choreography only when the locked script is reached:
  -- Oak has finished the native entrance and all actual object positions exist.
  -- The engine's scripted steps bypass collision, so plan on its live grid
  -- before issuing any movement. Failure leaves the intact V7 award in place.
  local dirs={{0,-1,0x11,0x00},{1,0,0x13,0x02},{-1,0,0x12,0x03},{0,1,0x10,0x01}}
  local reverse={[0x10]=0x11,[0x11]=0x10,[0x12]=0x13,[0x13]=0x12}
  local function retrieval(vm,p)
    local Objects=require('src.core.game3.objects')
    local Collision=require('src.core.game3.collision')
    local Player=require('src.core.game3.player')
    if type(Objects.find)~='function' or type(Objects.blocks)~='function' or type(Collision.isWalkable)~='function' or type(Collision.inBounds)~='function' then return end
    local oak=Objects.find(4)
    local ball=Objects.find(p.balls[p.n].id)
    if not oak or not ball or oak.moving or not oak.cellX or not oak.cellY or not ball.cellX or not ball.cellY or not Player.cellX or not Player.cellY then return end
    local sx,sy,bx,by,px,py=oak.cellX,oak.cellY,ball.cellX,ball.cellY,Player.cellX,Player.cellY
    if math.abs(sx-px)+math.abs(sy-py)~=1 then return end -- recovery: no forced player relocation
    local function can(x,y)
      if x==px and y==py then return false end
      -- Explicitly exclude ball tiles even if the host considers them passable.
      for _,b in pairs(p.balls) do
        local e=Objects.find(b.id)
        if e and e.cellX==x and e.cellY==y then return false end
      end
      return Collision.inBounds(x,y) and Collision.isWalkable(x,y) and not Objects.blocks(x,y,4,oak.currentElevation)
    end
    local function cellkey(x,y) return x..':'..y end
    local queue={{x=sx,y=sy,path={}}};local seen={[cellkey(sx,sy)]=true};local i=1
    local goal,face
    while i<=#queue and i<=256 do
      local q=queue[i];i=i+1
      for _,d in ipairs(dirs) do
        local nx,ny=q.x+d[1],q.y+d[2]
        if nx==bx and ny==by then
          goal=q;face=({[0x10]=0,[0x11]=1,[0x12]=2,[0x13]=3})[d[3]];break
        end
        local k=cellkey(nx,ny)
        if not seen[k] and can(nx,ny) then
          seen[k]=true
          local path={};for j,v in ipairs(q.path) do path[j]=v end
          path[#path+1]=d[3];queue[#queue+1]={x=nx,y=ny,path=path}
        end
      end
      if goal then break end
    end
    if not goal then return end
    local go,back={},{}
    for _,v in ipairs(goal.path) do go[#go+1]=v end
    go[#go+1]=face;go[#go+1]=0x1C;go[#go+1]=0xFE
    for j=#goal.path,1,-1 do back[#back+1]=reverse[goal.path[j]] end
    local playerFace,oakFace
    if px>sx then oakFace,playerFace=3,2 elseif px<sx then oakFace,playerFace=2,3 elseif py>sy then oakFace,playerFace=0,1 else oakFace,playerFace=1,0 end
    back[#back+1]=oakFace;back[#back+1]=0x1C;back[#back+1]=0xFE
    local function move(id,seq) return {op='applymovement',localId=id,movement=seq} end
    local function wait(id) return {op='waitmovement',localId=id} end
    local setup=copyRows(vm.scripts[p.locked]);local award=copyRows(vm.scripts[p.award]);local removed=false
    for j,row in ipairs(award) do
      if row.op=='removeobject' and tonumber(row.localId or row[1])==p.balls[p.n].id then table.remove(award,j);removed=true;break end
    end
    if not removed or #setup==0 then return end
    table.remove(setup) -- existing goto award, replaced below
    setup[#setup+1]=move(4,go);setup[#setup+1]=wait(4)
    setup[#setup+1]={op='removeobject',localId=p.balls[p.n].id}
    setup[#setup+1]={op='delay',12}
    setup[#setup+1]=move(4,back);setup[#setup+1]=wait(4)
    setup[#setup+1]=move(0xFF,{playerFace,0xFE});setup[#setup+1]=wait(0xFF)
    setup[#setup+1]={op='goto',target=p.award..'_retrieved'}
    vm.scripts[p.award..'_retrieved']=award
    vm.scripts[p.locked..'_retrieve']=setup
    return p.locked..'_retrieve'
  end
  -- Keep Blue's native movement to his starter (battle paths rely on his
  -- position). Rewrite his receipt dialogue, not the movement or flags.
  -- Third trainer is a real, temporary EventObject. Use an owner tag so
  -- the optional NPC renderer compatibility build can select Green only here.
  local function cleanupThird(vm)
    local obj=vm._frlgThirdActor
    vm._frlgThirdActor=nil
    if obj then pcall(obj.objects.removeRuntimeObject,obj.id,obj.owner) end
  end
  local function thirdScene(vm,p)
    if Flags.getVar(vm.store,vm.ctx,THIRD)~=0 then return end
    local who=identity(vm);if not who then return end
    local n=remaining[p.n];local b=p.balls[n]
    local O=require('src.core.game3.objects')
    local C=require('src.core.game3.collision')
    local P=require('src.core.game3.player')
    if not O.addRuntimeObject or not O.removeRuntimeObject or not O.runtimeByMap or not O.find or not O.blocks or not C.inBounds or not C.isWalkable then return end
    local ball=O.find(b.id); local oak=O.find(4)
    if not ball or ball.hidden or ball.visible==false or not oak or not P.cellX or not P.cellY then return end
    local bx,by=ball.cellX,ball.cellY
    if not bx or not by then return end
    local function can(x,y)
      if x==P.cellX and y==P.cellY then return false end
      for _,v in pairs(p.balls) do
        if v.x==x and v.y==y then return false end
        local e=O.find(v.id);if e and e.cellX==x and e.cellY==y then return false end
      end
      return C.inBounds(x,y) and C.isWalkable(x,y) and not O.blocks(x,y,nil,3)
    end
    local function path(sx,sy)
      if not can(sx,sy) then return end
      local q={{x=sx,y=sy,steps={}}};local seen={[sx..':'..sy]=true};local i=1
      while i<=#q and i<=256 do
        local a=q[i];i=i+1
        for _,d in ipairs(dirs) do
          local x,y=a.x+d[1],a.y+d[2]
          if x==bx and y==by then return a.steps,({[0x10]=0,[0x11]=1,[0x12]=2,[0x13]=3})[d[3]] end
          local k=x..':'..y
          if not seen[k] and can(x,y) then
            seen[k]=true;local steps={};for j,v in ipairs(a.steps) do steps[j]=v end
            steps[#steps+1]=d[3];q[#q+1]={x=x,y=y,steps=steps}
          end
        end
      end
    end
    -- The real lab entrance is near x6,y11; avoid actual warp tiles and
    -- occupied tiles, and require a complete round trip before spawning.
    local sx,sy,steps,face
    for _,c in ipairs({{6,11},{5,11},{7,11},{6,10},{5,10},{7,10},{6,9}}) do
      local a,f=path(c[1],c[2]);if a and #a>0 then sx,sy,steps,face=c[1],c[2],a,f;break end
    end
    if not steps then return end
    local name=who==1 and 'GREEN' or 'RED'
    local owner='frlg_3d_character_starter_select:third_'..(who==1 and 'green' or 'red')
    local id=O.addRuntimeObject(Space.mapId,{x=sx,y=sy,graphicsId=who==1 and 7 or 0,
      movementType=7,facing='up',elevation=3,rangeX=0,rangeY=0,trainerType=0},owner)
    if not id then return end
    vm._frlgThirdActor={objects=O,id=id,owner=owner}
    local lid
    for _,def in ipairs(O.runtimeByMap[Space.mapId] or {}) do if def.id==id then lid=def.localId;break end end
    if not lid or not O.find(lid) then cleanupThird(vm);return end
    local go,back={},{}
    for _,v in ipairs(steps) do go[#go+1]=v end
    go[#go+1]=face;go[#go+1]=0x1C;go[#go+1]=0xFE
    for j=#steps,1,-1 do back[#back+1]=reverse[steps[j]] end
    back[#back+1]=0;back[#back+1]=0xFE
    local rows={}
    local function add(r) rows[#rows+1]=r end
    local function msg(tag,txt)
      add({op='message',ptr=say(vm,'third_'..p.n..'_'..who..'_'..tag,txt)})
      add({op='waitmessage'});add({op='waitbuttonpress'});add({op='closemessage'})
    end
    local function move(id,seq) add({op='applymovement',localId=id,movement=seq});add({op='waitmovement',localId=id}) end
    add({op='closemessage'})
    msg('arrival',name..': Professor Oak! Sorry I am late!')
    msg('offer','OAK: Ah, '..name..'! Just in time.\\pI have kept the last POKEMON for you. It is '..mon[n]..'!')
    move(lid,go)
    add({op='removeobject',localId=b.id});add({op='setflag',flagsByChoice[n]})
    add({op='setvar',THIRD,species[n]});add({op='setvar',IDENTITY,who})
    msg('receipt',name..' received '..mon[n]..' from OAK!')
    msg('farewell',name..': Thanks, Professor!\\p{PLAYER}, let us meet again on our journeys!')
    move(lid,back)
    add({op='goto',target=p.thirdFinish})
    local k=prefix..'third_scene_'..p.n
    vm.scripts[k]=rows
    return k
  end
  local setPc=Vm.setPc
  Vm.setPc=function(self,k,index,...)
    local p=self._frlgHandoff
    if self==Space.vm and p and (index or 1)==1 and Flags.getVar(self.store,self.ctx,SCENE)==2 then
      if k==p.thirdFinish then
        cleanupThird(self)
        return setPc(self,p.thirdTail,1,...)
      end
      if k==p.thirdStart then
        local ok,custom=pcall(thirdScene,self,p)
        if ok and custom then return setPc(self,custom,1,...) end
        cleanupThird(self)
        if not ok then mod.log:warn('Third trainer unavailable: %s',tostring(custom)) end
        return setPc(self,p.thirdTail,1,...)
      end
      if k==p.locked then
        local ok,custom=pcall(retrieval,self,p)
        if ok and custom then return setPc(self,custom,1,...) end
        if not ok then mod.log:warn('Oak retrieval unavailable; using native gift: %s',tostring(custom)) end
      end
      local original=key(self,k)
      local rows=original and self.scripts[original]
      if rows and sceneRow(rows,3) then
        local removesRival=false
        for _,r in ipairs(rows) do if r.op=='removeobject' and tonumber(r.localId or r[1])==0x4004 then removesRival=true end end
        local mi=messages(rows)
        if removesRival and mi[1] then
          local out=copyRows(rows)
          out[mi[1]]=replaceText(out[mi[1]],say(self,'rival_'..p.n,
            '{RIVAL}: Thanks, Gramps!\\pCome on, '..mon[rivals[p.n]]..'. Let us show them what we can do!'))
          local rk=prefix..'rival_'..p.n
          -- Preserve Blue's complete native receipt, including its fanfare.
          -- Insert a separate cutscene immediately before scene 3 / release.
          local stop=sceneRow(out,3)
          if stop and identity(self) and Flags.getVar(self.store,self.ctx,THIRD)==0 then
            local tail={};for j=stop,#out do tail[#tail+1]=out[j] end
            for j=#out,stop,-1 do out[j]=nil end
            p.thirdTail=prefix..'third_tail_'..p.n
            p.thirdStart=prefix..'third_begin_'..p.n
            p.thirdFinish=prefix..'third_finish_'..p.n
            self.scripts[p.thirdTail]=tail
            out[#out+1]={op='goto',target=p.thirdStart}
          end
          self.scripts[rk]=out
          return setPc(self,rk,1,...)
        end
      end
    end
    return setPc(self,k,index,...)
  end
  local halt=Vm.halt
  if type(halt)=='function' then Vm.halt=function(self,...) cleanupThird(self);self._frlgHandoff=nil;return halt(self,...) end end
  Game._frlgStarterStoryV6=true
  mod.log:info('FRLG V9: third trainer introduction installed; native gifts retained')
end
local ok,err=pcall(install)
if not ok then mod.log:warn('FRLG starter story unavailable: %s',tostring(err)) end
return M
