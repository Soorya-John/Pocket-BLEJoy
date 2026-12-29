from pathlib import Path
from lupa.lua52 import LuaRuntime

lua = LuaRuntime()
lua.globals().source = Path("BLEJoy.lua").read_text()
lua.execute("""
CENTER,SMLSIZE,EVT_VIRTUAL_EXIT=1,2,99
local name,now,queue,writes,status
model={getInfo=function() return {name=name} end}
function getTime() return now end
function getValue() return 0 end
lcd=setmetatable({drawText=function(x,y,s) if y==33 then status=s end end},
  {__index=function() return function() end end})
function crossfireTelemetryPop()
  if queue then local r=queue queue=nil return r[1],r[2] end
end
function crossfireTelemetryPush(c,d)
  assert(d[1]==238 or c==40)
  writes[#writes+1]={c,d[3],d[4]}
  return true
end
local function session()
  now,writes,name,queue=0,{},"SiM - 0mW",nil
  return assert(load(source))()
end
local s=session()
s.background()
assert(#writes==0)
name="SiM - Ble"
s.run(0)
assert(status=="ERROR" and #writes==0)
local function tick(n,event)
  now=now+n
  s.run(event or 0)
end
local function expect(c,id,v)
  local w=writes[#writes]
  assert(w[1]==c and w[2]==id and w[3]==v)
end
local function reply(step,label,kind)
  local t={239,238,2,0,0,kind or 13}
  for c in (label or "BLE Joystick"):gmatch(".") do t[#t+1]=c:byte() end
  t[#t+1]=0
  t[#t+1]=step
  t[#t+1]=50
  t[#t+1]=0
  queue={43,t}
  tick(1)
  tick(4)
end
local function discover()
  s=session()
  tick(0)
  expect(40)
  queue={41,{234,238,84,0,69,76,82,83,0,0,0,0,0,3,6,3,2,0}}
  tick(1)
  tick(4)
  expect(44,1,0)
  queue={43,{239,238,1,1,0,13,65}}
  tick(1)
  tick(4)
  expect(44,1,1)
  queue={43,{239,238,1,0,0,0,50,0}}
  tick(1)
  tick(4)
  expect(44,2,0)
end
-- A similar label, non-command or hidden command must never trigger a write.
for _,field in ipairs({{"BLE Joystick X",13},{"BLE Joystick",12},{"BLE Joystick",141}}) do
  discover()
  local before=#writes
  reply(0,field[1],field[2])
  tick(100)
  assert(status=="ERROR" and #writes==before)
end
discover()
reply(0)
expect(45,2,1)
reply(3)
expect(45,2,4)
reply(2)
assert(status=="ACTIVE")
tick(150)
expect(45,2,6)
tick(1,99)
expect(45,2,5)
local n=#writes
tick(100)
assert(#writes==n)
discover()
reply(2)
assert(status=="ACTIVE" and #writes==4)
now=now+110
s.background()
expect(45,2,5)
discover()
reply(0)
tick(51)
expect(45,2,6)
reply(2)
assert(status=="ACTIVE")
tick(410)
assert(status=="ERROR")
s=session()
for i=1,40 do tick(5) end
assert(status=="ERROR" and #writes==3)
""")
print("Lua 5.2 mock checks passed")
