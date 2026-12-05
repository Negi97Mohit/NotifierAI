# Build & Verification Instructions (macOS / Xcode)

> **Environment Note:** This project was authored on Windows 11, where Apple's `xcodebuild`, `swiftc`, and iOS Simulator runtimes are unavailable. Compilation, signing, and iOS Simulator / device testing must be performed on macOS with Xcode 16+ (or Xcode 15+ with iOS 17+ SDK).

## Prerequisites on macOS

- macOS 14.5+ (Sonoma or Sequoia)
- Xcode 15.4 or Xcode 16.0+ with iOS 17.0+ SDK
- Optional: [XcodeGen](https://github.com/yonaskolb/XcodeGen) if you prefer regenerating the project from `project.yml`

## Option A — Open the Included Xcode Project Directly

1. Copy or clone the `NotifierAI` folder onto your Mac.
2. Open `NotifierAI.xcodeproj` in Xcode.
3. Select the **NotifierAI** scheme and an iPhone simulator (e.g., **iPhone 16 (iOS 18)** or **iPhone 15 (iOS 17)**).
4. Press **⌘R** to build and run, or **⌘U** to run `NotifierAITests`.

## Option B — Command-Line Build & Test (`xcodebuild`)

```bash
xcodebuild test \
  -project NotifierAI.xcodeproj \
  -scheme NotifierAI \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

## Option C — Regenerate from `project.yml` (Optional)

```bash
brew install xcodegen
xcodegen generate
```

## Option D — Cloud Build via GitHub Actions (No Mac Required)

This repository includes [ios-build.yml](../.github/workflows/ios-build.yml), which runs on a GitHub-hosted macOS runner (`macos-15`):

1. Push to `main` (or open the **Actions** tab on GitHub and trigger **Build & Test NotifierAI (iOS)** manually).
2. The workflow runs `NotifierAITests` on an available iPhone Simulator and builds an unsigned `Release` `.ipa` (`NotifierAI-unsigned.ipa`).
3. Download the `NotifierAI-unsigned-ipa` artifact from the completed workflow run and unzip it to extract `NotifierAI-unsigned.ipa`.
4. Sideload `NotifierAI-unsigned.ipa` onto a physical iPhone from Windows using **Sideloadly** or **AltStore** with your Apple ID (enable **Developer Mode** on iOS under **Settings → Privacy & Security**).

## Live Physical Device Testing Checklist

1. **No API Key:** Launch the app and verify Home, App Directory, MCP (Demo Server), Simulator, and Activity all work with zero API keys configured.
2. **Permitted Discovery:** Open **App Directory** and tap **Rescan** to verify `canOpenURL` detection for installed schemes.
3. **EventKit:** Open **Apple Services** (top-left on Home) and grant Calendar & Reminders permissions on demand; test creating an event, checking conflicts, and completing a reminder.
4. **Remote MCP Server:** Run `node tools/mock-mcp-server/server.mjs` on your Mac and connect to `http://localhost:8787/mcp` from the Simulator (or `http://<Mac-LAN-IP>:8787/mcp` from a physical iPhone).
