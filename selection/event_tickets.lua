-- Native FRLG ticket items and authorization; never touch shown/capture flags.
local M={mystic={item=370,received=0x2A8,ship=0x84A,name='MysticTicket'},aurora={item=371,received=0x2A7,ship=0x84B,name='AuroraTicket'},eon={item=275,name='Eon Ticket'},oldsea={questFlag=0x2A9,name='Old Sea Map'}}
function M.has(vm,t)
 local a=vm and vm.adapters
 if not a or type(a.checkItem)~='function' then return nil end
 local ok,result=pcall(a.checkItem,t.item,1)
 if not ok then return nil end
 return result==true or result==1
end
function M.authorize(vm,t,Flags)
 if M.has(vm,t)~=true then return false end
 -- Eon Ticket is a real FRLG key item but has no native ferry flag.
 for _,id in ipairs({t.received,t.ship}) do
  local v=Flags.getFlag(vm.store,vm.ctx,id)
  if v~=true and v~=1 then Flags.setFlag(vm.store,vm.ctx,id,true) end
 end
 return true
end
function M.grant(vm,t,Flags)
 -- Old Sea Map is absent from FRLG's native item table. Use its reserved
 -- receipt flag as a save-backed quest token; never write an invalid item.
 if t.questFlag then
  local v=Flags.getFlag(vm.store,vm.ctx,t.questFlag)
  if v==true or v==1 then return true,false end
  local ok=pcall(Flags.setFlag,vm.store,vm.ctx,t.questFlag,true)
  if not ok then return false,false end
  v=Flags.getFlag(vm.store,vm.ctx,t.questFlag)
  local recorded=v==true or v==1
  return recorded,recorded
 end
 local present=M.has(vm,t)
 if present==nil then return false,false end
 if present then return M.authorize(vm,t,Flags),false end
 local a=vm.adapters
 if type(a.modifyItem)~='function' then return false,false end
 -- Use the same adapter as the engine additem opcode, not raw bag mutation.
 local ok=pcall(a.modifyItem,'additem',t.item,1)
 if not ok or M.has(vm,t)~=true then return false,false end
 return M.authorize(vm,t,Flags),true
end
return M
