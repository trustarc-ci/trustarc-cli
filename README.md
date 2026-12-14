# TrustArc Mobile Consent SDK CLI

A command-line installer for integrating the TrustArc Mobile Consent SDK into your mobile applications.

## Features

- **Automated SDK Integration**: Streamlined installation process for iOS, Android, and React Native projects
- **Multi-Platform Support**:
  - iOS: Swift Package Manager (SPM) & CocoaPods
  - Android: Gradle with version catalog support
  - React Native: Expo & Bare Metal with auto-linking
- **Sample Implementation**: Automatic boilerplate code generation
- **v1 vs v2 generation picker**: The **Download sample application** menu first asks which SDK generation you want — **v1 (`TrustArc`, native)** or **v2 (`TrustArcWeb`, WebView/notice-js)** — then lists that generation's platforms
- **Download all apps**: Grab every sample in one step — **All v1 platforms**, **All v2 platforms**, or **ALL apps (v1 + v2)**. The repo archive is fetched once and each platform resolves its own latest version in the chosen stream (v1 apps prompt for a website; v2 apps skip it)
- **TrustArc Web (v2) samples**: `TrustArcWeb` (v2) demo apps for Android, iOS, React Native (Expo & Bare Metal), and Flutter
- **Demo App Downloads**: Pull full sample projects from the private `trustarc/ccm-mobile-consent-test-apps` repository (`release` by default on a plain `install.sh` run, or a ref explicitly selected via `APP_VERSION`, `TRUSTARC_REF`, or `REPO_REF`)
- **Platform Detection**: Auto-detects your project configuration
- **Git-Safe**: Validates git status before making changes

## Installation

### Method 1: Run from URL (Recommended)

Run the installer directly from GitHub:

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/trustarc-ci/trustarc-cli/refs/heads/main/install.sh)"
```

### Method 2: Run with Cache Bypass

If you need the latest version and want to bypass any caching:

```bash
bash -c "$(curl -fsSL -H 'Cache-Control: no-cache, no-store, must-revalidate' https://raw.githubusercontent.com/trustarc-ci/trustarc-cli/refs/heads/main/install.sh)"
```

### Method 3: Using wget

If you don't have curl installed:

```bash
bash -c "$(wget https://raw.githubusercontent.com/trustarc-ci/trustarc-cli/refs/heads/main/install.sh -O -)"
```

### Method 4: Clone and Run Locally

For development or offline use:

```bash
git clone https://github.com/trustarc-ci/trustarc-cli.git
cd trustarc-cli
./install.sh
```

### Method 5: Download, Verify, Then Run (most cautious)

`install.sh` pins the files it downloads to an immutable release tag and checks each
one against SHA-256 sums embedded in the script, so a tampered module aborts the
install instead of running (see [Integrity and pinning](#integrity-and-pinning)).
That protects the modules, but not `install.sh` itself, since it is the script you
are about to run. If you want to verify the installer before executing it, download
it, compare its checksum against the value published on the GitHub Release for the
tag, then run it:

```bash
# 1. Download (do not pipe straight into a shell)
curl -fsSL -o install.sh \
  https://raw.githubusercontent.com/trustarc-ci/trustarc-cli/cli-2026.12.1/install.sh

# 2. Verify against the SHA-256 published on the release page for cli-2026.12.1
#    https://github.com/trustarc-ci/trustarc-cli/releases/tag/cli-2026.12.1
shasum -a 256 install.sh      # macOS
# sha256sum install.sh        # Linux

