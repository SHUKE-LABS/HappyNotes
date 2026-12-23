# Releasing HappyNotes

## Version identity

Every generated release tag uses the form `vX.Y.Z`.

- The Version workflow creates a tag for every `master` commit. A conventional `feat` commit bumps the minor version; every other commit bumps the patch version.
- Use the workflow's `release_as` input for a deliberate version jump. The requested version must be strictly greater than the latest `vX.Y.Z` tag.
- `pubspec.yaml` contains the placeholder `0.0.0+1`. Store builds override it with `--build-name` and `--build-number`; the tag supplies the release version.

## Mobile build numbers

The mobile release workflow uses `N = github.run_number + 100` for every platform in the run. The tag supplies the release version; `N` is Android's `versionCode` and iOS's `CFBundleVersion`.

Do not rename `.github/workflows/mobile_release.yml`: renaming the workflow file resets `github.run_number`. If it must be renamed, raise the offset above the last shipped build number before shipping another build.

## Channels and cadence

Web remains continuous as described in [#47](https://github.com/SHUKE-LABS/HappyNotes/issues/47). Mobile releases use a chosen version tag:

1. After a mobile release workflow change, let the Version workflow create a new `vX.Y.Z` tag. Older tags do not contain later workflow/project settings.
2. The Mobile Store Release Gate checks daily at 14:00 UTC and dispatches `.github/workflows/mobile_release.yml` for the selected tag when it has not been built, the tag-to-tag diff contains shipping changes, and no mobile release is already running. Docs-only changes are skipped. A manual dispatch remains available for an urgent same-day build.
3. The workflow builds the signed Android APK/AAB and iOS IPA with the shared version/build identity. It uploads the AAB to the Google Play **internal** track and the IPA to TestFlight for `com.shukebeta.happynotes`.
4. The workflow creates or updates the tag's GitHub Release with the APK. `release_notes`, when supplied, are used as the Play `en-US` "What's new" text after truncation to 500 characters and are also included in the GitHub Release body.
5. Author-test the signed APK, internal-track build, and TestFlight build before promoting them.

The iOS job uses automatic signing with the Team ID configured in the Xcode project and these repository secrets:

- `APP_STORE_CONNECT_KEY_ID`
- `APP_STORE_CONNECT_ISSUER_ID`
- `APP_STORE_CONNECT_API_KEY_P8` (the API key's `.p8` contents)

The iOS job runs on the self-hosted `[self-hosted, macOS, ARM64, macmini]` runner. That runner provides Xcode 27.3, Flutter 3.50.1, CocoaPods, and Homebrew Ruby; the workflow adds `/opt/homebrew/bin` plus the dynamically discovered rustup proxy directory to the current `PATH` and `GITHUB_PATH`, keeps `subosito/flutter-action` to select Flutter 3.50.x, and does not download or select an Apple toolchain image. Native Rust assets use the override-pinned Rust `1.99.0` toolchain and `aarch64-apple-ios` target; the workflow preflight verifies that Cargo can resolve `rustc` through that PATH. The `super_native_extensions` override is pinned to the upstream LINKEDIT-alignment fix until a published package contains it.

Before signing, the job saves the runner user's keychain search list and, when one exists, its default keychain in `RUNNER_TEMP`, creates a random-password keychain there, and makes it the default for the job. The saved search list may be empty on a service user with no login keychain; in that case the temporary keychain is the only search-list entry during the job and cleanup resets the user list to empty. If the runner user has no default keychain, the saved default file is empty and the job proceeds without a default to restore. The archive is created without local code signing, then ad hoc signed with `ios/Runner/Runner.entitlements` so that the export keeps those entitlements; the job fails before the upload if the IPA lacks one. The App Store signing export uses the temporary keychain and App Store Connect API key. The `.p8` is written to `RUNNER_TEMP` for export and the failed-upload verdict helper, while the upload action receives the secret contents directly.

An `always()` cleanup restores the saved keychain list, including resetting it to empty when no user keychains were captured, and restores a saved default only when one was captured; when no default existed, it skips default restoration and does not claim that one was restored. It deletes the temporary keychain, reports the final default-keychain command output, removes the `.p8` from `RUNNER_TEMP` and the App Store Connect action's known private-key directories, and removes `.env`, `build/ios`, and any `.p8`, `.p12`, or `.mobileprovision` files from the work directory. Xcode-managed provisioning profiles may live outside the work directory; the release check records `security list-keychains` and `security default-keychain` output and the work-directory scan on issue #232.

The Play upload commits the internal-track changes without sending them for review automatically. If Play Console shows changes waiting for review, the release owner must send them for review there.

Promotion beyond TestFlight and the Play internal track remains manual in App Store Connect and Play Console, including any phased or staged rollout. The workflow does not promote either platform to production.

The upload action uses `status: completed`. If the first post-merge dispatch is rejected with Play's `Only releases with status draft may be created on draft app` error, use `status: draft` for that one onboarding dispatch, then restore `completed` before normal releases.

Do not re-run a completed platform job after its store upload has succeeded: a re-run keeps the same `github.run_number`, so a store may reject the duplicate build number. Because the Android Play upload runs before its GitHub Release step, a failed Play upload does not publish an APK-only release. The iOS job is independent, so an iOS failure does not block the Android job or its GitHub Release; a failed iOS upload also reports its `buildUploads` state and ITMS codes in the job summary. If iOS fails before uploading, re-run only the failed iOS job; it keeps the shared build number and is safe because no iOS build with that number was uploaded. If upload state is uncertain, dispatch the same tag as a new workflow run instead; it receives a new build number and updates the existing GitHub Release in place.

The gate checks every day, but dispatches only for a new tag with shipping changes. Promotion beyond the internal/TestFlight channels remains manual.

## iOS Home Screen quick action smoke check

After installing the signed iOS build on the release test iPhone, launch once
and sign in so the `记笔记` / `Take Note` Home Screen action is registered. Record
the build number and iOS version with the result.

1. Terminate HappyNotes, long-press its Home Screen icon, choose `记笔记` / `Take
   Note`, and verify that one new-note editor is visible without another tap.
2. Leave a draft in the editor, invoke the same Home Screen action again, and
   verify that the editor and draft remain single and unchanged. Press Back and
   confirm discard if prompted; verify that the existing Notes view remains and
   a normal launch or resume does not reopen the editor.
3. Background HappyNotes without terminating it, invoke the Home Screen action,
   and verify the editor opens once without an extra tap.
4. Press Back and verify no duplicate Home screen appears in the navigation
   stack.

The Flutter widget tests simulate the registered callback to prove navigation,
authentication gating, and duplicate handling. They do not prove iOS shortcut
registration or native terminated/background delivery; this smoke check is the
native evidence required before issue #255 can close.

## Hotfixes

Hotfixes are trunk-only: fix the issue on `master`, let the Version workflow create the next tag, and ship that tag. Do not create release branches.

## GitHub Releases

Each mobile release dispatch creates or updates the GitHub Release for its tag and attaches the signed APK; release assets are not billed like Actions artifacts. The release body contains the `CHANGELOG.md` sections since the previous `v*` GitHub Release, plus any dispatch notes.

## API compatibility

Follow the API compatibility rule in [HappyNotes.Api#66](https://github.com/SHUKE-LABS/HappyNotes.Api/issues/66) before shipping a mobile version.

After the API version-policy endpoint from HappyNotes.Api#66 is deployed to production, update its `ClientVersionPolicy` values for the platform being released:

- Set `LatestVersion` and `LatestBuild` to the version/build that has reached the store.
- Raise `MinSupportedBuild` only after the replacement build is available in the store and the old build can be retired.
- Set the platform's `StoreUrl` to its App Store or Google Play listing.
- Smoke-test `GET /ClientVersionPolicy/Get?platform=ios` and `platform=android` in production before shipping the client. The response must be HTTP 200 and include all four policy fields.

## Subscription product

Mobile builds query the single store subscription configured by the
`SUBSCRIPTION_PRODUCT_ID` value in the build environment file (for example,
`.env.production`). Keep that value aligned with the allowlisted product IDs
configured in HappyNotes.Api for Apple and Google Play. The paywall displays
the title and localized price returned by the store; no price is committed to
the client. An empty value leaves the paywall unavailable until the store
catalog is configured. If the Google Play product has multiple base plans, set
`SUBSCRIPTION_BASE_PLAN_ID` to the regular base plan to sell; otherwise the
first regular base plan returned by Google Play is selected. iOS ignores this
optional setting.

## Store-launch baseline

After this foundation lands, run the Version workflow manually with `release_as=2.0.0` on the merged `master` commit. This creates the store-launch baseline above both the legacy `1.1.4` release and the existing `v0.x` tags.
