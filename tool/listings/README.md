# Store listing capture

Seeds disposable staging accounts with fictional notes, drives the real app,
and writes the store screenshots: eight scenes, in English and Simplified
Chinese, with and without a caption. It never runs in CI or in the ordinary
test suite.

| Script | Host | Sets |
| --- | --- | --- |
| `run.sh` | Linux with `xvfb-run` | iPhone 6.9″ (1320×2868), Play phone (1296×2304, 9:16) |
| `run_ipad.sh` | macOS with a Simulator (macmini; mbp15 only when macmini is down) | iPad 13″ (2064×2752) |

## Run it

Use a clean checkout: the scripts write `.env`, delete it at the end, and
refuse to start when there is one already. Both need Flutter, `curl`, `jq` and
Pillow (`python3 -m pip install Pillow`).

```bash
export LISTING_USERNAME='capture-name'   # at most 17 characters
export LISTING_PASSWORD='a-throwaway-password'
tool/listings/run.sh
```

The accounts are `$LISTING_USERNAME-en` and `$LISTING_USERNAME-zh`; the first
run registers them. **Every note in them is deleted on each run**, so use names
that exist only for this. Run one script at a time and with the same names: the
tag scene also shows the public notes of other accounts with that tag.

The output is in `tool/listings/out/` (ignored by git), or in
`LISTING_EVIDENCE_DIR`:

- `screenshots/<profile>/<language>/{captioned,plain}/<scene>.png`: the set;
- `contact-sheets/<profile>-<language>.jpg`: one image per set, for review;
- `raw/`: the app pixels before the captions;
- `runner-*.log`: may contain the password and tokens, so do not share it.

Copies of the contact sheets are in `listings/contact-sheets/`.

## Change a caption

Captions are in `captions.json`. A new caption needs no new capture and changes
only the band of the images. Run this, or the same with `run_ipad.sh`, on the
host that has the `raw/` files:

```bash
tool/listings/run.sh --compose-only
```

The caption font is Baloo 2 for English. For Chinese it is Noto Sans CJK on
Linux and Hiragino Sans GB on macOS, or the file in `LISTING_CHINESE_FONT`. For
one font in all sets, copy the `raw/` files of the iPad to Linux and run
`run_ipad.sh --compose-only` there.

Sizes and the band colour are in `profiles.json`.

All sets draw the app at three pixels per point. A real 13-inch iPad uses two:
there the notes fill only part of the page, the text is too small for a store
page, and Settings shows the plan card. The iPad images therefore show the app
larger than the device does by default.

## Scenes

| Scene | Screen |
| --- | --- |
| `1-memories` | Memories, at the note of five years ago, with a photo |
| `2-sync` | Settings, at the Telegram, Mastodon, Fanfou and Ember rows |
| `3-backfill` | The page of a past day, with a photo and the Add Memory button |
| `4-search` | A search that finds notes by meaning |
| `5-linked` | A note with its linked notes |
| `6-tag` | A tag used over the years |
| `7-day` | The page of yesterday, a full day |
| `8-private` | The notes list with today's private notes |

Scene 4 fails when the server searches by words only: the query shares no word
with the note it must find. Semantic search must be on at the server before the
accounts are seeded, because a note gets its vector when it is written.

Scene 8 must not be uploaded to a store before SHUKE-LABS/HappyNotes.Api#293 is
live.

## Notes and photos

`notes.json` holds the notes in both languages. All of them are made up; never
copy a real note into it. Dates are relative to the day of the capture (`-5y`,
`-1d`) or fixed. Keep at most 60 notes: more than one page of notes puts page
buttons over the text.

The photos in `assets/photos/` are CC0; `SOURCES.md` there records the source
of each. The notes link to them on this machine: the script serves the folder on
`127.0.0.1` during the capture, and nothing is uploaded.

## Nothing may sync out

The seeder creates no sync account. It checks both accounts for a Telegram,
Mastodon, Fanfou or Ember account before it writes, and stops without writing a
note when it finds one. It only talks to the staging API or to this machine.

## Checks

`validate_screenshots.py` runs at the end of each script. It checks that the set
is complete, the sizes, that no file has an alpha channel, that the band is
under 20% of the height, and that the lowest 10% of the screen (above the
navigation bar) is not empty. `python3 tool/listings/test_listings.py` tests the
sync check, the host check and the caption band without the app.

## iPad host

`run_ipad.sh` uses the `iPad Pro 13-inch (M5)` Simulator, or the one in
`LISTING_IPAD_SIMULATOR_NAME` or `LISTING_IPAD_SIMULATOR_UDID`. Without `rustc`
on `PATH` it uses the rustup toolchain `1.99.0`, or `LISTING_RUST_TOOLCHAIN`.
Flutter keeps the password in the ignored build settings of the checkout, so
delete the checkout, or use a new password, on a shared host.

macOS asks on its own screen before each program of a new Homebrew Flutter runs
for the first time. A run over ssh hangs until someone allows them there.
