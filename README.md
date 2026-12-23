# SnipSearch

[![CI](https://github.com/kevinpradith/snipsearch/actions/workflows/ci.yml/badge.svg)](https://github.com/kevinpradith/snipsearch/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-Windows%2011-0078d4.svg)](#what-it-runs-on)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391fe.svg)](#what-it-runs-on)

**Circle to Search for the Windows 11 machines Microsoft left out.**

Press a key, drag a box around anything on the screen, and what is in it gets
looked up. Windows calls this Click to Do and offers it only on Copilot+ PCs and
eligible Cloud PCs. SnipSearch is built from parts that ship with Windows 11.

| In the snip | What happens |
| --- | --- |
| a QR code or barcode | its link opens; anything else it says is shown and copied |
| mostly text | the text is copied and searched for, or opened if it is a link |
| anything else | Google Lens looks for the picture |

## How it decides

Whoever snips a paragraph wants its words, not pictures that look like it. So
SnipSearch looks at the snip on your machine first and uploads it only when it
is a picture.

```mermaid
flowchart TD
    A["Ctrl+Alt+L"] --> B["Windows snip overlay"]
    B --> C{"QR code or barcode?"}
    C -- yes --> D["Open its link"]
    C -- no --> E{"Text covering 5% or more<br/>of the snip?"}
    E -- yes --> F["Google search for the text"]
    E -- no --> G["Google Lens visual search"]
```

That 5% is the whole trick. A screenshot of a sentence is roughly 20% text by
area; a photo with a caption in the corner is under 1%. Below the threshold a
snip counts as a picture that happens to have words on it, so a photo of a camera
does not turn into a search for the word printed on its body. One short word on
its own counts as a picture too.

## Install

You need Windows 11. There is nothing to build and nothing to install first.

### 1. Get the files

Put them where they can stay, because the hotkeys point at this folder.

With git:

```powershell
git clone https://github.com/kevinpradith/snipsearch.git
cd snipsearch
```

Without git, download the
[ZIP of the current version](https://github.com/kevinpradith/snipsearch/archive/refs/heads/main.zip),
extract it, and open PowerShell in the extracted folder.

### 2. Run the installer

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File Install-SnipSearch.ps1
```

`-ExecutionPolicy Bypass` is there because Windows runs no script files unless
told to. It holds for this one command and changes nothing on the machine. Add
`-WhatIf` to see first what the installer would do.

It prints four lines:

```text
CTRL+ALT+L  SnipSearch.lnk
CTRL+ALT+K  SnipSearch (image).lnk
CTRL+ALT+T  SnipSearch (text).lnk
ready     C:\Users\you\AppData\Local\SnipSearch\zxing.dll
```

The first three are the hotkeys, the last one is the library that reads
barcodes. A warning in its place means that the library could not be fetched:
barcodes are not read then, everything else works.

### 3. Use it

Press `Ctrl+Alt+L`. The screen dims; drag a box around what you want to look up.

| Key | What it does |
| --- | --- |
| `Ctrl+Alt+L` | decides by what is in the snip |
| `Ctrl+Alt+K` | always Google Lens, for a picture that has text on it |
| `Ctrl+Alt+T` | always the text, even a single word |

For other keys, change the table at the top of `Install-SnipSearch.ps1` and run it
again.

A touchpad can press the key for you: Settings → Bluetooth & devices → Touchpad →
Advanced gestures → Configure three-finger gestures → Tap → Custom shortcut, then
record `Ctrl+Alt+L`.

### Update

Get the new files into the same folder, with `git pull` or with the ZIP, and run
the installer again. It is always safe to run again: it puts the shortcuts back
the way it makes them.

### Remove

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File Install-SnipSearch.ps1 -Uninstall
```

That removes the hotkeys. Delete the folder and `%LOCALAPPDATA%\SnipSearch`, where
the barcode library lies, to remove every trace.

## What it runs on

| Job | What does it |
| --- | --- |
| Capture | the Windows snip overlay (`ms-screenclip:`) |
| Text recognition | `Windows.Media.Ocr`, on the machine |
| Upload | the `curl.exe` that ships with Windows |
| Running without a console flash | `wscript.exe` |

The script that ties them together needs Windows PowerShell 5.1, which comes with
Windows 11. PowerShell 7 cannot call the text recognition of Windows on its own.
The hotkeys start the right one.

The one part from elsewhere is the barcode reader,
[ZXing.NET](https://github.com/micjahn/ZXing.Net). The installer fetches it from
NuGet and keeps it only if it matches the SHA-256 written down in
`src/Install-BarcodeReader.ps1`.

## Privacy

Barcodes and text are read on your machine. Two things leave it: a snip that goes
to Google Lens is uploaded, and text goes to Google as a search, its first 300
characters at most.

Windows does not say when a snip is cancelled. SnipSearch then goes on waiting for
up to a minute, and takes a picture that you copy elsewhere in that time for the
snip.

[SECURITY.md](SECURITY.md) lists everything it touches.

## Troubleshooting

### The hotkey does nothing

If the folder has moved, run the installer again from its new place.

Otherwise restart Explorer, since a new hotkey is not always picked up before
that. This closes its open windows:

```powershell
Stop-Process -Name explorer -Force
```

If the key still does nothing, another program may own it. Pick
[another one](#3-use-it).

### "running scripts is disabled on this system"

The command ran without `-ExecutionPolicy Bypass`; use the whole line from
[Install](#2-run-the-installer). If the message stays, a Group Policy decides
about scripts on this machine, and a command cannot change that.

### A photo turns into a text search, or text into a picture

Save a picture of the case and see how much of it counts as text:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File src\Invoke-SnipSearch.ps1 -Image sample.png -Verbose
```

Then change `$TextCoverage = 0.05` near the top of `src\Invoke-SnipSearch.ps1`. The
hotkeys use the new number from the next snip on.

### Text always goes to Google Lens

Windows reads text only in the languages of your profile that it has text
recognition for. Add one of those, such as English, under Settings → Time &
language → Language & region.

### Barcodes are never read

Run the installer again. Its last line says whether the library is there.

## Contributing

Questions, bugs and ideas go to the
[issues](https://github.com/kevinpradith/snipsearch/issues).
[CONTRIBUTING.md](CONTRIBUTING.md) says how to work on SnipSearch, and
[CHANGELOG.md](CHANGELOG.md) what has changed.

SnipSearch is made and looked after by [Kevin Praditiansyah](https://kevinpradith.cv).

## License

[MIT](LICENSE) © Kevin Praditiansyah
