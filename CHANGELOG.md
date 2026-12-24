# Changelog

All notable changes to this project are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-24

### Added

- The script refuses to run under PowerShell 7 with an explanation, rather than
  failing inside the text recognition step.
- `-Verbose` says how much of a snip is text, which is the number to know before
  changing the threshold.

### Changed

- The README walks through installing step by step, including getting the files
  without git, what the installer should print, and what to do after moving the
  folder.

### Fixed

- A snip of one line of text is read. Windows finds nothing in a picture less
  than 40 pixels high or wide, so a snip drawn close around a line went to
  Google Lens as a picture.
- `Ctrl+Alt+T` takes a single short word as well, and says so when a snip holds
  no text. Both ended without a word.
- A snip made within a minute of a cancelled one is looked up once. The cancelled
  search was still waiting for its picture and took the same one, so the result
  opened twice.
- `Install-SnipSearch.ps1 -WhatIf` only says what it would do. It fetched the
  barcode library all the same, or warned about it for no reason, and with
  `-Uninstall` it reported shortcuts as removed that were still there.
- `-Image` works with a comma or a semicolon in the path when the picture goes to
  Google Lens. curl took what followed for one of its options and did not find
  the file.

### Security

- A snip is deleted as soon as it has been looked up. The last one stayed in
  `%TEMP%` until the next, whatever was on the screen at the time.
- The barcode library gets its name only after its hash has been checked. It was
  unpacked to its final place first, so a search in that moment could load a
  file nobody had verified. One that does not match is deleted, also when there
  is no connection to replace it.

## [0.1.0] - 2026-09-04

### Added

- Snip a region of the screen and route it by what is in it: a QR code or
  barcode opens its link, a snip that is mostly text becomes a Google search for
  that text, and anything else goes to Google Lens.
- Three hotkeys: `Ctrl+Alt+L` routes by content, `Ctrl+Alt+K` forces Google
  Lens, `Ctrl+Alt+T` forces the text lookup and copies the text.
- `Install-SnipSearch.ps1`, which registers the hotkeys and removes them again
  with `-Uninstall`.
- A text coverage threshold, so a photo carrying a small caption still reaches
  Lens instead of searching for the caption. `-TextCoverage` overrides it.
- Barcode decoding through ZXing.NET, fetched once by the installer and verified
  against a pinned SHA-256.

[Unreleased]: https://github.com/kevinpradith/snipsearch/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/kevinpradith/snipsearch/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/kevinpradith/snipsearch/releases/tag/v0.1.0
