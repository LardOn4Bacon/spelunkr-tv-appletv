# spelunkr-tv-appletv

A native tvOS app that plays a free cable dial of themed channels made from Internet Archive videos. Every viewer with the same lineup sees the same second of the same tape, because the schedule is a function of the lineup and the clock. No server is asked what is on.

Inspired by [spelunkr.tv](https://spelunkr.tv).

Open `Spelunkr.xcodeproj`. The app is SwiftUI for tvOS 17 and links the local `SpelunkrCore` package in this repo. Signing is automatic and no team is set in the project. The rules for the schedule are in [docs/RULES.md](docs/RULES.md). The sample lineup is our own tapes from archive.org.

On launch the app tunes the first channel on the dial (Saturday Morning) to the live offset from `SpelunkrCore`. A break shows an up-next card for the length of the gap, then the next tape starts at the right second. Swipe or press up and down on the Siri Remote to change channel. The player re-checks every 10 seconds and seeks again only when it is more than 8 seconds off. A `Date` header from archive.org corrects the clock when it disagrees with the local midpoint by more than 2 seconds.

## Run it in Xcode

On a Mac, open `Spelunkr.xcodeproj`. Choose an Apple TV simulator from the run destination, then Run.

For a real Apple TV, pair it in Xcode: Window > Devices and Simulators, and on the Apple TV open Settings > Remotes and Devices > Remote App and Devices. Select the Spelunkr target, set your team under Signing & Capabilities (signing stays automatic), pick the paired Apple TV as the run destination, and Run.

## Package

`SpelunkrCore` is the schedule engine. It builds for tvOS 17 and macOS 14. The sources are Foundation only, so the package tests also run on Linux.

```sh
swift test
```

The engine can tell you, for any UTC instant, which version is on, whether that moment is a tape or a break, and the media offset (`inS` plus how far the tape has aired).
