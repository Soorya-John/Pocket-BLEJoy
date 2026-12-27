# Pocket BLEJoy

A monochrome EdgeTX telemetry page for the RadioMaster Pocket ELRS. Only the exact simulator model name in BLEJoy.lua passes the guard. A duplicate with that same name would also pass. The two markers show Mode 2 stick inputs, not mixed channels or Windows feedback.

## Bench check

1. Leave aircraft and receivers powered off. Safely eject USB storage, unplug and restart the radio. Select the simulator model. Loading it alone must leave BLE off. Internal CRSF stays enabled, so normal RF can transmit before startup and after cancellation regardless of the model label. No power setting is written by this script.
2. Press TELE from home. The visible page scans the TX, clicks BLE Joystick once and answers any confirmation automatically. ACTIVE means ELRS reports command state 2. It cannot verify advertising, pairing or PC connection.
3. Pair ExpressLRS Joystick in Windows Bluetooth settings. Run joy.cpl and check axes, then calibrate in Uncrashed.
4. Tap RTN to request cancellation, then hold RTN to return home if needed. Wait for the module to restart. Verify Windows stops receiving inputs. If uncertain, fully power-cycle the radio with USB disconnected before changing models.

## Behavior and limits

Only run() starts discovery or activation. Background cleanup attempts cancellation after one second without foreground calls. A stalled UI can trigger that fallback. Long RTN can bypass Lua, and unloading a model or losing CRSF can prevent cleanup. Cancellation is best effort. The referenced ELRS releases schedule a reboot after 400 ms when cancelling a running joystick. Normal RF may resume. A timeout after sending a command leaves module state uncertain. Power-cycle before retrying.

The script pings for the ELRS TX signature, reads numbered CRSF fields including chunks, and matches visible command type 13 and the exact BLE Joystick label. It tries the V3 script sender address first, then the standard handset address if the first field times out. Writes use click 1, confirm 4 only on request, query 6 and cancel 5. Missing acknowledgements never repeat click. Unknown fields, absent replies and stale running feedback fail closed on screen. Avoid competing CRSF tools. Unsupported firmware or a renamed command may prevent activation.

## Deployment and rollback

Back up the simulator model first. Copy BLEJoy.lua into SCRIPTS/TELEMETRY and select BLEJoy as the sole script screen. Internal CRSF must already work. Restore the original simulator YAML from the timestamped local backup to undo the change, then remove BLEJoy.lua and any generated BLEJoy.luac. Save later model edits separately before restoring. Restart after safely ejecting.

Run python test.py with Lupa installed. Lua 5.2 mocks check guard, chunking, confirmation, already-running state, lost replies, timeout and cancellation. Hardware behavior and installed module version remain unverified.

## References

- [ELRS discussion 2927](https://github.com/ExpressLRS/ExpressLRS/discussions/2927)
- [ELRS 3.6.3 command handler](https://github.com/ExpressLRS/ExpressLRS/blob/3.6.3/src/lib/LUA/tx_devLUA.cpp) and [BLE implementation](https://github.com/ExpressLRS/ExpressLRS/blob/3.6.3/src/lib/BLE/devBLE.cpp)
- [ELRS 4.1.0 handler](https://github.com/ExpressLRS/ExpressLRS/blob/4.1.0/src/lib/tx-crsf/TXModuleParameters.cpp) and [Lua client](https://github.com/ExpressLRS/ExpressLRS/blob/4.1.0/src/lua/elrs.lua)
- EdgeTX 2.12.6 [telemetry navigation](https://github.com/EdgeTX/edgetx/blob/v2.12.6/radio/src/gui/common/stdlcd/view_telemetry.cpp), [Lua scheduling](https://github.com/EdgeTX/edgetx/blob/v2.12.6/radio/src/lua/interface.cpp) and [CRSF API](https://github.com/EdgeTX/edgetx/blob/v2.12.6/radio/src/lua/api_general.cpp)
