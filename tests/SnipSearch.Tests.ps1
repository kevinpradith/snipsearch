<#
    What a snip sets off and what it leaves behind.

    Everything that would open a window, upload a picture or touch the clipboard
    is replaced, so this can run on a machine somebody is working on. The pictures
    are drawn here rather than kept as files. Needs Windows PowerShell 5.1, the
    same as the script itself.
#>

Describe 'Invoke-SnipSearch' {
    BeforeAll {
        $script:search = Join-Path $PSScriptRoot '..\src\Invoke-SnipSearch.ps1'
        $script:realTemp = $env:TEMP

        # Pester cannot replace the program, because Windows PowerShell has an
        # alias called curl. A function goes before both.
        function curl.exe { throw 'Every test has to replace this.' }

        # The script brings its own, and a mock goes before that as well.
        function Show-Message { param($Text, $Title) throw "Every test has to replace this: $Title, $Text" }

        Add-Type -AssemblyName System.Drawing, System.Windows.Forms
        Add-Type -Path (& (Join-Path $PSScriptRoot '..\src\Install-BarcodeReader.ps1'))

        function Save-Code([string]$Payload) {
            $path = Join-Path $TestDrive "$([guid]::NewGuid()).png"
            $writer = New-Object ZXing.BarcodeWriter
            $writer.Format = 'QR_CODE'
            $writer.Options.Width = $writer.Options.Height = 300
            $bitmap = $writer.Write($Payload)
            $bitmap.Save($path)
            $bitmap.Dispose()
            $path
        }

        # One line as a page shows it, with hardly anything around it.
        function Save-Line([string]$Words) {
            $path = Join-Path $TestDrive "$([guid]::NewGuid()).png"
            $font = New-Object Drawing.Font 'Segoe UI', 16, 'Regular', 'Pixel'
            $size = [Windows.Forms.TextRenderer]::MeasureText($Words, $font)
            $bitmap = New-Object Drawing.Bitmap ($size.Width + 8), ($size.Height + 4)
            $canvas = [Drawing.Graphics]::FromImage($bitmap)
            $canvas.Clear('White')
            $canvas.DrawString($Words, $font, [Drawing.Brushes]::Black, 4, 2)
            $canvas.Dispose()
            $bitmap.Save($path)
            $bitmap.Dispose()
            $path
        }

        $script:text = Join-Path $TestDrive 'text.png'
        $bitmap = New-Object Drawing.Bitmap 800, 300
        $canvas = [Drawing.Graphics]::FromImage($bitmap)
        $canvas.Clear('White')
        $canvas.DrawString("The quick brown fox jumps over`nthe lazy dog while the river`nruns past the old stone",
            (New-Object Drawing.Font 'Segoe UI', 34), [Drawing.Brushes]::Black, 10, 20)
        $canvas.Dispose()
        $bitmap.Save($script:text)
        $bitmap.Dispose()

        # curl reads a comma and a semicolon in a path as options of its own.
        $script:photo = Join-Path $TestDrive 'a photo, no text; none.png'
        $bitmap = New-Object Drawing.Bitmap 800, 600
        $canvas = [Drawing.Graphics]::FromImage($bitmap)
        $canvas.FillRectangle((New-Object Drawing.Drawing2D.LinearGradientBrush (
                    New-Object Drawing.Rectangle 0, 0, 800, 600), 'Navy', 'Orange', 45), 0, 0, 800, 600)
        $bitmap.Save($script:photo)

        # The same photo with a line of small print along its bottom edge.
        $script:captioned = Join-Path $TestDrive 'captioned.png'
        $canvas.FillRectangle([Drawing.Brushes]::White, 0, 565, 800, 35)
        $canvas.DrawString('Sunset over the harbour', (New-Object Drawing.Font 'Segoe UI', 14),
            [Drawing.Brushes]::Black, 10, 568)
        $canvas.Dispose()
        $bitmap.Save($script:captioned)
        $bitmap.Dispose()
    }

    BeforeEach {
        # A folder of its own shows whether anything stays behind.
        $env:TEMP = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid()))).FullName

        # Inside a mock $script: is the script that called it, hence the table.
        $script:upload = @{}
        Mock Start-Process {}
        Mock Set-Clipboard {}
        Mock Get-Clipboard { throw 'Every test that snips has to replace this.' }
        Mock Show-Message {}
        Mock curl.exe {
            $upload.Path = $args[[array]::IndexOf($args, '--form') + 1] -replace '^encoded_image=@'
            $upload.WasThere = Test-Path -LiteralPath $upload.Path
            'https://lens.example/result'
        }
    }

    AfterEach {
        $left = Get-ChildItem -LiteralPath $env:TEMP -Force
        $env:TEMP = $script:realTemp
        $left | Should -BeNullOrEmpty -Because 'a snip is deleted once it has been looked up'
    }

    It 'opens the link in a QR code' {
        & $script:search -Image (Save-Code 'https://example.com/from-a-code')
        $LASTEXITCODE | Should -Be 0
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'https://example.com/from-a-code' }
        Should -Invoke curl.exe -Times 0 -Exactly
    }

    It 'shows what else a QR code says and opens nothing: <_>' -ForEach @(
        'C:\Windows\System32\calc.exe', 'file://server/share/tool.exe', 'ms-settings:privacy', 'only words'
    ) {
        & $script:search -Image (Save-Code $_)
        $LASTEXITCODE | Should -Be 0
        Should -Invoke Show-Message -Times 1 -Exactly -ParameterFilter { $Text -eq $_ }
        Should -Invoke Set-Clipboard -Times 1 -Exactly
        Should -Invoke Start-Process -Times 0 -Exactly
        Should -Invoke curl.exe -Times 0 -Exactly
    }

    It 'searches for text and copies it' {
        & $script:search -Image $script:text
        $LASTEXITCODE | Should -Be 0
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
            $FilePath -like 'https://www.google.com/search?q=The%20quick%20brown%20fox*'
        }
        Should -Invoke Set-Clipboard -Times 1 -Exactly
        Should -Invoke curl.exe -Times 0 -Exactly
    }

    It 'reads a snip of a single line' {
        $line = Save-Line 'The quick brown fox jumps over the lazy dog'
        & $script:search -Image $line
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'https://www.google.com/search?q=The%20quick%20brown%20fox%20jumps%20over%20the%20lazy%20dog'
        }
        Should -Invoke curl.exe -Times 0 -Exactly

        & $script:search -Image $line -TextCoverage 0.9
        Should -Invoke curl.exe -Times 1 -Exactly -Because 'letters do not fill nine tenths of a line'
    }

    It 'takes a single short word for text only when told to' {
        $word = Save-Line 'laptop'
        & $script:search -Image $word
        Should -Invoke curl.exe -Times 1 -Exactly
        & $script:search -Image $word -Mode text
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'https://www.google.com/search?q=laptop' }
        Should -Invoke curl.exe -Times 1 -Exactly
    }

    It 'sends a picture to Lens under a name curl can read' {
        & $script:search -Image $script:photo
        $LASTEXITCODE | Should -Be 0
        $script:upload.WasThere | Should -BeTrue
        $script:upload.Path | Should -Not -Match '[,;]'
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'https://lens.example/result' }
        $script:photo | Should -Exist -Because 'only the copy may go'
    }

    It 'says so when Lens cannot be reached' {
        Mock curl.exe {}
        & $script:search -Image $script:photo
        $LASTEXITCODE | Should -Be 1
        Should -Invoke Show-Message -Times 1 -Exactly -ParameterFilter { $Text -like '*could not be uploaded*' }
        Should -Invoke Start-Process -Times 0 -Exactly
    }

    It 'does not take the caption of a photo for its subject' {
        & $script:search -Image $script:captioned
        Should -Invoke curl.exe -Times 1 -Exactly
        Should -Invoke Set-Clipboard -Times 0 -Exactly
    }

    It 'reads the caption when any text at all is enough' {
        & $script:search -Image $script:captioned -TextCoverage 0
        Should -Invoke Set-Clipboard -Times 1 -Exactly
        Should -Invoke curl.exe -Times 0 -Exactly
    }

    It 'says with -Verbose how much of a snip is text' {
        & $script:search -Image $script:text -Verbose 4>&1 | Out-String | Should -Match 'Text covers \d\d[.,]\d ?% of the snip'
        & $script:search -Image $script:captioned -Verbose 4>&1 | Out-String | Should -Match 'Text covers \d[.,]\d ?% of the snip'
    }

    It 'sends text to Lens when told to' {
        & $script:search -Image $script:text -Mode lens
        Should -Invoke curl.exe -Times 1 -Exactly
        Should -Invoke Set-Clipboard -Times 0 -Exactly
    }

    It 'leaves nothing behind when the file is not a picture' {
        $broken = Join-Path $TestDrive 'broken.png'
        Set-Content -LiteralPath $broken -Value 'not a picture'
        & $script:search -Image $broken
        Should -Invoke Set-Clipboard -Times 0 -Exactly
    }

    It 'says so when there is no text to find' {
        & $script:search -Image $script:photo -Mode text
        $LASTEXITCODE | Should -Be 1
        Should -Invoke Show-Message -Times 1 -Exactly -ParameterFilter { $Text -like 'No text*' }
        Should -Invoke Start-Process -Times 0 -Exactly
        Should -Invoke curl.exe -Times 0 -Exactly
    }
}

