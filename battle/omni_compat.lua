-- Optional OmniUI 0.5 battle layout bridge. No Omni source files or saved options
-- are changed. Keep the bridge armed through the later render.hud pass.
return function(Dock)
  local M={}
  local armed, binding
  local function loaded(name,installed)
    local key='mods.omni_ui.'..name
    local m=package.loaded[key]
    if type(m)=='table' then return m end
    if installed then local ok,v=pcall(require,key);if ok and type(v)=='table' then return v end end
  end
  function M.active(game,installed)
    local overlay,br=loaded('core.ModernOverlay',installed),loaded('renderers.BattleRenderer',installed)
    if type(overlay)~='table' or type(br)~='table' or not overlay.options or not overlay.getActiveScreen or not overlay.drawBattle then return nil end
    if not (br.consoleBand and br.drawOpponentHud and br.drawPlayerHud and br.usesThemedStage) then return nil end
    local ok,active=pcall(function()
      if overlay.options:get('overlay')==false or br.usesThemedStage(game) then return false end
      local kind,state=overlay.getActiveScreen(game)
      return kind=='battle' and state and not state.blankForAskName and not state.fieldCleared
    end)
    if ok and active then return {overlay=overlay,br=br} end
  end
  local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
  local function add(obs,p) obs[#obs+1]=p end
  -- Prefer a centered bottom strip. Search horizontal gaps between touch
  -- buttons before allowing the panel to float upward. Keep the native
  -- command matrix and its input order intact.
  local function bottomX(b,w,h,obs)
    local y=b.y+b.h-h
    local center=b.x+(b.w-w)/2
    local xs={center,b.x,b.x+b.w-w}
    for _,o in ipairs(obs) do
      if y<o.y+o.h and y+h>o.y then
        xs[#xs+1]=o.x-w;xs[#xs+1]=o.x+o.w
      end
    end
    local best,dist=nil,math.huge
    for _,x in ipairs(xs) do
      x=clamp(x,b.x,b.x+b.w-w)
      local clear=true
      for _,o in ipairs(obs) do
        if math.min(x+w,o.x+o.w)-math.max(x,o.x)>1e-5 and math.min(y+h,o.y+o.h)-math.max(y,o.y)>1e-5 then clear=false;break end
      end
      if clear and math.abs(x-center)<dist then best,dist=x,math.abs(x-center) end
    end
    return best
  end
  function M.layout(game,vw,vh,mode,double)
    local r={vux=0,vuy=0,vuw=vw,vuh=vh}
    local mobile,controls=Dock.controls(game,r)
    local b=Dock.bounds(r,mobile)
    local wide=b.w/b.h>=1.25
    local deckW=720
    local deckH=mode=='moves' and 260 or mode=='target' and 172 or mode=='menu' and 72 or 120
    local deckScale=math.min(wide and 1.05 or .95,b.w*(wide and .60 or .95)/deckW,b.h*(wide and .45 or .34)/deckH)
    local hudScale=math.min(1.05,b.w*(wide and .26 or .45)/260,b.h*(double and .28 or .20)/(double and 132 or 76))
    local gap=8
    local function place(scale,hs)
      local obs={};for _,o in ipairs(controls) do add(obs,o) end
      local function panel(w,h,x,y)
        local a,c,s=Dock.position(b,w,h,x,y,obs)
        local p={x=a,y=c,w=w,h=h};add(obs,p);return p,s
      end
      local dw,dh=deckW*scale,deckH*scale
      local bx=bottomX(b,dw,dh,obs)
      -- Only shrink the command deck when needed to fit at the bottom;
      -- keep health bars at their existing scale.
      if mobile and not bx then
        local candidate=scale
        for _=1,4 do
          candidate=candidate*.91
          local x=bottomX(b,deckW*candidate,deckH*candidate,obs)
          if x then scale=candidate;dw,dh=deckW*scale,deckH*scale;bx=x;break end
        end
      end
      local deck,ds
      if bx then
        deck={x=bx,y=b.y+b.h-dh,w=dw,h=dh};add(obs,deck);ds=0
      else
        -- Crowded custom layouts: use the closest unobstructed position.
        deck,ds=panel(dw,dh,b.x+(b.w-dw)/2,b.y+b.h-dh)
      end
      local ew,eh=260*hs,(double and 132 or 62)*hs
      local enemy,es=panel(ew,eh,b.x,b.y)
      local pw,ph=260*hs,76*hs
      local player,ps=panel(pw,ph,b.x+b.w-pw,b.y)
      return {deck=deck,enemy=enemy,player=player,scale=scale,hudScale=hs,deckW=deckW,deckH=deckH,gap=gap},math.max(ds,es,ps)<1000
    end
    local p,valid=place(deckScale,hudScale)
    for _=1,5 do if valid then break end;deckScale=deckScale*.91;hudScale=hudScale*.91;p,valid=place(deckScale,hudScale) end
    return p,valid
  end
  local function stats(state,sub)
    return (state and (state.phase=='stats_box' or state.phase=='stats-box')) or (sub and (sub.isStatBox or (sub.mon and sub.mon.stats and (sub.keepOpen~=nil or sub.onDone))))
  end
  -- Present the four standard actions in requested visual order, while
  -- retaining the source action index used by the native menu cursor.
  local function actionRow(Layout,p,info,theme)
    local actions=info.actions or {{id='FIGHT',label='FIGHT'},{id='POKEMON',label='POKÉMON'},{id='BAG',label='BAG'},{id='RUN',label='RUN'}}
    local order={FIGHT=1,POKEMON=2,BAG=3,ITEM=3,RUN=4}
    local slots={}
    for i,a in ipairs(actions) do
      local id=tostring(a.id or ''):upper():gsub('[%s_%-]','')
      local slot=order[id]
      if slot and not slots[slot] then slots[slot]={action=a,index=i} end
    end
    for i=1,4 do if not slots[i] then return false end end
    local pad,gap=10,8
    local w=(p.deckW-pad*2-gap*3)/4
    local h=p.deckH-pad*2
    local tray=theme.colors.bg or theme.bg or {0.08,0.09,0.11}
    Layout.drawCard(0,0,p.deckW,p.deckH,{color=tray,borderColor=tray,radius=0})
    for i=1,4 do
      local entry=slots[i]
      local selected=entry.index==(info.selectedAction or 1)
      local label= i==3 and 'ITEM' or (i==2 and 'POKÉMON' or entry.action.label or entry.action.id)
      Layout.drawButton(pad+(i-1)*(w+gap),pad,w,h,label,{
        kind=selected and 'primary' or 'ghost',selected=selected,font='button',align='center',
        color=not selected and (theme.colors.raised or theme.colors.surfaceHigh) or nil,
      })
    end
    return true
  end
  -- Layout override lives at the actual Omni battle renderer, not only at
  -- R:endFrame. Some hosts emit render.hud after Display.present returns.
  function M.disarm()
    armed=nil
  end
  local function drawDocked(ctx,original,g,game,state,vw,vh,theme,sub,viewport)
      local br=ctx.br
      if stats(state,sub) or type(vw)~='number' or type(vh)~='number' or vw<=0 or vh<=0 then return original(game,state,vw,vh,theme,sub,viewport) end
      local mode=ctx.UI and ctx.UI._mode
      local Layout
      if mode=='menu' and br.drawActionDeck and br.battleMessageText then
        local yes,live=pcall(br.battleMessageText)
        if yes and live==nil then Layout=loaded('core.Layout',true) end
        if not (Layout and Layout.drawButton and Layout.drawCard and Layout.drawTextWrapped) then Layout=nil end
      end
      -- A live dialogue must retain the larger message panel even if the
      -- native UI still reports menu during its transition.
      local compact=mode=='menu' and Layout~=nil
      local ok,p=pcall(M.layout,game,vw,vh,mode=='menu' and not compact and 'dialog' or mode,ctx.st and ctx.st.double)
      if not ok then return original(game,state,vw,vh,theme,sub,viewport) end
      local oldBand,oldEnemy,oldPlayer=br.consoleBand,br.drawOpponentHud,br.drawPlayerHud
      local oldAction=br.drawActionDeck
      local oldWrapped=compact and Layout.drawTextWrapped
      local n=0
      local d=p.deck
      local depth=g.getStackDepth and g.getStackDepth()
      local pushed=false
      local success,err=pcall(function()
        g.push('all');pushed=true;g.translate(d.x,d.y);g.scale(p.scale,p.scale)
        br.consoleBand=function() return {x=0,y=0,w=p.deckW,h=p.deckH} end
        if compact then
          -- The stock renderer draws its redundant prompt at x=28 and
          -- wrap width 300 in this virtual band. Suppress just that text;
          -- the replacement row covers the stock prompt card and deck.
          Layout.drawTextWrapped=function(text,x,y,w,...)
            if x==28 and w==math.floor((p.deckW-20)*.48)-36 and y>=0 and y<p.deckH then return end
            return oldWrapped(text,x,y,w,...)
          end
          br.drawActionDeck=function(x,y,w,h,info,t,opts)
            if not actionRow(Layout,p,info,t) then return oldAction(x,y,w,h,info,t,opts) end
          end
        end
        local function card(fn,mon,t,side,slot)
          local target=p[side];local hs=p.hudScale
          g.push('all')
          g.scale(1/p.scale,1/p.scale);g.translate(-d.x,-d.y)
          g.translate(target.x,target.y+slot*(62+p.gap)*hs);g.scale(hs,hs)
          local yes,why=pcall(fn,game,mon,0,0,260,side=='enemy' and 62 or 76,t)
          g.pop();if not yes then error(why,0) end
        end
        br.drawOpponentHud=function(_,mon,x,y,w,h,t)
          if not mon or not mon.active then return end
          local slot=n;n=n+1;return card(oldEnemy,mon,t,'enemy',slot)
        end
        br.drawPlayerHud=function(_,mon,x,y,w,h,t) return card(oldPlayer,mon,t,'player',0) end
        original(game,state,800,600,theme,sub,{gameX=0,gameY=0,gameWidth=800,gameHeight=600,width=800,height=600})
      end)
      br.consoleBand,br.drawOpponentHud,br.drawPlayerHud=oldBand,oldEnemy,oldPlayer
      if compact then br.drawActionDeck=oldAction;Layout.drawTextWrapped=oldWrapped end
      if depth and g.getStackDepth then while g.getStackDepth()>depth do g.pop() end elseif pushed then g.pop() end
      if not success then
        if ctx.report then ctx.report('Omni HUD layout fallback: '..tostring(err)) end
        return original(game,state,vw,vh,theme,sub,viewport)
      end
  end
  -- Do not replace Omni's main render hook or call its renderer twice. Its
  -- normal hook invokes this wrapper when (and only when) it draws battle UI.
  function M.arm(ctx,g,responsive,st,UI,report,valid)
    M.disarm()
    if not ctx or not responsive then return end
    ctx.g,ctx.st,ctx.UI,ctx.report,ctx.valid=g,st,UI,report,valid
    local overlay=ctx.overlay
    if not binding or binding.overlay~=overlay or overlay.drawBattle~=binding.wrapper then
      local original=overlay.drawBattle
      if type(original)~='function' then return end
      local wrapper=function(game,state,vw,vh,theme,sub,viewport)
        local a=armed
        if not a or a.overlay~=overlay or a.st~=state or (a.valid and not a.valid()) then
          return original(game,state,vw,vh,theme,sub,viewport)
        end
        return drawDocked(a,original,a.g,game,state,vw,vh,theme,sub,viewport)
      end
      binding={overlay=overlay,wrapper=wrapper}
      overlay.drawBattle=wrapper
    end
    armed=ctx
  end
  return M
end
