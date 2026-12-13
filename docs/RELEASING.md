# Releasing

## Normal release

1. Bump `version` in `app/pubspec.yaml` (for example `0.2.0+2`) in a pull request and squash-merge it.
2. Recommended: run the manual test build first (next section).
3. Tag the merge commit on `main` and push only the tag:

```bash
git switch main && git pull --ff-only
git tag -a v0.2.0 -m "v0.2.0"
git push origin v0.2.0
```

`.github/workflows/release.yml` then:

1. **preflight** - stops the run if the tag does not match `app/pubspec.yaml` or if any of the four Android
   signing secrets is missing (a debug-signed APK is never published);
2. runs the core golden tests;
3. builds Android, Windows, macOS and Linux in parallel;
4. publishes one GitHub Release with `SHA256SUMS.txt` and auto-generated notes.

A tag with a dash (`v0.2.0-beta.1`) is published as a pre-release.

**Tag and version.** The tag must be `v` + the version in `app/pubspec.yaml`. The pre-release suffix and the
build number are ignored on both sides:

| `app/pubspec.yaml` | tag `v0.2.0` | tag `v0.2.0-beta.1` | tag `v0.2.1` |
|---|---|---|---|
| `0.2.0+2` | ok | ok | fails |

**Tags are protected**: `v*` tags cannot be moved or deleted. A re-run of a tag build uses the workflow file as
it was at that tag, so if a tag build fails because of the workflow itself, the fix needs a new version. That is
why you run the manual test build first.

## Manual test build (no tag, nothing is published)

Needs this workflow on `main`. In GitHub: Actions > Release > Run workflow. Or from the repo folder:

```bash
gh workflow run release.yml --ref main
gh run watch
```

All four platform builds run and are uploaded as artifacts of the run (named `TraderCalc-manual-<run number>-...`).
The Android build is release-signed when the four secrets below exist; otherwise the log shows a warning and the
APK/AAB are debug-signed. Never hand out a debug-signed build.

## One-time setup (owner only)

### 1. Android signing (required for updates to install over each other)

Do this once, on your own machine. Keep the keystore outside the repository (the repo also ignores
`key.properties`, `*.jks` and `*.keystore`, but never rely on that alone).

**a. Create the keystore** (`keytool` comes with any JDK; Android Studio ships one, `flutter doctor -v` shows its path):

```bash
keytool -genkeypair -v -storetype PKCS12 -keystore ~/tradercalc-upload-keystore.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

It asks for a keystore password twice (choose a long one and write it down), then your name and organisation
(you may press Enter for all of them), then `Is ... correct?` (type `yes`). A PKCS12 keystore has only one password,
so the key password **is the same** as the keystore password (if an older JDK asks for a separate key password, press
Enter to reuse it).

**b. Back it up.** Store `tradercalc-upload-keystore.jks` and its password in a password manager plus one offline copy.
If you lose them you cannot ship updates that install over existing installs.

**c. Encode it as one line of text:**

```bash
base64 -w0 ~/tradercalc-upload-keystore.jks     # macOS: base64 -i ~/tradercalc-upload-keystore.jks
```

**d. Add four GitHub repository secrets** (names are exact). In GitHub: repository > Settings > Secrets and variables >
Actions > New repository secret. Or from the repo folder with `gh` (it asks you to paste each value, so the passwords
stay out of your shell history):

| Secret name | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | the one-line output of step c |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_ALIAS` | `upload` |
| `ANDROID_KEY_PASSWORD` | the same password as `ANDROID_KEYSTORE_PASSWORD` |

```bash
base64 -w0 ~/tradercalc-upload-keystore.jks | gh secret set ANDROID_KEYSTORE_BASE64
gh secret set ANDROID_KEYSTORE_PASSWORD
gh secret set ANDROID_KEY_ALIAS
gh secret set ANDROID_KEY_PASSWORD
```

**e. Check it.** Run the manual test build. In the Android job the step "Set up Android signing" must print
`Release signing is set up` and no warning. To confirm a downloaded APK carries your key and not the debug key
(`apksigner` is in the Android SDK, `build-tools/<version>/`):

```bash
apksigner verify --print-certs TraderCalc-manual-1-android-arm64-v8a.apk
```

A debug build shows `CN=Android Debug`.

**f. Release.** Merge the version bump, then create the tag as in "Normal release". For the first pre-release the
pubspec version `0.1.0+1` goes with the tag `v0.1.0-beta.1`.

How the workflow signs: it decodes the keystore into the runner's temporary folder, writes
`app/android/key.properties` with that absolute path, and `app/android/app/build.gradle.kts` reads it. The secret
values are never printed.

### 2. Building a signed release on your own machine (optional)

Create `app/android/key.properties` (ignored by git, never commit it):

```properties
storeFile=/home/ali/tradercalc-upload-keystore.jks
storePassword=<keystore password>
keyAlias=upload
keyPassword=<same password>
```

`storeFile` is an absolute path, or relative to `app/android/app`. On Windows write `/` (or `\\`) in the path.
Without this file, release builds are signed with the debug key so local builds keep working. If the file exists
but a value is missing, or `storeFile` is not a file, the build fails on purpose.

### 3. App identity (Android)

`applicationId` is `io.github.logivex.tradercalc` and the launcher label is `Trader Calc`
(`app/android/app/build.gradle.kts`, `app/android/app/src/main/AndroidManifest.xml`). The Kotlin `namespace`
(`app.tradercalc.trader_calc_app`) is only the package of `MainActivity` and stays as it is. Do not change the
`applicationId` after the first public release: Android treats a different id as a different app.

### 4. Platform folders
`app/android`, `app/windows`, `app/macos` and `app/linux` are committed. The workflows still regenerate a missing
folder with `flutter create`, but a regenerated Android folder would not have the signing setup, so keep the
folders in the repository.

### 5. Optional signing (removes OS warnings)
- **macOS**: Apple Developer account (paid) -> Developer ID certificate + notarization. Without it, users
  right-click > Open the first time.
- **Windows**: unsigned builds trigger SmartScreen. SignPath Foundation offers free signing for open source.

### 6. Distribution channels (later)
winget manifest, Homebrew cask, Flathub, F-Droid / Obtainium for Android.

## Toolchain pin
Flutter `3.50.1` (channel `stable`) is pinned with `flutter-version:` in every `subosito/flutter-action` step:
2 in `ci.yml` and 5 in `release.yml`. To upgrade, change all of them in one pull request so CI proves the new
version before a release uses it:

```bash
grep -rn "flutter-version" .github/workflows
```