Describe 'Invoke-SnipSearch without a picture given' {
    BeforeAll {
        $script:search = Join-Path $PSScriptRoot '..\src\Invoke-SnipSearch.ps1'
        function Show-Message { param($Text, $Title) throw "Every test has to replace this: $Title, $Text" }

        Add-Type -AssemblyName System.Drawing
        $bitmap = New-Object Drawing.Bitmap 400, 300
        $file = New-Object IO.MemoryStream
        $bitmap.Save($file, [Drawing.Imaging.ImageFormat]::Png)
        $bitmap.Dispose()
        $script:capture = $file.ToArray()
    }

    BeforeEach {
        # The mocks run inside the script, whose own $script: is not the one of
        # this file. A name without it is looked up in both.
        $script:seen = New-Object Collections.Generic.List[string]
        Mock Set-Clipboard { $seen.Add('cleared') }
        Mock Start-Process { $seen.Add($FilePath) }
        Mock Show-Message { $seen.Add($Text) }

        # Nobody waits here: every look at the clock finds it a second later.
        $script:clock = @{ Now = [datetime]'2026-01-01' }
        Mock Get-Date { ($clock.Now = $clock.Now.AddSeconds(1)) }
        Mock Start-Sleep {}
    }

    It 'takes the picture that the snip overlay leaves, and not an older one' {
        Mock Get-Clipboard { if ($clock.Now.Second -gt 5) { New-Object Drawing.Bitmap (New-Object IO.MemoryStream (, $capture)) } }
        & $script:search -Mode text
        $script:seen | Should -Be 'cleared', 'explorer.exe', 'No text found in the snip.'
    }

    It 'leaves the snip to a newer search' {
        # The inner search really sleeps, since a mock does not call itself.
        Mock Start-Sleep {
            # What nobody holds on to is gone by the time the next one comes.
            [GC]::Collect()
            [GC]::WaitForPendingFinalizers()
            & $search -Mode text
        }
        Mock Get-Clipboard { New-Object Drawing.Bitmap (New-Object IO.MemoryStream (, $capture)) }
        & $script:search -Mode text
        $LASTEXITCODE | Should -Be 1
        $script:seen | Should -Be 'cleared', 'explorer.exe', 'cleared', 'explorer.exe', 'No text found in the snip.'
    }

    It 'ends without a word when no picture comes' {
        Mock Get-Clipboard {}
        & $script:search -Mode text
        $LASTEXITCODE | Should -Be 1
        $script:seen | Should -Be 'cleared', 'explorer.exe'
        ($script:clock.Now - [datetime]'2026-01-01').TotalSeconds | Should -BeGreaterThan 60 -Because 'that is how long it waits'
        ($script:clock.Now - [datetime]'2026-01-01').TotalSeconds | Should -BeLessThan 70
    }
}

