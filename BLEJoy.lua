-- EdgeTX monochrome telemetry, Mode 2. Times are in 10 ms ticks.
local tx, source = 0xEE, 0xEF
local phase, note, id, count, chunk, remaining, bytes
local due, deadline, attempts, action, interval, lastRun, cancelUntil
local function allowed()
  return model.getInfo().name == "SiM - 0mW"
end

local function fail(reason)
  phase, note = "ERROR", reason
end

local function resetField()
  chunk, remaining, bytes, attempts = 0, nil, {}, 0
end

local function start(now)
  phase, note, id, count, action = "INITIALIZING", "Finding ELRS", nil, nil, nil
  due, deadline, source = now, now+1500, 0xEF
  resetField()
end

local function stop(now)
  if id and action then cancelUntil = now+80 end
  fail("Hold RTN to leave")
end

local function cancel(now)
  if now >= cancelUntil or crossfireTelemetryPush(0x2D,{tx,source,id,5}) then
    cancelUntil, action = nil, nil
  end
end

local function receive(cmd,d,now)
  if not d or d[2] ~= tx then return end
  if not count then
    if cmd ~= 0x29 or attempts == 0 then return end
    local p = 3
    while d[p] and d[p] ~= 0 do p=p+1 end
    p=p+1
    if not d[p+12] or string.char(d[p],d[p+1],d[p+2],d[p+3]) ~= "ELRS" then return end
    count, id, attempts, due = d[p+12], 1, 0, now+4
    if count == 0 then fail("No ELRS fields") end
    return
  end
  if cmd ~= 0x2B or d[3] ~= id or not d[5] or attempts == 0 then return end
  if remaining and remaining ~= d[4] then return end
  if #bytes + #d - 4 > 512 then return fail("Field too large") end
  for i=5,#d do bytes[#bytes+1]=d[i] end
  attempts, due = 0, now+4
  if d[4] > 0 then
    remaining, chunk = d[4]-1, chunk+1
    return
  end
  local b = bytes
  resetField()
  local name = "BLE Joystick"
  local match = b[2] == 13 and b[3+#name] == 0
  for i=1,#name do
    if b[i+2] ~= string.byte(name,i) then match=false break end
  end
  if not match then
    if action then
      action=nil
      return fail("Field changed")
    end
    id=id+1
    if id > count then fail("No BLE command") end
    return
  end
  local status, timeout = b[4+#name], b[5+#name]
  if not timeout then return fail("Bad BLE reply") end
  interval=math.max(50,timeout)
  if status == 2 then
    phase, note, action = "ACTIVE", "ELRS running", 6
    due, deadline = now+math.max(interval,150), now+math.max(interval,150)+250
  elseif status == 0 and not action then
    phase, note, action, deadline = "STARTING","BLE request",1,now+500
  elseif status == 3 and action == 1 then
    action=4
  elseif status == 1 or status == 4 then
    action, due = 6, now+interval
    phase, note = "STARTING","Waiting for ELRS"
  else
    fail("BLE not running")
  end
end

local function update(now)
  if now >= deadline then return fail(count and "ELRS timeout" or "No ELRS reply") end
  for i=1,4 do
    local cmd,d=crossfireTelemetryPop()
    if not cmd then break end
    receive(cmd,d,now)
    if phase=="ERROR" then return end
  end
  if now < due then return end
  if attempts >= 3 then
    if id==1 and chunk==0 and not action and source==0xEF then
      source, attempts=0xEA,0
    else
      return fail(count and "ELRS timeout" or "No ELRS reply")
    end
  end
  local cmd, data
  if not count then
    cmd,data=0x28,{0,0xEA}
  elseif not action or chunk>0 then
    if not action then note="Field "..id.."/"..count end
    cmd,data=0x2C,{tx,source,id,chunk}
  else
    -- Lost acknowledgement: query instead of repeating click or confirm.
    cmd,data=0x2D,{tx,source,id,attempts>0 and 6 or action}
  end
  local sent=crossfireTelemetryPush(cmd,data)
  if sent==nil then return fail("CRSF disabled") end
  due=now+5
  if sent then
    attempts=attempts+1
    due=now+(action and interval or 45)
  end
end

local function stick(x,h,v)
  lcd.drawRectangle(x,16,25,25)
  lcd.drawLine(x+1,28,x+23,28,DOTTED,FORCE)
  lcd.drawLine(x+12,17,x+12,39,DOTTED,FORCE)
  lcd.drawFilledRectangle(x+11+math.floor(getValue(h)*10/1024),
    27-math.floor(getValue(v)*10/1024),3,3)
end

local function draw()
  lcd.clear()
  lcd.drawText(2,1,"BLE JOYSTICK",INVERS)
  lcd.drawText(94,1,string.format("%.1fV",getValue("tx-voltage")),SMLSIZE)
  lcd.drawLine(0,10,127,10,SOLID,FORCE)
  stick(2,"rud","thr")
  stick(101,"ail","ele")
  local function line(x,y,a,b) lcd.drawLine(x,y,a,b,SOLID,FORCE) end
  line(63,13,63,29)
  line(63,13,69,18)
  line(69,18,57,26)
  line(57,16,69,24)
  line(69,24,63,29)
  lcd.drawText(64,33,phase,CENTER+SMLSIZE)
  lcd.drawText(64,44,note,CENTER+SMLSIZE)
  line(0,53,127,53)
  lcd.drawText(2,56,"RTN BACK",SMLSIZE)
end

local function background()
  if not lastRun or not allowed() then return end
  local now=getTime()
  -- Background callbacks can also occur between foreground frames.
  if now-lastRun>100 then
    if phase then stop(now) phase=nil end
    if cancelUntil then cancel(now) end
    if not cancelUntil then lastRun=nil end
  end
end

local function run(event)
  local now=getTime()
  lastRun=now
  if not allowed() then
    fail("Wrong model")
  elseif not crossfireTelemetryPush or not crossfireTelemetryPop then
    fail("No CRSF API")
  else
    if not phase and cancelUntil then
      cancel(now)
      fail("Reopen after reboot")
    end
    if not phase then start(now) end
    if event==EVT_VIRTUAL_EXIT or event==EVT_EXIT_FIRST or event==EVT_EXIT_LONG then
      stop(now)
    end
    if cancelUntil then cancel(now)
    elseif phase~="ERROR" then update(now) end
  end
  draw()
  return 0
end

return {run=run,background=background}
