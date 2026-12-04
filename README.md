# spelunkr-tv-appletv

A native tvOS app that plays a free cable dial of themed channels made from Internet Archive videos. Every viewer with the same lineup sees the same second of the same tape, because the schedule is a function of the lineup and the clock. No server is asked what is on.

Inspired by [spelunkr.tv](https://spelunkr.tv).

Open `Spelunkr.xcodeproj`. The app is SwiftUI for tvOS 17 and links the local `SpelunkrCore` package in this repo. Signing is automatic and no team is set in the project. The rules for the schedule are in [docs/RULES.md](docs/RULES.md). The sample lineup is our own tapes from archive.org.

On launch the app tunes the first channel on the dial (Holiday Spirit, dial 1) to the live offset from `SpelunkrCore`. A break shows an up-next card for the length of the gap, then the next tape starts at the right second. Swipe or press up and down on the Siri Remote to change channel. Menu opens the guide; Menu again returns to the picture. The player re-checks every 10 seconds and seeks again only when it is more than 8 seconds off. A `Date` header from archive.org corrects the clock when it disagrees with the local midpoint by more than 2 seconds.

## Run it in Xcode

You need Xcode 15 or newer. Xcode 15 is the first release with the tvOS 17 SDK. The app deploys to tvOS 17, and `SpelunkrCore` is Swift tools version 5.9.

On a Mac, open `Spelunkr.xcodeproj`. The project uses the `SpelunkrCore` package in this same folder, so a downloaded zip of the repository opens without changing any paths. Signing is automatic and the project does not set a development team. Choose an Apple TV simulator from the run destination, then Run.

For a real Apple TV, pair it in Xcode: Window > Devices and Simulators, and on the Apple TV open Settings > Remotes and Devices > Remote App and Devices. Select the Spelunkr target, set your team under Signing & Capabilities (signing stays automatic), pick the paired Apple TV as the run destination, and Run.

## Remote

- Swipe or press up and down to change channel. The dial wraps at both ends.
- Menu, from the picture, opens the guide. Menu from the guide or the number pad returns to the picture.
- In the guide, move across a row to travel through that channel's tapes, and up or down to change rows. Click a row or a program to tune that channel live. Earlier and Later shift the window by half an hour. The window opens on the current half hour and never looks more than 24 hours ahead. 1h, 3h, and 6h change the zoom. Column lines stay on the half hour.
- Press Play/Pause twice quickly to jump to the last channel. The Last button on the channel banner does the same thing.
- The channel banner is a lower-third bar. It appears at launch and whenever the channel changes, then fades after about 4 seconds. It stays up only while Numbers, Last, or Picture is highlighted, and fades 4 seconds after focus returns to the picture. Press Left from the picture to highlight Numbers. Down, Up, or Menu leaves the banner and returns to the picture. Select on the picture opens the number pad, and holding Select does the same. The buttons sit beside the channel, the current title, and the time left. A number is taken after 1.5 seconds of silence, as soon as the third digit is in, or when you press OK. An unknown number stays on the current channel and shows "No channel". Digit keys from a hardware keyboard are taken the same way.
- Menu from the picture opens the guide. A live preview of the tuned channel plays in the header from the same player, with the focused program's title and time beside it. Select a program to tune that channel and return to the full picture.
- Picture, on the banner, cycles Fit, Zoom, and Stretch. Fit keeps the tape's shape inside the 16:9 frame. Zoom fills that frame and crops the edges. Stretch fills the frame and ignores the tape's shape, which helps a 4:3 tape. The choice is remembered. Apple TV still outputs 16:9. A 21:9 monitor has to stretch that signal with the monitor's own aspect setting; Stretch does not change the shape of the signal leaving the Apple TV.

## Package

`SpelunkrCore` is the schedule engine. It builds for tvOS 17 and macOS 14. The sources are Foundation only, so the package tests also run on Linux.

```sh
swift test
```

The engine can tell you, for any UTC instant, which version is on, whether that moment is a tape or a break, and the media offset (`inS` plus how far the tape has aired).

## What to test

On an Apple TV simulator, and on a paired Apple TV if you have one:

- Launch. A static tuning slate comes up, then a picture on the last channel you watched. The first launch is Holiday Spirit, dial 1.
- Change channel with up and down. The slate comes back for the new channel, the number and name show, and the dial wraps at both ends.
- Menu opens the guide. Move between rows and along a row. Click a program to tune it. 1h, 3h, and 6h change the zoom. Menu returns to the picture.
- Enter a channel number, including one that does not exist. Three digits tune immediately. One or two digits wait about a second and a half.
- Play/Pause twice, or the Last button, returns to the previous channel.
- Force-quit and launch again. The channel you were on comes back.
- Leave a tape playing across a break. An up-next card shows, then the next tape starts on time.
- If a file will not start, the slate stays up and the app tries the same tape twice more. After that it shows Signal lost until the schedule moves to the next entry. The channel does not skip ahead.
- Spot-check a few themes: Saturday Morning (dial 2), Computer Chronicles (13), Final Frontier (50), Dusty Trails (100), and Henshin (301). Suplex (500), Kersplat (36), and Late Nite Swimclub (54) each carry a few dozen archive.org tapes of their own: wrestling broadcasts, kids' game shows, and late-night cartoons.