Describe 'Install-SnipSearch' {
    BeforeAll {
        $script:install = Join-Path $PSScriptRoot '..\Install-SnipSearch.ps1'
        $script:realFolders = $env:APPDATA, $env:LOCALAPPDATA

        $script:shell = New-Object -ComObject WScript.Shell
        function Get-Shortcut([string]$Name) { $script:shell.CreateShortcut((Join-Path $script:startMenu $Name)) }
    }

    BeforeEach {
        $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid()))).FullName
        $env:APPDATA = $env:LOCALAPPDATA = $folder
        $script:startMenu = Join-Path $folder 'Microsoft\Windows\Start Menu\Programs'
        New-Item -ItemType Directory -Path $script:startMenu | Out-Null
        Mock Invoke-WebRequest { throw 'no connection' }
    }

    AfterEach {
        $env:APPDATA, $env:LOCALAPPDATA = $script:realFolders
    }

    It 'registers three keys, and says so when the barcode library cannot be fetched' {
        $said = & $script:install -WarningVariable warned -WarningAction SilentlyContinue
        $said | Should -Be @(
            'CTRL+ALT+L  SnipSearch.lnk'
            'CTRL+ALT+K  SnipSearch (image).lnk'
            'CTRL+ALT+T  SnipSearch (text).lnk'
        )
        $warned | Should -Be 'QR and barcode reading will be skipped: no connection'

        $launcher = (Resolve-Path (Join-Path $PSScriptRoot '..\src\SnipSearch.vbs')).Path
        foreach ($expected in @('SnipSearch.lnk', 'L', ''), @('SnipSearch (image).lnk', 'K', ' lens'), @('SnipSearch (text).lnk', 'T', ' text')) {
            $shortcut = Get-Shortcut $expected[0]
            $shortcut.Hotkey | Should -Be "Alt+Ctrl+$($expected[1])"
            $shortcut.TargetPath | Should -BeLike '*\wscript.exe'
            $shortcut.Arguments | Should -Be ('"{0}"{1}' -f $launcher, $expected[2])
        }
    }

    It 'puts a changed shortcut right when it runs again' {
        & $script:install -WarningAction SilentlyContinue
        $shortcut = Get-Shortcut 'SnipSearch.lnk'
        $shortcut.Hotkey = 'Alt+Ctrl+J'
        $shortcut.Arguments = '"C:\before\the\move\src\SnipSearch.vbs"'
        $shortcut.Save()
        & $script:install -WarningAction SilentlyContinue
        (Get-Shortcut 'SnipSearch.lnk').Hotkey | Should -Be 'Alt+Ctrl+L'
        (Get-Shortcut 'SnipSearch.lnk').Arguments | Should -Not -BeLike '*before*'
    }

    It 'removes its own shortcuts and nothing else' {
        & $script:install -WarningAction SilentlyContinue
        Set-Content -LiteralPath (Join-Path $script:startMenu 'Snipping Tool.lnk') -Value 'not ours'
        & $script:install -Uninstall | Should -Be 'removed  SnipSearch.lnk', 'removed  SnipSearch (image).lnk', 'removed  SnipSearch (text).lnk'
        (Get-ChildItem -LiteralPath $script:startMenu).Name | Should -Be 'Snipping Tool.lnk'
        & $script:install -Uninstall | Should -BeNullOrEmpty
    }

    It 'changes nothing when only asked what it would do' {
        & $script:install -WhatIf -WarningVariable warned | Should -BeNullOrEmpty
        $warned | Should -BeNullOrEmpty
        Get-ChildItem -LiteralPath $script:startMenu | Should -BeNullOrEmpty
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly

        & $script:install -WarningAction SilentlyContinue
        & $script:install -Uninstall -WhatIf | Should -BeNullOrEmpty
        (Get-ChildItem -LiteralPath $script:startMenu).Count | Should -Be 3
    }
}

