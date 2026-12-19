# CI/CD Workflow Documentation

## Overview

Release versioning and store-release policy are documented in [RELEASING.md](RELEASING.md).

This project includes a comprehensive CI/CD workflow that automatically runs tests whenever code is pushed to GitHub. The workflow is configured in `.github/workflows/ci.yml` and provides automated testing, code analysis, and build verification. Mobile store releases are checked by the separate `.github/workflows/mobile_release_gate.yml` schedule.

## Workflow Triggers

The CI workflow runs automatically on:
- **Push** to `main`, `master`, or `develop` branches
- **Pull requests** to `main`, `master`, or `develop` branches
- **Manual dispatch** (can be triggered manually from GitHub Actions tab)

> **Keep in sync**: this document mirrors `.github/workflows/ci.yml` and `mobile_release.yml`. Any `flutter-version` or `java-version` bump in either workflow must update this doc in the same commit.

## Workflow Jobs

### 1. Test Job (`test`)
This is the primary job that runs all Flutter unit tests and performs code quality checks:

**Steps:**
- ✅ Checkout repository
- ✅ Test the App Store Connect verdict helper with a recorded response and throwaway signing key
- ✅ Test GitHub Pages 404 redirect (`node test/web/404_test.js`)
- ✅ Setup Java 21 (Oracle distribution)
- ✅ Install Linux desktop dependencies, including GTK/GLib for Flutter native assets
- ✅ Setup Flutter 3.50.x (stable channel)
- ✅ Verify the selected Flutter version with `flutter --version`
- ✅ Cache Flutter dependencies for faster builds
- ✅ Create environment file (`.env`) with test configuration
- ✅ Install Flutter dependencies
- ✅ Generate localization code (`flutter gen-l10n`)
- ✅ Cover ordered metadata for every multi-placeholder localization in the Flutter test suite, including a negative fixture (`test/l10n/multi_placeholder_localization_test.dart`)
- ✅ Fail when `build/untranslated_messages.json` is invalid or lists any missing key (an absent file or `{}` passes)
- ✅ Verify Flutter installation
- ✅ Analyze code with `flutter analyze --fatal-infos --fatal-warnings` *(non-blocking: `continue-on-error: true`)*
- ✅ Check code formatting with `dart format --set-exit-if-changed` *(non-blocking: `continue-on-error: true`)*
- ✅ Run tests with coverage using `flutter test --coverage --reporter expanded`, including the localization placeholder metadata fixture
- ✅ Build web on Flutter 3.50.x (the single test matrix entry)
- ✅ Upload test results and coverage reports as artifacts

### 2. Build Test Job (`build-test`)
Verifies that the application builds correctly for Android:

**Steps:**
- ✅ Build Android APK (debug)
- ✅ Build Android App Bundle (debug)
- ✅ Runs only after tests pass successfully

### 3. Mobile Store Release (`mobile_release.yml`)
This workflow can be dispatched manually or by the release gate. It builds signed Android APK/AAB and iOS IPA artifacts for a release tag, uploads the AAB to the Google Play internal track and the IPA to TestFlight, and publishes the APK to GitHub Releases. It does not run tests or promote beyond the store testing channels. A diagnostic dispatch can build and inspect the iOS archive/IPA without publishing to any store or creating a GitHub Release.

**Inputs:**
- `tag` (required): a tag matching `vX.Y.Z`; after a workflow/project change, use a new tag created after that change.
- `release_notes` (optional): plain-text notes appended to the GitHub Release body and used as Play's `en-US` "What's new" text, truncated to 500 characters.
- `diagnose_only` (optional boolean): skip Android, Play, TestFlight, and GitHub Release uploads; build the iOS artifacts from the dispatched commit and upload Mach-O diagnostics as an Actions artifact.

