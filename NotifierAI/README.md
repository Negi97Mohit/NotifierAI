# NotifierAI — Week-1 Spike

Pipeline: iOS 27 Shortcuts automation ("When I receive a notification") → NotifierAI's App Intent →
on-device Apple Foundation Model (summary + suggested replies) → NotifierAI posts its own
notification with a Quick Reply field and actions.

No server, no API keys, no accounts. All AI runs on the iPhone.

---

## 0. Requirements

- A Mac with **Xcode 26 or newer**
- An iPhone with **iOS 26 or 27** that supports **Apple Intelligence** (iPhone 15 Pro, iPhone 16, or newer)
  with Apple Intelligence turned **ON** (Settings → Apple Intelligence)
- iPhone set to **Developer Mode** if Xcode asks (Settings → Privacy & Security → Developer Mode)
- Any Apple ID (a free one works for signing; the app expires after 7 days and you just re-run it)

> EU note: some Apple Intelligence features have been rolled out more slowly in the EU. If the
> model shows "not available" in the app, that's why — the rest of the pipeline still works in
> fallback mode (it shows the raw notification text instead of a summary).

---

## 1. Create the Xcode project (5 minutes)

1. Open Xcode → **File → New → Project…** (⌘⇧N)
2. Template: **iOS → App** → Next
3. Product Name: `NotifierAI`
4. Interface: **SwiftUI** · Language: **Swift** · Storage: **None**
5. Minimum Deployments: **iOS 26.0** → Next → save anywhere
6. Delete the generated `ContentView.swift` (select it, press Delete → **Move to Trash**)

## 2. Add the files

Drag all 5 Swift files from this folder into the Xcode project navigator
(`NotifierAIApp.swift`, `Summarizer.swift`, `NotificationManager.swift`,
`NotificationIntents.swift`, `ContentView.swift`):

- "Copy items if needed" can stay **unchecked**
- "Add to targets: NotifierAI" must be **checked** for every file

## 3. Sign and run

1. Click the top-left blue project icon → tab **Signing & Capabilities**
2. Check **Automatically manage signing**, Team: your Apple ID (Add Account… if empty)
3. Change the **Bundle Identifier** to something unique, e.g. `com.yourname.notifierai`
4. Connect your iPhone, unlock it, select it in the device picker next to the ▶︎ button
5. Press **▶︎ (Run)**. First run: on the iPhone go to
   **Settings → General → VPN & Device Management → Developer App** and trust your certificate.
6. The app opens and shows a green "Apple Intelligence model ready" (or an orange warning).

## 4. Set up the automation (on the iPhone, 2 minutes)

This is the step that makes NotifierAI *see* other apps' notifications. The user (you) grants it,
per app — that's the only way iOS allows this.

1. Open **Shortcuts** → **Automation** tab → **New Automation** (+)
2. Scroll to **"When I receive a notification"** (the notification trigger added in iOS 27)
3. Tap **App**, pick ONE app to start (e.g. Messages or Slack) → **Done**
4. Choose **Run Immediately**, turn **Notify When Run** OFF (otherwise Shortcuts shows its own banner too)
5. Tap **Next** → **New Blank Automation**
6. **Add Action** → in the search bar type **NotifierAI** → tap **"Summarize Notification"**
7. Fill the parameters (tap each one and pick from the blue variables):
   - **App Name**: just type the app's name, e.g. `Slack` (a constant is fine)
   - **Notification Title** → *Notification Title* variable (if offered)
   - **Notification Subtitle** → *Notification Subtitle* variable (if offered)
   - **Notification Message** → *Notification Message* variable  ← **the important one**
     (on some iOS 27 versions Title/Subtitle come through empty depending on how the sending app
     formats its push; if that happens, also map Message into Title)
8. Tap **Done**

## 5. Test it

1. Trigger a notification from that app (have someone message you, or send yourself an email).
2. A few seconds later, a **NotifierAI** banner appears:
   title = one-line AI summary, body = suggested replies.
3. **Long-press** the banner → **Quick Reply…** → type something → **Save**.
4. Open NotifierAI → your reply is listed in the outbox. (Sending it into the source app
   is the next milestone — it needs per-app API/deep-link integrations.)

You will see BOTH the original notification and the NotifierAI one — iOS doesn't let any app
dismiss or edit another app's notifications. That's a platform limit, not a bug.

## 6. Optional: the long-press rich panel (suggested-reply chips)

1. In Xcode: **File → New → Target…** → **Notification Content Extension** → name it `NotifierAIContent` → Finish → Activate when asked
2. Replace the generated `NotificationViewController.swift` with `ContentExtension/NotificationViewController.swift` from this folder
3. Open the extension's `Info.plist` → `NSExtension` → `NSExtensionAttributes` and set
   **UNNotificationExtensionCategory** = `NOTIFIER_AI` (must match `NotificationManager.categoryID`)
4. Set the extension's deployment target to iOS 26, then Run

Now long-pressing a NotifierAI notification shows a panel with the summary + tappable
suggestion chips (they copy to the clipboard for now).

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| "Summarize Notification" doesn't appear in Shortcuts | Make sure the app ran once on the device, then force-quit and reopen Shortcuts. |
| Summary is just the raw text | Model unavailable: check Settings → Apple Intelligence, device eligibility; plug the phone in and wait a few minutes for the model to download. |
| Title/Subtitle parameters are empty | Known per-app quirk of the iOS 27 trigger; map Notification Message into the Title parameter too. |
| Nothing happens on locked phone | Check the automation is set to "Run Immediately"; some builds require the Shortcuts app to have run once after reboot. |
| App won't install | Free signing expires after 7 days — just press Run again from Xcode. |

## Next milestones (not in this spike)

- Per-app "send reply" via service APIs (Slack/Teams/Gmail first)
- App Intents in the panel: real one-tap actions (open order, track driver) from the actions catalogue
- Android version using NotificationListenerService — the only platform where the *full* vision
  (read everything, replace notifications, inline replies) works without automations