Describe 'Install-BarcodeReader' {
    BeforeAll {
        $script:install = Join-Path $PSScriptRoot '..\src\Install-BarcodeReader.ps1'
        $script:realAppData = $env:LOCALAPPDATA
        Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

        # The package as the installer expects it, around a library that is not the one.
        $folder = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'package\lib\net48')
        Set-Content -LiteralPath (Join-Path $folder.FullName 'zxing.dll') -Value 'somebody else''s code'
        $script:wrongPackage = Join-Path $TestDrive 'package.zip'
        $archive = [IO.Compression.ZipFile]::Open($script:wrongPackage, 'Create')
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $archive, (Join-Path $folder.FullName 'zxing.dll'), 'lib/net48/zxing.dll')
        $archive.Dispose()
    }

    BeforeEach {
        $env:LOCALAPPDATA = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid()))).FullName
        $script:library = Join-Path $env:LOCALAPPDATA 'SnipSearch'
    }

    AfterEach {
        $env:LOCALAPPDATA = $script:realAppData
    }

    It 'keeps nothing of a library with the wrong hash' {
        Mock Invoke-WebRequest { Copy-Item -LiteralPath $wrongPackage -Destination $OutFile }
        { & $script:install } | Should -Throw '*does not match the expected*'
        Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        Get-ChildItem -LiteralPath $script:library -Force | Should -BeNullOrEmpty
    }

    It 'throws a changed library away even without a connection' {
        New-Item -ItemType Directory -Path $script:library | Out-Null
        Set-Content -LiteralPath (Join-Path $script:library 'zxing.dll') -Value 'changed since'
        Mock Invoke-WebRequest { throw 'no connection' }
        { & $script:install } | Should -Throw 'no connection'
        Get-ChildItem -LiteralPath $script:library -Force | Should -BeNullOrEmpty
    }
}
