<div align="center">

<img src="assets/icon.png" width="112" alt="Notara icon">

# Notara

**A tiny, beautiful quick-notes app for Windows.**<br>
Press <kbd>Ctrl</kbd>+<kbd>Enter</kbd> anywhere, jot it down, get back to what you were doing.

[![Latest release](https://img.shields.io/github/v/release/0x7839332f/notara?style=flat-square&color=F6C177&label=release)](https://github.com/0x7839332f/notara/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-8AB4F8?style=flat-square)](LICENSE)
![Windows 10 / 11](https://img.shields.io/badge/Windows-10%20%7C%2011-C4A7E7?style=flat-square)
![English · Türkçe](https://img.shields.io/badge/lang-English%20%C2%B7%20T%C3%BCrk%C3%A7e-9CCFD8?style=flat-square)

**English** · [Türkçe](README.tr.md)

<img src="assets/screenshots/quick-note-en.png" width="640" alt="The quick-note box floating over the desktop">

</div>

---

## Why Notara?

Most note apps want you to open them, find the right place and click around before you can type a single word. Notara gets out of your way: one shortcut opens a small floating box, <kbd>Enter</kbd> saves your note and it disappears again. When you want to tidy up, the notes window has categories, search and editing, all in a dark, translucent, rounded design with soft animations.

<div align="center">
<img src="assets/screenshots/notes-en.png" width="820" alt="The Notara notes window with categories and notes">
</div>

## Features

- **Quick note from anywhere.** <kbd>Ctrl</kbd>+<kbd>Enter</kbd> (or <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd>) opens a floating box on top of whatever you're doing.
- **Categories.** Create, rename, recolour and delete them. Press <kbd>Tab</kbd> in the quick box to pick one.
- **Edit, delete, search.** Double-click a note to edit it. Deleting a note or category can be undone.
- **English and Turkish.** Follows your Windows language by default, and you can switch with one click. More languages are just a JSON file away.
- **Updates itself.** When a new version is out, Notara shows an *Update* button. One click downloads it, checks it and restarts.
- **Starts with Windows.** It waits quietly in the tray and shows your notes when you sign in.
- **Light and private.** No account, no cloud, no telemetry. Your notes live in a plain JSON file on your PC.
- **Nothing extra to install.** It runs on the PowerShell and .NET that already come with Windows 10 and 11.

## Install

Open **PowerShell** and paste:

```powershell
irm https://raw.githubusercontent.com/0x7839332f/notara/main/install.ps1 | iex
```

The installer downloads the latest release, verifies its SHA-256 checksum and installs Notara to `%LOCALAPPDATA%\Programs\Notara`. It adds Notara to the Start menu and to startup. No administrator rights are needed.

<details>
<summary><b>Prefer to install by hand?</b></summary>

1. Download `notara-x.y.z.zip` from the [latest release](https://github.com/0x7839332f/notara/releases/latest) and extract it.
2. Right-click `install.ps1` and choose **Run with PowerShell**, or run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```
   Add `-NoStartup` if you don't want Notara to start with Windows.

</details>

## How to use it

| Where | Shortcut | What it does |
|---|---|---|
| Anywhere | <kbd>Ctrl</kbd>+<kbd>Enter</kbd> · <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd> | Open the quick-note box |
| Quick box | <kbd>Enter</kbd> or <kbd>Ctrl</kbd>+<kbd>Enter</kbd> | Save the note |
| Quick box | <kbd>Shift</kbd>+<kbd>Enter</kbd> | New line |
| Quick box | <kbd>Tab</kbd> / <kbd>Shift</kbd>+<kbd>Tab</kbd> | Change category |
| Quick box | <kbd>Esc</kbd> | Close (your draft is kept) |
| Notes window | <kbd>Ctrl</kbd>+<kbd>N</kbd> | New note |
| Notes window | <kbd>Ctrl</kbd>+<kbd>F</kbd> | Search |
| Notes window | Double-click a note | Edit it |
| Notes window | <kbd>Esc</kbd> | Hide to the tray |

To open the notes window, click the tray icon or search for **Notara** in the Start menu. Right-click the tray icon to check for updates, change the language, or exit.

> **Heads-up:** while Notara is running, <kbd>Ctrl</kbd>+<kbd>Enter</kbd> belongs to it everywhere. If another app needs that shortcut, use <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd> instead or exit Notara from the tray.

## Updates

Notara checks GitHub for a new release a few seconds after it starts and then every 6 hours. When there is one, an **Update** button appears in the notes window and in the tray menu. Updating:

1. downloads the release package and its `.sha256` checksum from this repository's Releases page only,
2. refuses to continue if the checksum doesn't match,
3. replaces the program files and restarts. Your notes are never touched.

## Your data

| What | Where |
|---|---|
| Notes, categories, settings | `%APPDATA%\Notara\notes.json` |
| Program files | `%LOCALAPPDATA%\Programs\Notara` |
| Error log (only if something goes wrong) | `%APPDATA%\Notara\error.log` |

`notes.json` is plain, readable JSON, so you can back it up, sync it or move it to another PC.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\Notara\uninstall.ps1"
```

Your notes stay in `%APPDATA%\Notara`. Add `-RemoveData` to delete them too.

## FAQ

<details>
<summary><b>Why is it written in PowerShell?</b></summary>

So it needs nothing beyond what's already on your PC, and so anyone can read exactly what it does. There's no compiled binary to trust. The window is real WPF (the same UI framework many Windows apps use), and PowerShell is just the glue.
</details>

<details>
<summary><b>The shortcut doesn't work.</b></summary>

Another app may already be using it. Notara shows a notice from the tray when that happens. <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd> and the tray icon always work. Games running in exclusive fullscreen can also hide the box, so use borderless/windowed mode.
</details>

<details>
<summary><b>Can I add my language?</b></summary>

Yes! Copy `locales/en.json` to `locales/<code>.json` (for example `de.json`), translate the values and open a pull request. It shows up in the language menu automatically.
</details>

## Contributing

Issues and pull requests are welcome. The whole app is a single file, [`Notara.ps1`](Notara.ps1). To try a change without touching your real notes, run it against a separate data folder:

```powershell
powershell -STA -ExecutionPolicy Bypass -File .\Notara.ps1 -DataDir "$env:TEMP\notara-dev"
```

<details>
<summary><b>Publishing a new version (maintainers)</b></summary>

1. Bump `$AppVersion` in `Notara.ps1` and commit.
2. Run `.\tools\release.ps1 -Notes "What changed"`.

The script builds `dist\notara-<version>.zip` with its `.sha256`, pushes, and creates the GitHub release. Everyone's Notara picks it up automatically. `tools\build-icon.ps1` redraws the icon from code.
</details>

## License

[MIT](LICENSE) © 2026 [0x7839332f](https://github.com/0x7839332f)