**Steps:**
- ✅ Validate the tag before checkout or Flutter setup
- ✅ Check out the requested tag (normal release) or the dispatched commit (diagnostic mode), then prepare the production environment
- ✅ Decode the existing release keystore without printing signing properties
- ✅ Build an APK and AAB with `versionName` from the tag and `versionCode` equal to `github.run_number + 100`
- ✅ Upload the AAB to `com.shukebeta.happynotes` on the Play internal track using `PLAY_SERVICE_ACCOUNT_JSON`
- ✅ On the self-hosted `[self-hosted, macOS, ARM64, macmini]` runner, add `/opt/homebrew/bin` for the preinstalled CocoaPods/Homebrew Ruby and dynamically expose the Homebrew or rustup-init proxy directory for Rust, keep `subosito/flutter-action` for Flutter 3.50.x, report the runner-provided Xcode and iOS SDK, preflight the override-pinned Rust `1.99.0`/`aarch64-apple-ios` toolchain through Cargo's `rustc` lookup, configure Flutter's iOS release version, resolve Swift packages, archive without local signing, export with automatic App Store signing, and verify the archive version/build number
- ✅ Inspect `super_native_extensions_native` from both the archive and exported IPA with `otool -l` and `xcrun dyld_info`; fail with the framework path, stage, and dyld error when the Mach-O is malformed, and retain the reports and binaries in diagnostic mode
- ✅ Upload the iOS IPA to TestFlight using the App Store Connect API key
- ✅ In `diagnose_only` mode, skip Android, Play, TestFlight, and GitHub Release uploads; retain the iOS archive/export and upload the native-extension diagnostics artifact instead
- ✅ When the iOS upload fails, query the matching `buildUploads` record and add its state and ITMS codes to the job summary
- ✅ Isolate automatic signing in a temporary keychain, restore the runner's saved keychain state when available, and remove temporary keys, generated release files, and sensitive work-directory files on every exit path
- ✅ Create or update the tag's GitHub Release with the APK and the relevant `CHANGELOG.md` sections

