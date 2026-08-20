# AGPotion 🪐

A tiny native macOS menu-bar meter for your remaining **Antigravity** & **Gemini Pro** usage.

Inspired by [CodexPotion](https://github.com/thenorb/CodexPotion), AGPotion displays your active Antigravity model and 5-hour rolling limit percentage directly in your macOS menu bar with real-time reset timers.

---

## Features

* **Menu Bar Badge**: Displays the 5-hour rolling limit remaining percentage and status icon (`92% 🪐`).
* **Active Model Display**: Shows the currently selected (or last used) model in Antigravity (e.g. `Gemini 3.7 Flash`, `Gemini 3.7 Pro`, `Claude 3.7 Sonnet`).
* **Optional Model Label**: Toggle **"Show Model in Menu Bar"** to display `Flash: 92% 🪐` or `Pro: 92% 🪐`.
* **Multi-Window Quota Tracking**:
  * **5-Hour Limit**: Short-term burst limit and exact reset countdown (e.g., `resets in 21 min`).
  * **Weekly Limit**: Macro rolling quota with reset countdown (e.g., `resets in 3 days, 23 hours`).
  * **Claude & GPT Models**: Separate tracking for external model allowances.
* **CodexPotion Companion**: Sits side-by-side with CodexPotion in your menu bar with distinct iconography.
* **Native & Lightweight**: Built with pure SwiftUI & AppKit (`SMAppService` launch-at-login, no heavy Electron runtime).
* **Keyboard Shortcuts**:
  * <kbd>⌘</kbd>+<kbd>R</kbd> — Refresh usage immediately.
  * <kbd>⌘</kbd>+<kbd>Q</kbd> — Quit AGPotion.

---

## Requirements

* macOS 13.0 or later
* Xcode Command Line Tools (`xcode-select --install`)
* Antigravity app installed

---

## Install

```bash
git clone https://github.com/thenorb/AGPotion.git
cd AGPotion
./install.sh
```

The installer builds a release binary, creates the macOS application bundle, copies it to `~/Applications/AGPotion.app`, ad-hoc signs it locally, and launches it.

To update:

```bash
git pull
./install.sh
```

---

## Usage

* **Auto Refresh**: Refreshes automatically every 5 minutes by default.
* **Interval Controls**: Use the **− / +** buttons in the dropdown menu to adjust refresh frequency (1, 2, 5, 10, 15, 30, or 60 minutes).
* **Launch at Login**: Check **Launch at Login** in the menu to automatically start AGPotion when you log into your Mac.

---

## License

MIT License. See [LICENSE](LICENSE) for details.
