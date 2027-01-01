# Changelog

_Generated from release tags with `bash bin/generate-changelog`._

## v2.46.2 (2027-01-02)

### Fixes
- fix: retry the iOS paste button and make long tag lists pickable (#346)

## v2.46.1 … v2.46.0 (2026-12-31)

### Features
- feat: switch each Mastodon and Fanfou sync rule on or off (#343) (#344)

### Fixes
- fix: keep the iOS paste button visible (#345)

## v2.45.0 … v2.44.0 (2026-12-30)

### Features
- feat: warn before private notes go to a public Telegram channel (#339) (#340)
- feat: drop the All Notes choice from Mastodon sync settings (#341) (#342)

## v2.43.0 … v2.39.0 (2026-12-27)

### Features
- feat: reach Import history from Settings (#325) (#326)
- feat: export my notes from Settings (#324) (#330)
- feat: set a first password from the profile page (#328) (#332)
- feat: capture eight captioned store scenes per language (#329) (#333)
- feat: lead web visitors to the phone app (#337) (#338)

### Fixes
- fix: label Fanfou's "All" sync option as public notes (#327) (#331)
- fix: open HappyNotes' own privacy and terms pages (#334) (#335)

### Docs
- docs: capture iPad listing pictures on macmini (#336)

## v2.38.2 … v2.34.0 (2026-12-26)

### Features
- feat: show more days and more text on the Memories tab (#308) (#309)
- feat: one labelled, translucent add-note button on every page (#310) (#313)
- feat: explain Add Memory and Add Comment on first use (#311) (#314)
- feat: sparrow app icon on every platform (#312) (#315)
- feat: paste on iOS without the permission question (#320) (#321)

### Fixes
- fix: one back from a shared note reaches home (#316) (#317)
- fix: give the web app its real name and description (#318)
- fix: support 16 KB memory pages on Android (#319)
- fix(android): show the app as "Happy Notes" on the home screen (#322)

### Other Changes
- ci: let Play review HappyNotes uploads automatically (#323)

## v2.33.3 … v2.32.0 (2026-12-25)

### Features
- feat: request a password reset from the login page (#290) (#293)
- feat: sign out other devices when the password is changed (#297) (#302)

### Fixes
- fix: report a rejected password change as a failure (#294) (#299)
- fix: send the session token only to HappyNotes servers (#295) (#300)
- fix: ask the user to sign in again when the session ends (#296) (#301)
- fix: use an unguessable OAuth state for Mastodon linking (#298) (#303)
- fix: keep an unsaved edit of a note when the app closes (#304) (#306)
- fix: ask the user when a note was changed on another device (#305) (#307)

## v2.31.2 … v2.30.0 (2026-12-24)

### Features
- feat: conditionally require password for account deletion (#259)
- feat: check for remote changes when the app resumes (#283) (#287)

### Fixes
- fix: stop sending edited note text to the remote log server (#268)
- fix: re-verify store purchases on login (#263) (#269)
- fix: show an error page when a note fails to load (#264) (#270)
- fix: keep the saved draft when opening a note from a tag (#265) (#272)
- fix: keep cached Home pages complete after an edit, add or delete (#266) (#274)
- fix: keep unsent drafts separate for each user (#267) (#275)
- fix: ask about every unsaved change on the note detail page (#271) (#277)
- fix: update Home after a change on another screen (#273) (#278)
- fix: keep newer edits and other pages when a slow save ends (#276) (#279)
- fix: show each tag and search page its own notes (#280) (#284)
- fix: reload Memories when it comes back into view (#281) (#285)
- fix: make Trash follow the server after a restore (#282) (#286)
- fix: keep the form after a failed sign-in (#288) (#291)
- fix: keep the session when the settings request fails at sign-in (#289) (#292)

### Other Changes
- Remove profile avatar feature (#261)

## v2.29.2 (2026-12-23)

### Fixes
- fix(ci): keep Sign in with Apple entitlement in the exported iOS IPA (#257)

## v2.29.1 (2026-12-22)

### Fixes
- fix: route quick action to new note editor (#256)

## v2.29.0 … v2.27.1 (2026-12-20)

### Features
- feat: add generic archive import skill (#253)
- feat: add web history import page (#254)

### Other Changes
- ci: add scheduled mobile release gate (#250)

## v2.27.0 … v2.25.18 (2026-12-19)

### Features
- feat(web): add store-gated native app entry (#247)
- feat: add dark mode theme selection (#248)

### Other Changes
- fix/issue 244 ios paste dyld (#245)

## v2.25.17 … v2.25.8 (2026-12-18)

### Fixes
- fix: precheck Pillow for listing capture (#235)
- fix: initialize mobile release signing paths (#237)
- fix(ci): configure macmini tools before tag validation (#238)
- fix(ci): avoid gh dependency in macmini tag validation (#239)
- fix(ci): tolerate missing default keychain on macmini (#240)
- fix(ci): support empty macmini keychain list (#241)
- fix(ci): avoid missing xcbeautify on macmini (#242)
- fix(ci): expose rustup proxies on macmini (#243)

### Other Changes
- implement/issue 229 listing screenshots (#231)
- ci: run iOS release on macmini (#234)

## v2.25.7 … v2.25.6 (2026-12-17)

### Other Changes
- fix/issue 225 listing screenshots (#226)
- Polish iOS listing screenshots with real sample content (#228)

## v2.25.5 (2026-12-13)

### Docs
- docs: add iOS listing screenshots for issue 223 (#224)

## v2.25.4 … v2.25.3 (2026-12-12)

### Fixes
- fix: preserve line breaks in rich paste (#220)

### Docs
- docs: add iOS App Store listing draft (#221) (#222)

## v2.25.2 … v2.22.0 (2026-12-11)

### Features
- feat: enable Google sign-in on iOS (#204)
- feat: page through note images in full-screen viewer (#210)
- feat: group consecutive note images into galleries (#212)
- feat: localize image viewer navigation tooltips (#214)

### Fixes
- fix: localize image upload errors (#207)

### Other Changes
- test: cover image upload in e2e smoke (#213)
- Add iOS Sign in with Apple authentication (#218)
- chore/issue 216 stop tracking ios flutter config (#219)

## v2.21.0 … v2.20.3 (2026-12-09)

### Features
- feat: disclose subscription renewal terms on paywall (#203)

### Other Changes
- chore: configure the subscription product id for mobile builds (#201)

## v2.20.2 … v2.18.8 (2026-12-07)

### Features
- feat(settings): add email verification prompt (#197)
- feat: localize full date headers for Chinese (#198)

### Fixes
- fix: clean up note detail editor visuals (#190)
- fix(web): allow Google sign-in touch activation (#191)
- fix(ci): unblock Flutter 3.50 mobile release (#192)
- fix: restore translucent page jump controls (#193)
- fix: refine settings localization copy (#194)
- fix: refresh notes when remote changes are detected (#195)
- fix: use API day count on memory postcards (#199)
- fix: hide floating controls while popup is open (#200)

### Other Changes
- ci: move workflows to Flutter 3.50 (#189)

## v2.18.7 … v2.18.3 (2026-12-06)

### Fixes
- fix: preserve markdown text styles (#173)
- fix: constrain HappyDialog content (#170) (#174)
- fix: restore locale-aware Memories dates (#171) (#175)

### Refactors
- refactor: remove obsolete public latest notes API (#176)

### Other Changes
- ci: test web with Flutter 3.50 (#179)

## v2.18.2 … v2.11.0 (2026-12-05)

### Features
- feat: localize English and Simplified Chinese UI (#120) (#126)
- feat: add HappyNotes theme design tokens (#157)
- feat: add sparrow empty states (#158)
- feat: redesign note editor and toolbar (#147) (#160)
- feat: redesign memories and note detail day views (#161)
- feat: redesign navigation and auth entry (#162)
- feat: redesign list chrome and pagination (#164)
- feat(settings): redesign external sync pages (#165)

### Fixes
- fix(ios): add photo and camera usage descriptions (#127)
- fix(ci): skip duplicate encryption metadata update (#128)
- fix(ios): target iOS 15 and Xcode 27 (#131)
- fix(l10n): preserve multi-placeholder argument order (#137)
- fix(ios): declare supported localizations (#132) (#138)
- fix(web): remove rough get-app card (#140)
- fix: use platform-specific paste shortcut (#155)
- fix: derive pagination layout from page width (#156)
- fix: make date headers open memories (#168)

### Refactors
- refactor: remove unreachable discovery client (#166)

### Other Changes
- ci(ios): report App Store Connect upload verdict (#129)
- Redesign note cards and navigation dialogs (#159)
- Redesign settings and subscription surfaces (#163)

## v2.10.1 … v2.10.0 (2026-12-04)

### Features
- feat: add iOS TestFlight release job (#121)

### Fixes
- fix: export iOS release with automatic signing (#122)

## v2.9.0 … v2.8.1 (2026-12-03)

### Features
- feat: simplify Ember account setup (#119)

### Fixes
- fix: bound Mastodon authorization polling (#110) (#114)
- fix: select Android subscription base plan (#115)
- fix: hide purchase for active entitlements (#116)
- fix: complete definitively rejected store purchases (#117)

## v2.8.0 … v2.7.9 (2026-12-02)

### Features
- feat: add entitlement subscription paywall (#109)

### Other Changes
- chore(web): move public origin links to shukelabs.com (#108)

## v2.7.8 … v2.7.7 (2026-12-01)

### Fixes
- fix(web): add viewport meta to splash (#104)

### Other Changes
- test: pin timezone-sensitive tests (#102)

## v2.7.6 … v2.7.5 (2026-11-30)

### Fixes
- fix(memories): step across DST by calendar day (#99)

### Performance
- perf(web): load timezone database as an asset (#100)

## v2.7.4 … v2.6.0 (2026-11-29)

### Features
- feat(web): add startup splash and local CanvasKit (#87)
- feat(home): add local-first note cache (#88)

### Fixes
- fix(home): ignore cached own writes in change probe (#91)
- fix(memories): use configured timezone for note days (#93)
- fix(home): prevent sync cursor backfill race (#94)

### Other Changes
- test(performance): warm timezone data before grouping benchmark (#96)

## v2.5.0 … v2.4.1 (2026-11-28)

### Features
- feat: add Ember sync mode toggle (#84)

### Fixes
- fix: prevent Play upload auto-review submission (#83)

## v2.4.0 … v2.3.0 (2026-11-27)

### Features
- feat: add in-app account deletion (#78)
- feat: upload Android bundle to Play internal track (#81)

### Fixes
- fix: restore auth before settings refresh (#79)

## v2.2.1 … v2.0.1 (2026-11-07)

### Features
- feat: add client version identity and update prompts (#71)
- feat: add Android sideload release workflow (#73)

### Fixes
- fix(web): redirect legacy note links (#72)
- fix(web): redirect encoded legacy note links (#75)

### Other Changes
- test: add Linux desktop e2e smoke suite (#69)

## v0.6.0 … v0.5.0 (2026-11-07)

### Features
- feat: add public note web pages (#65) (#66)
- feat: establish release versioning foundation (#68)

## v0.4.1 (2026-11-06)

### Fixes
- fix(web): open the OAuth page from a tap so popup blockers allow it (#63)

## v0.4.0 (2026-08-22)

### Features
- feat: add Ember sync settings UI (#57)

## v0.3.0 (2026-08-04)

### Features
- feat: add Fanfou sync settings UI (connect account + choose sync rule) (#55)

## v0.2.0 (2026-07-14)

### Features
- feat: remind user to test an untested Telegram sync setting (#54)

## v0.1.1 (2026-07-07)

### Other Changes
- test: cover NotesService.update quiet-duplicate branch and note_detail consumer (#50)

## v0.1.0 (2026-07-05)

### Features
- feat: three-environment web deploy strategy (staging/beta/production) (#48)

