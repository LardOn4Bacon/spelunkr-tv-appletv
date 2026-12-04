# Schedule rules

This is the sync rule the app will share. It follows the behavior recovered by watching spelunkr.tv: every viewer with the same lineup and the same clock is on the same tape at the same second, and nothing asks a server what is playing. The lineup, the epochs, and the tapes are ours. The break between tapes is a fixed length, not a script that picks a different card each time.

Time is UTC. A time zone can change how a clock is drawn. It never changes which tape is on.

## Lineup

A channel has a dial number from 1 to 999, a name, a one-line theme, and one or more versions of its tape list. Channels are shown in dial order. The same dial would be ordered by channel id; the shipped lineup does not reuse a dial.

Each version has:

- `effectiveAt`, the instant it becomes the version on air
- `epoch`, the instant its first cycle begins
- `startIndex`, the tape that first cycle starts on
- an ordered list of tapes

Those two instants are often the same. They are allowed to differ. Publishing a new version re-anchors the channel: it gets its own epoch and its own start index, so an edit does not throw viewers to a different second of the old list.

A tape has an archive.org identifier, a file name, a whole-second duration, and `inS`. The duration is how long the tape occupies the schedule. It is the real file length rounded down, and it is never longer than the file. `inS` is the whole-second point in the file where that stretch begins. Zero means the file plays from the start. The player seeks to `inS` plus the offset into the airing. The in-point does not change when the tape starts or ends on the schedule.

## Which version is on

Use the version with the latest `effectiveAt` that is still at or before now. If two versions share that instant, the one listed later wins. If every version is still in the future, use the oldest.

If now is earlier than that version's epoch, the channel is not on the air yet. Cycle 0 begins at the epoch, on the tape at `startIndex`. History before the epoch is not built here.

## Cycles

Cycle 0 starts at the epoch and plays from `startIndex` through the end of the list.

Each later cycle starts when the previous one ends and plays the whole list from the first tape. The break after cycle 0's last tape leads into the first tape of the list, not back to `startIndex`.

There is no day-parting. The list loops by these cycles forever.

## Breaks count as airtime

Every tape is followed by a break, including the last tape of a cycle. The break delays everything after it. A model that only adds up the tape lengths will land on the wrong tape, or on the right tape at the wrong second.

The break is a whole number of seconds, so the grid stays on exact milliseconds. The clock itself is millisecond-precise, so the offset inside a tape or a break can be a fraction of a second.

The lineup carries a default break. A channel may override it. Zero means the next tape starts the moment the previous one ends, and no break entry is inserted.

A channel may also declare a block, with a length and a shorter "up next" card:

- After a tape, add that tape's length to the block total.
- If the total is still under the block length and this is not the last tape of the cycle, the break is the up-next card. The card's length is added to the block total.
- Otherwise the break is the channel's normal gap, and the block total goes back to zero.

The card and the gap are both airtime. The next cycle starts with the block total at zero.

## What is playing

Find the cycle that contains now, then the tape or break inside it. Tape entries and breaks are half-open: the end instant belongs to whatever comes next.

For a tape, the offset is how long the tape has been on the air. The media time is `inS` plus that offset. For a break, nothing is playing; the result names the tape that comes next.

If a newer version becomes effective before the current tape or break would naturally finish, that entry ends at the newer version's `effectiveAt`. The offset does not jump. The time remaining gets shorter. At the newer instant, the new version's own cycle 0 is what is on.

## Drift

On a tune, seek to the media time the schedule wants. After that, look again every 10 seconds. Seek again only when the player's media time and the wanted media time differ by more than 8 seconds. A difference of 8 seconds or less is left alone. Between looks, a large drift does not seek either.

## Server clock

The device clock is the clock. To check it, read the HTTP `Date` header and compare it with the local time at the midpoint of that request, halfway between send and receive. If they differ by more than 2 seconds, add the difference to the device clock. If they differ by 2 seconds or less, or the header is missing, leave the clock alone. The correction is then rounded to the nearest millisecond.

This package does not send the request. It only decides what a measured header means.

## Sample lineup

`Sources/SpelunkrCore/Resources/lineup.json` is our own lineup: all 39 dials, with our own archive.org tapes. The default break is 8 seconds. Homeroom is a block of 1200 seconds with a 5 second up-next card. Fallout Shelter has a second version, effective 2026-06-01, whose first cycle starts on the second tape.

`duration` is the archive.org length rounded down. `measuredSeconds` is that measurement and is not read by the scheduler. Each file we shipped answered a byte-range request as `video/mp4` with `ftyp` and `avc1` in the first 64 KB. The package test checks that every channel has at least one tape, every duration is a positive whole number of seconds, and every file name ends in `.mp4`. `scripts/check_lineup_urls.py` sends a HEAD request for each file. That script is not part of the pull-request build. Run it with the Lineup URLs workflow when you want to recheck the links.

Saturday Morning still opens on The Skeleton Dance (331 seconds), then an 8 second gap, then The Karnival Kid. Happy Trees is three chapter-length tapes from one item, because the single-episode files found for that show were WebM rather than h.264 mp4.

Playback asks `https://archive.org/download/{id}/{file}` with the file name percent-encoded, and follows the redirect. The data-node host is not saved.

## Not in this step

Seeded bump cards, ad breaks, guide history before the epoch, DVR pause and scrub, load timeouts, and the player UI are not part of this package. The drift rule and the clock rule above are the decisions those later pieces will call.