# 3. Run it only if the checksum matches
bash install.sh
```

## Integrity and pinning

By default the installer fetches its modules, the AGP/Kotlin data file, and the
boilerplate templates from a pinned release tag (`PINNED_REF` in `install.sh`), not
from a moving branch, and verifies each download against the SHA-256 manifest
embedded in the script before sourcing or writing it. Any mismatch (a single changed
byte is enough) stops the install.

- Modules and boilerplate: a checksum mismatch is a hard failure.
- The AGP/Kotlin data file: a mismatch falls back to the bundled copy (it is data, not
  executed code).
- Overriding the ref for development (`REPO_REF`, `TRUSTARC_CLI_REF`, `CLI_VERSION`, or
  a non `testing`/`main` `TRUSTARC_REF`) fetches an unverified ref and prints a warning;
  checksum enforcement applies only to the pinned release.

### Cutting a release (maintainers)

The manifest and the pin are generated together, never hand-edited. Bumping
`PINNED_REF` to a new tag is what triggers a release:

```bash
scripts/update-manifest.sh cli-2026.12.1   # recompute sums + set PINNED_REF
git add install.sh && git commit -S -m "Release cli-2026.12.1"
# open a PR, get it reviewed, and merge to main
```

On merge, `.github/workflows/release-tag.yml` reads the new `PINNED_REF`, verifies the
embedded manifest matches the committed files (and runs the test suite), then creates
and pushes the `cli-2026.12.1` tag at the merge commit. Ordinary merges that don't
change `PINNED_REF` are a no-op, so `main` can move ahead of the pinned release. If you
ever need to tag by hand:

```bash
git tag -s cli-2026.12.1 -m "cli-2026.12.1" <release-commit-sha>
git push origin cli-2026.12.1
```

Publish the SHA-256 of `install.sh` on the GitHub Release so users can verify it
out of band (Method 5 above). The auto-created tag is unsigned; integrity rests on the
runtime checksum verification. Add a tag-protection ruleset that lets the GitHub
Actions bot create but not update release tags so a tag can never be repointed.

## Prerequisites

Before running the installer, make sure you have:

- **Operating System**: macOS or Linux
- **Xcode**: Required for iOS integration (macOS only)
- **Git**: Recommended for better change tracking
- **GitHub Token**: Personal Access Token with `repo` and `read:package` scopes
  - Create one at: https://github.com/settings/tokens
  - Required scopes: `repo`, `read:package`
  - Must have access to `trustarc/trustarc-mobile-consent` and `trustarc/ccm-mobile-consent-test-apps`

### CocoaPods Projects (Additional Requirements)

If you're using CocoaPods:
- **CocoaPods**: Install with `sudo gem install cocoapods`
- **Ruby**: CocoaPods requires Ruby (usually pre-installed on macOS)

## What It Does

1. **Authentication**: Securely stores your GitHub token
2. **Platform Detection**: Identifies your project type (iOS, Android, React Native, Flutter)
3. **Dependency Management**: Adds TrustArc SDK to your project
4. **Code Generation**: Creates implementation boilerplate
5. **Verification**: Confirms successful integration

## Platform-Specific Integration

### iOS Integration

The CLI supports:
- Swift Package Manager (SPM)
- CocoaPods
- Swift 5.0+ and iOS 12.0+

**CocoaPods**: Automatically adds the pod with git URL and branch to your Podfile and runs `pod install`
```ruby
pod 'TrustArcConsentSDK', :git => 'https://TOKEN@github.com/...', :branch => 'release'
```

**SPM**: Provides step-by-step instructions for adding the package in Xcode with authentication.

#### Generated Code (iOS)

```swift
// Initialize SDK on app launch
TrustArcConsentImpl.shared.initialize()

// Show consent dialog
TrustArcConsentImpl.shared.openCm()
```

### Android Integration

The CLI supports:
- Gradle (Groovy & Kotlin DSL)
- Version Catalog (libs.versions.toml)
- Android API 28+ (minSdk)
- Kotlin required

**Automatic Configuration**:
- Adds Maven repository to `settings.gradle`
- Configures dependency in `app/build.gradle` or version catalog
- Installs required dependencies (AndroidX, Retrofit, Material)
- Validates AGP-Kotlin compatibility

#### Generated Code (Android)

```kotlin
// Initialize in Application class
TrustArcConsentImpl.initialize(this)

// Show consent dialog
TrustArcConsentImpl.openCm()

// Get consent data
val consents = TrustArcConsentImpl.getConsentData()
```

### React Native Integration

The CLI supports both:
- **Expo (Managed)**: Uses `expo prebuild` to generate native code
- **Bare Metal**: Direct iOS (CocoaPods) and Android (Gradle) integration

**Automatic Detection**:
- Detects project type (Expo vs Bare Metal)
- Identifies package manager (npm/yarn)
- Verifies native module linking

**Expo Flow**:
1. Configures `.npmrc` for GitHub Package Registry authentication
2. Adds `@trustarc/trustarc-react-native-consent-sdk` to package.json
3. Runs `npm install` or `yarn install`
4. Executes `npx expo prebuild` to generate native directories
5. Verifies iOS (Podfile.lock) and Android (build.gradle) integration

**Bare Metal Flow**:
1. Configures `.npmrc` for GitHub Package Registry authentication
2. Adds SDK package to package.json
3. Runs package manager install
4. Executes `pod install` for iOS (if needed)
5. Verifies auto-linking for Android
6. Confirms native modules are properly linked

**`.npmrc` Configuration**:

The CLI automatically creates or updates `.npmrc` with:
```
@trustarc:registry=https://npm.pkg.github.com
//npm.pkg.github.com/:_authToken=${TRUSTARC_TOKEN}
```

This configuration:
- Routes `@trustarc` scoped packages to GitHub Package Registry
- Uses `TRUSTARC_TOKEN` environment variable for authentication
- Preserves existing `.npmrc` settings (appends if file exists)
- Creates backup before modification

#### Generated Code (React Native)

```typescript
// Initialize in App.tsx or _layout.tsx
useEffect(() => {
  TrustArcConsentImpl.initialize();
}, []);

