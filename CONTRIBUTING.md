# Contributing

Thanks for taking the time. SnipSearch is small on purpose, so the bar for new
code is that it earns its place: prefer something Windows already ships over a
new dependency, and a few lines over a new file.

## Getting set up

You need Windows 11 and the PowerShell that ships with it. Nothing to build.

```powershell
git clone https://github.com/kevinpradith/snipsearch.git
cd snipsearch
powershell -NoProfile -ExecutionPolicy Bypass -File Install-SnipSearch.ps1
```

Install [PSScriptAnalyzer](https://github.com/PowerShell/PSScriptAnalyzer) and
[Pester](https://pester.dev) once, since CI will run both against your pull
request anyway. Windows brings an old Pester with another signature, which is
what the last switch is for. The first line lets scripts run in this window, which
Windows does not do by default. Every command below needs it, once in each new
window:

```powershell
Set-ExecutionPolicy Bypass -Scope Process
Install-Module PSScriptAnalyzer -Scope CurrentUser
Install-Module Pester -Scope CurrentUser -Force -SkipPublisherCheck
```

## Finding your way

| File | What it does |
| --- | --- |
| `Install-SnipSearch.ps1` | registers or removes the hotkeys |
| `src/SnipSearch.vbs` | runs the search without a console window |
| `src/Invoke-SnipSearch.ps1` | takes the snip and decides where it goes |
| `src/Install-BarcodeReader.ps1` | fetches and checks ZXing.NET |
| `tests/SnipSearch.Tests.ps1` | tests all of them but the launcher |

## Working on the routing

Route a file instead of the screen. This is far quicker than reaching for a
screenshot every time, and `-Verbose` prints how much of the snip is text and why
a step was skipped.

```powershell
.\src\Invoke-SnipSearch.ps1 -Image .\sample.png -Mode auto -Verbose
```

Three images cover the interesting cases: a QR code, a screenshot of a
paragraph, and a photo with a small caption on it. The last one is the one that
regresses: if the caption starts winning, the text coverage threshold is wrong.

## Before you open a pull request

```powershell
Invoke-ScriptAnalyzer -Path . -Recurse
Invoke-Pester -Path tests
```

The first must report nothing. The second draws a QR code, a paragraph and a
photo with and without a caption, and checks where each one goes and that no copy
stays behind. It also runs the installer with a start menu of its own. Everything
that would open a window, upload a picture or touch the clipboard is replaced, so
nothing happens on your screen. A fix comes with a test that fails without it.

If you changed how text or codes are recognised, route three pictures of your own
as well: the drawn ones are easier to read than real ones.

`main` only takes pull requests, and their checks have to pass.

## Style

- PowerShell follows the [PowerShell Practice and Style](https://poshcode.gitbook.io/powershell-practice-and-style)
  guide: approved Verb-Noun names, `PascalCase` for functions and parameters,
  four spaces, comment-based help on anything a user runs directly.
- Comments explain why a line exists, not what it does. If a threshold or a
  workaround is not obvious in six months, say what it is guarding against.
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/):
  `feat:`, `fix:`, `docs:`, `refactor:`, `build:`, `chore:`. Write the body in
  full sentences, explaining what was wrong before.

## Reporting things

Bugs and ideas both go to [Issues](https://github.com/kevinpradith/snipsearch/issues).
For anything security related, read [SECURITY.md](SECURITY.md) first.