**iOS secrets:**
- `APP_STORE_CONNECT_KEY_ID`
- `APP_STORE_CONNECT_ISSUER_ID`
- `APP_STORE_CONNECT_API_KEY_P8` (the API key's `.p8` contents)

The iOS job uses Team ID `9KE8FSF9Z8` from the Xcode project. It deliberately skips local signing while creating the archive, then uses automatic App Store signing during export with a temporary keychain and the API key. The `.p8` file is created in the runner's temporary directory, also read by the failed-upload verdict step, and removed from temporary and known action-managed private-key locations after the job. The cleanup restores the saved user keychain list, resetting it to empty when the runner started with no user keychains, and restores a saved default only when one existed; on a runner with no initial default keychain, it skips default restoration and prints the final `security default-keychain` output without claiming that a default was restored. It also removes `.env`, `build/ios`, and sensitive signing-file extensions from the persistent work directory. In diagnostic mode, the workflow still performs the existing signing/export preparation but does not publish the IPA; it checks out `github.sha` so before/after runs can record the exact source revision. Each diagnostic dispatch consumes a `github.run_number`, so it may leave a harmless gap in the next store build number. The two platform jobs have no dependency edge in normal release mode, so either can fail without skipping the other.

### Mobile Store Release Gate (`mobile_release_gate.yml`)
The gate runs daily at 14:00 UTC and also supports manual dispatch. It compares the newest `vX.Y.Z` tag with the newest successful non-diagnostic mobile release run, ignores changes limited to `.github/`, `docs/`, Markdown, or `CHANGELOG*`, and skips while another mobile release is queued or running. A skip writes `no new tag`, `docs-only change`, or `release already running` to the Actions job summary. If the last successful store tag is unknown, the gate dispatches one release so a legacy run without a tagged name cannot hide an unbuilt app change.

After this workflow change merges, let the Version workflow create a new tag before the first iOS dispatch; older tags do not contain the iOS signing/export settings. Dispatch the same tag again, rather than re-running a completed workflow run, when a new store build number is needed. A new dispatch updates the existing GitHub Release and does not create a second release. Keep the filename `.github/workflows/mobile_release.yml`: its run number is part of the mobile build-number policy in `RELEASING.md`.

### 4. Integration Test Job (`integration-test`)
Runs integration tests (if present):

**Conditions:**
- Only runs on pull requests or pushes to main/master branches
- Checks for `integration_test` directory and runs tests if found
- Skips gracefully if no integration tests exist

### 5. Summary Job (`summary`)
Provides a consolidated summary of all test results:

**Features:**
- ✅ Shows overall status of unit tests and build tests
- ✅ Displays success/failure status in GitHub Actions summary
- ✅ Runs regardless of previous job outcomes

## Features

### Code Quality Checks
- **Static Analysis**: Uses `flutter analyze` with strict settings
- **Code Formatting**: Enforces consistent code formatting with `dart format`
- **Test Coverage**: Generates coverage reports for all tests

### Performance Optimizations
- **Dependency Caching**: Caches Flutter pub dependencies to reduce build times
- **Parallel Jobs**: Runs build tests in parallel with integration tests
- **Conditional Execution**: Integration tests only run when necessary

### Artifacts and Reporting
- **Test Results**: Uploaded as artifacts when tests fail (30-day retention)
- **Coverage Reports**: Generated and uploaded for every run (30-day retention)
- **Summary Reports**: Visible in GitHub Actions summary page

## Environment Configuration

The workflow automatically handles environment configuration:

1. **Tries to copy `.env.example` to `.env`**
2. **Creates a basic `.env` file if example doesn't exist**
3. **Uses test-appropriate configuration values**

Required environment variables for testing:
```bash
# Test environment
API_BASE_URL=https://api.test.example.com
SEQ_API_KEY=test-key
```

## Coverage Reports

The workflow generates comprehensive test coverage reports:
- **LCOV format**: `coverage/lcov.info`
- **HTML reports**: Available in `coverage/` directory
- **Artifacts**: Uploaded to GitHub Actions for download

## Failure Handling

### When Tests Fail
- ✅ Detailed test output is shown in the job logs
- ✅ Test files are uploaded as artifacts for investigation
- ✅ Build and integration tests are skipped to save resources
- ✅ Summary job still runs to provide consolidated status

### When Code Quality Checks Run With Issues
Note: `flutter analyze` and `dart format` run with `continue-on-error: true` — they report findings but do **not** fail the CI job.
- ✅ **Analysis warnings**: Shown in logs and the GitHub step summary
- ✅ **Formatting issues**: Listed in logs; run `dart format --page-width=120 .` locally to fix
- ✅ **Build failures**: Full build logs available for debugging

## Local Testing

To run the same checks locally before pushing:

```bash
# Generate localization code and verify that zh has no missing keys
flutter gen-l10n
if [ ! -e build/untranslated_messages.json ]; then
  echo "No untranslated-message report; all keys are translated."
elif jq -e 'type == "object" and length == 0' build/untranslated_messages.json >/dev/null; then
  echo "All non-template localization keys are translated."
else
  jq -r 'if type == "object" then keys[] else "<invalid JSON or non-object report>" end' build/untranslated_messages.json
  cat build/untranslated_messages.json
  exit 1
fi

# Run all tests with coverage
flutter test --coverage --reporter expanded

# Test the GitHub Pages legacy-note redirect
node test/web/404_test.js

# Run code analysis
flutter analyze --fatal-infos --fatal-warnings

# Check code formatting (120 column width)
dart format --set-exit-if-changed --page-width=120 .

# Build for Android
flutter build apk --debug
flutter build appbundle --debug
```

## Monitoring and Maintenance

### GitHub Actions Dashboard
- View workflow runs in the **Actions** tab of your repository
- Monitor success/failure rates over time
- Download artifacts (test results, coverage reports)

### Workflow Updates
The workflow file is located at `.github/workflows/ci.yml`. Key maintenance tasks:

- **Flutter Version Updates**: Update `flutter-version` in the workflow
- **Java Version Updates**: Modify `java-version` if needed
- **New Test Types**: Add additional jobs for different test categories
- **Environment Variables**: Update environment file creation logic

## Troubleshooting

### Common Issues

1. **Tests fail locally but pass on CI** (or vice versa):
   - Check environment file differences
   - Verify Flutter and Dart versions match
   - Ensure all dependencies are properly declared

2. **Build failures**:
   - Check Java version compatibility
   - Verify Android configuration
   - Review dependency versions

3. **Coverage issues**:
   - Ensure test files have proper imports
   - Check that all source files are being tested
   - Verify coverage path configuration

### Getting Help

- Check the **Actions** tab for detailed logs
- Review failed job steps for specific error messages
- Compare successful runs with failed ones to identify changes
- Use `flutter doctor -v` locally to verify your environment matches CI

## Benefits

This CI/CD setup provides:

✅ **Automated Quality Assurance**: Catches issues before they reach production  
✅ **Consistent Environment**: Same Flutter/Java versions across all builds  
✅ **Fast Feedback**: Developers get immediate notification of test failures  
✅ **Code Coverage Tracking**: Monitor test coverage trends over time  
✅ **Build Verification**: Ensures app builds successfully on every change  
✅ **Professional Development**: Industry-standard CI/CD practices