// Show consent dialog
TrustArcConsentImpl.openCm();

// Listen for consent changes
useEffect(() => {
  const unsubscribe = TrustArcConsentImpl.onConsentChange((data) => {
    console.log('Consent changed:', data);
  });
  return unsubscribe;
}, []);

// Get consent data
const consents = await TrustArcConsentImpl.getConsentData();
```

### Integration Steps

1. Choose "Integrate SDK" from the main menu
2. Provide your project path
3. Confirm git status is clean
4. CLI auto-detects platform type
5. Enter your TrustArc domain
6. Follow the guided integration process
7. Optionally generate implementation boilerplate

## Configuration

The CLI stores configuration in two places:

### 1. Shell Configuration File
Your GitHub token is saved to your shell configuration file:
- **zsh**: `~/.zshrc`
- **bash**: `~/.bashrc` or `~/.bash_profile`
- **fish**: `~/.config/fish/config.fish`

The token is exported as `TRUSTARC_TOKEN` environment variable.

### 2. CLI Configuration File
Project preferences are stored in `~/.trustarc-cli-config`:
- Last used domain
- Platform preferences
- Other settings

## Cleanup

To remove all CLI configuration and tokens:

1. Run the installer again:
   ```bash
   bash -c "$(curl -fsSL https://raw.githubusercontent.com/trustarc-ci/trustarc-cli/refs/heads/main/install.sh)"
   ```

2. Select option **3) Clean up (remove token and config)**

3. Restart your terminal for changes to take effect

This will:
- Remove `TRUSTARC_TOKEN` from your shell configuration
- Delete `~/.trustarc-cli-config`
- Create a backup of your shell config

## Troubleshooting

### "Token validation failed"
- Verify your token has `repo` and `read:package` scopes
- Ensure the token has access to `trustarc/trustarc-mobile-consent` repository
- Try regenerating your GitHub token

### "Could not detect platform type"
- Make sure you're in a valid iOS project directory
- Look for `.xcodeproj`, `.xcworkspace`, or `Podfile` files

### "You have uncommitted changes"
- Commit or stash your changes before running integration
- Use `git status` to see uncommitted files
- Run `git commit` or `git stash`

### "Package does not appear in project.pbxproj" (SPM)
- Close and reopen Xcode
- Clean build folder (Cmd+Shift+K)
- Verify the package appears in Package Dependencies tab

### "pod install failed" (CocoaPods)
- Verify the podspec exists in the repository
- Check that CocoaPods is installed: `pod --version`
- Try running `pod repo update`

### "Unable to resolve @trustarc/trustarc-react-native-consent-sdk" (React Native)
- Check that `.npmrc` exists in your project root
- Verify `.npmrc` contains the GitHub registry configuration:
  ```
  @trustarc:registry=https://npm.pkg.github.com
  //npm.pkg.github.com/:_authToken=${TRUSTARC_TOKEN}
  ```
- Ensure `TRUSTARC_TOKEN` environment variable is set:
  ```bash
  echo $TRUSTARC_TOKEN  # Should output your token
  ```
- Restart your terminal after setting the token
- Try clearing npm cache: `npm cache clean --force`
- For yarn: `yarn cache clean`

### "TrustArcMobileSdk native module not found" (React Native)
- Ensure you ran `npm install` or `yarn install` after adding the package
- For Expo: Run `npx expo prebuild` to generate native directories
- For Bare Metal iOS: Run `cd ios && pod install`
- For Bare Metal Android: Clean and rebuild with `cd android && ./gradlew clean`
- Restart Metro bundler: `npx react-native start --reset-cache`

### "Prebuild failed" (Expo)
- Check that all dependencies are properly installed
- Verify `app.json` has correct configuration
- Try removing `ios/` and `android/` directories and running prebuild again
- Check Expo CLI version: `npx expo --version`

### "Auto-linking not working" (React Native Bare Metal)
- Verify `use_native_modules!` is in your iOS Podfile
- Check `applyNativeModulesSettingsGradle` is in Android settings.gradle
- Clean both platforms:
  - iOS: `cd ios && pod deintegrate && pod install`
  - Android: `cd android && ./gradlew clean`

### Getting the latest version
Use the cache-bypass command:
```bash
bash -c "$(curl -fsSL -H 'Cache-Control: no-cache, no-store, must-revalidate' https://raw.githubusercontent.com/trustarc-ci/trustarc-cli/refs/heads/main/install.sh)"
```

## Support

For issues or questions, please visit:
- [TrustArc Documentation](https://docs.trustarc.com)
- [GitHub Issues](https://github.com/trustarc-ci/trustarc-cli/issues)

## License

Copyright © 2024 TrustArc. All rights reserved.
