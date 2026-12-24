# Security Policy

## Supported versions

The latest commit on `main` is the only supported version.

## Reporting a vulnerability

Report privately through
[GitHub Security Advisories](https://github.com/kevinpradith/snipsearch/security/advisories/new).
Please do not open a public issue for anything exploitable.

Expect an acknowledgement within seven days, and a fix or an explanation of why
it is not one within thirty.

## What SnipSearch touches

Worth knowing before you audit it:

- **It reads the screen when you ask it to.** A snip is written to `%TEMP%` and
  deleted as soon as it has been looked up. What Windows itself keeps of a snip,
  in the clipboard for instance, follows the settings of Windows.
- **It takes the snip from the clipboard**, and empties the clipboard before that.
  Windows does not say when a snip is cancelled, so SnipSearch goes on waiting for
  up to a minute. A picture that you copy elsewhere in that time is looked up like
  a snip. A new snip ends the wait of the one before.
- **The Lens path uploads that image to Google.** This is the only case where
  the image leaves the machine. Barcode decoding and OCR happen locally.
- **The text path sends OCR text to Google as a search query**, 300 characters at
  most, and copies all of it to the clipboard.
- **The installer downloads one assembly** from NuGet, [ZXing.NET](https://github.com/micjahn/ZXing.Net),
  and gives it the name the search loads only once it matches a SHA-256 pinned in
  `src/Install-BarcodeReader.ps1`. Nothing else is fetched at runtime.
- **A decoded QR code is opened with `Start-Process`.** Only strings matching a
  URL scheme in the allowlist are opened; anything else is shown in a dialog and
  copied to the clipboard rather than executed. Text that is nothing but such a
  link is opened as well. A malicious QR code can still send you to a malicious
  site, exactly as a phone camera would.
