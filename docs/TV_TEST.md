# TV test checklist: AndroidTV Cast 1.0 (4)

Real iPhone and real TV only; screen broadcast does not work in the Simulator.

## Before you start

- [ ] TestFlight shows **1.0 (4)**. Builds 2 and 3 are too old.
- [ ] The TV has internet access. It loads the receiver page from GitHub Pages. Receiver `02DE7020` is published, so the TV
      does not need to be registered in the Cast console.
- [ ] iPhone and TV are on the same Wi-Fi network (not a guest network); VPN off.
- [ ] Note the iPhone model, iOS version and TV model in the table below.
- [ ] Delete the app and reinstall it, so the permission question appears.

## Connect

- [ ] The Home Screen name and the title in the app are "AndroidTV Cast".
- [ ] First launch asks for Local Network access. Allow it. No camera or microphone question appears at any point.
- [ ] There is only a "Cast" tab, no "LAN Test" tab.
- [ ] The TV appears under **Available Devices** within 10 seconds.
- [ ] Tap the TV, then **Connect to TV**. The TV shows a 6-digit code. You do not type it; the app reads it.
- [ ] The app shows "Ready to cast — tap the button below". Tap the round button, then **Start Broadcast**.
- [ ] The TV shows the iPhone screen within 10 seconds.
- [ ] The app changes to "Live" and "Mirroring to (TV name)".

## Ten connects

Known in build 4: **Stop Casting** ends the TV session but does not stop the iPhone's own screen broadcast. So for each round:

1. Connect and start the broadcast as above. Wait for the picture.
2. Tap **Stop Casting**.
3. If iOS still shows the recording indicator, tap it and stop the broadcast.

- [ ] Successful connects: ___ / 10 (target 9 or more).
- [ ] Rounds where the recording indicator stayed on after Stop Casting: ___ / 10.
- [ ] Rounds where the TV showed the picture but the app stayed on "Ready to cast": ___ / 10. Do not tap the round button again
      in that case; it offers to stop the broadcast.

## Ten minutes

Start this only when the app shows "Live". On "Ready to cast" the iPhone can lock itself, which interrupts the picture.

- [ ] Mirror for 10 minutes without a drop, switching between the Home Screen, Photos and Safari.
- [ ] In the app, on "Live": leave the iPhone untouched for 3 minutes. It does not lock and mirroring continues.
- [ ] Delay is acceptable for photos and browsing. Rough delay: ___ seconds.

## Stop and recover (note what happens; these do not block the video)

- [ ] **Stop Casting** clears the TV.
- [ ] Stop the broadcast from iOS instead. Build 4's app keeps showing "Live"; tap Stop Casting before connecting again.
- [ ] Lock the iPhone by hand, then unlock it.
- [ ] Turn Wi-Fi off for 10 seconds while mirroring, then on.
- [ ] Force-quit the app, reopen it and connect again.

## Known limits (not failures)

- No sound on the TV.
- The picture stays in portrait when the iPhone is turned (see `ROADMAP.md`).
- Apps that block screen capture, such as some video apps, show a blank picture.

## Result

| Date | Build | iPhone / iOS | TV model | Connects (of 10) | 10-minute run | Notes |
|---|---|---|---|---|---|---|
|  |  |  |  |  |  |  |

App Review asked for a video of this on a real device (Guideline 2.1). Film it with a second phone, only after this passes.
