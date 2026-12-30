# TV test checklist (Cast path, real iPhone and TV)

Broadcast does not work in the Simulator, so this has to be run by hand.

## Before you start

- [ ] In the [Cast console](https://cast.google.com/publish), receiver `02DE7020` is **published**, or this TV's serial
      number is listed as a test device. After adding a device, wait about 15 minutes and restart the TV.
- [ ] iPhone and TV are on the same Wi-Fi network (not a guest network); VPN off.
- [ ] The build under test is installed. Note its version and build number (below).

## Connect

- [ ] First launch asks for Local Network access. Allow it.
- [ ] No camera permission prompt appears at any point.
- [ ] There is no "LAN Test" tab (Release builds).
- [ ] The TV appears under Available Devices within 10 seconds.
- [ ] Tap it: the receiver opens on the TV and shows a pairing code. No debug log text is visible on the TV.
- [ ] Start the screen broadcast: the TV shows the iPhone screen within 10 seconds.

## Stability

- [ ] Stop and reconnect 10 times. Successful connects: ___ / 10 (target 9 or more).
- [ ] Mirror for 10 minutes without a drop.
- [ ] Switch to other apps (Home Screen, Photos, Safari): mirroring continues.
- [ ] Leave the iPhone untouched for 3 minutes: it does not lock and mirroring continues.
- [ ] Lock the iPhone by hand, unlock, and note what happens.
- [ ] Delay is acceptable for photos and browsing. Rough delay: ___ seconds.

## Stop and recover

- [ ] "Stop Casting" clears the TV.
- [ ] Stop the broadcast from the iOS status bar instead: the app and TV recover.
- [ ] Turn Wi-Fi off for 10 seconds while mirroring, then on: note whether it recovers or needs a restart.
- [ ] Force-quit the app, reopen, connect again.

## Known limits (not failures)

No TV audio, and the picture does not rotate with the phone (see `ROADMAP.md`).

## Result

| Date | Build | TV model | Connects (of 10) | 10-minute run | Notes |
|---|---|---|---|---|---|
|  |  |  |  |  |  |

Record a short video of iPhone and TV together during a passing run; App Review may ask for it.
