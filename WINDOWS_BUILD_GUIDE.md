# NotifierAI — Build & Install from Windows (no Mac)

Xcode/macos is only needed for **compiling and signing**. Everything after that
(the Shortcuts automation, Apple Intelligence, testing) happens on your iPhone.
So the trick is: build in the cloud, install from your Windows laptop.

---

## Recommended: GitHub Actions (free) + Sideloadly

### Part 1 — Build the IPA in the cloud (10 min, once)

1. Create a **private** repository on GitHub (free account is fine).
2. Upload into it:
   - the `NotifierAI` folder from the zip (the 5 Swift files + `ContentExtension/`)
   - `project.yml` from this toolkit
   - `.github/workflows/build.yml` from this toolkit
3. In `project.yml` change `com.yourname.notifierai` to your own unique ID.
4. In the repo: **Actions** tab → **Build NotifierAI IPA** → **Run workflow**.
5. Wait ~5–10 min. Under the run → **Artifacts** → download `NotifierAI-unsigned`.
   You now have `NotifierAI.ipa`. Everything below happens on Windows.

> If the build fails with "'LanguageModelSession' is only available in iOS 26.x",
> bump `deploymentTarget` in `project.yml` to that version and re-run.

### Part 2 — Install on your iPhone from Windows

1. Install **Sideloadly** (free, sideloadly.io) and **iTunes from apple.com/itunes**
   (the Microsoft Store version of iTunes blocks sideloading tools).
2. Connect your iPhone by USB, unlock it, trust the computer.
3. In Sideloadly: drag `NotifierAI.ipa` in, enter your **Apple ID + password**
   (a free account works — Sideloadly signs the app with it; use an
   app-specific password if you have 2FA, made at appleid.apple.com).
4. Click **Start**. When it finishes:
   - iPhone: **Settings → General → VPN & Device Management** → trust your cert.
   - Enable **Developer Mode** if the phone asks
     (Settings → Privacy & Security → Developer Mode → reboot).
5. Open NotifierAI — you should see the model status screen.

> Free Apple IDs sign apps for **7 days**. When it expires, just re-run
> Sideloadly (or use **AltStore** instead — it can auto-refresh over Wi-Fi).

### Part 3 — Set up the automation (no computer needed)

Follow README steps 4 and 5 exactly — Shortcuts → "When I receive a
notification" → run NotifierAI's "Summarize Notification" intent.

---

## Alternative: rent a cloud Mac

If you'd rather keep a persistent dev loop: **MacInCloud** (~$1/hr pay-as-you-go)
or an AWS EC2 mac instance. Use **VS Code Remote-SSH** to connect to it from
your laptop so you keep your editor. On the Mac, install Xcode + xcodegen, then
run the same two commands as the workflow:

    xcodegen
    xcodebuild -project NotifierAI.xcodeproj -scheme NotifierAI \
      -configuration Release -destination 'generic/platform=iOS' \
      CODE_SIGNING_ALLOWED=NO -derivedDataPath build

You still install the resulting `.ipa` via Sideloadly on Windows — a rented
Mac in a datacenter can't see your iPhone over USB. Only buy/borrow a
physical Mac (a used M1 Mac mini is the cheapest) if you want direct
build-and-run from Xcode.

---

## What does NOT work

- Swift toolchain / Visual Studio / Flutter on Windows — none can target iOS.
- Skipping the Mac entirely without CI or a cloud Mac — signing is macOS-only.
