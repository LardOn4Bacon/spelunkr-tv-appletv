# spelunkr-tv-appletv

A native tvOS app that plays a free cable dial of themed channels made from Internet Archive videos. Every viewer with the same lineup sees the same second of the same tape, because the schedule is a function of the lineup and the clock. No server is asked what is on.

Inspired by [spelunkr.tv](https://spelunkr.tv).

This step is the sync engine only, as the Swift package `SpelunkrCore`. There is no UI. The rules are written out in [docs/RULES.md](docs/RULES.md). The sample lineup in `Sources/SpelunkrCore/Resources/lineup.json` is our own: the channel themes follow the recovered dial, and the tapes are archive.org items chosen and timed for this package. Streams will come straight from archive.org.

## Package

`SpelunkrCore` builds for tvOS 17 and for macOS 14, which is where the tests run. The sources are Foundation only, so the same tests run on Linux.

```sh
swift test
```

The engine can tell you, for any UTC instant, which version is on, whether that moment is a tape or a break, and the media offset (`inS` plus how far the tape has aired). Breaks are airtime. Cycle 0 starts at `startIndex`; later cycles play the full list. A newer version clips the entry it interrupts. Playback re-checks every 10 seconds and re-seeks only when the drift is over 8 seconds. An HTTP `Date` header moves the clock only when it disagrees with the local midpoint by more than 2 seconds.
