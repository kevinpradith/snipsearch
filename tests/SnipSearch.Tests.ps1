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

        Add-Type -AssemblyName System.Drawing
        Add-Type -Path (& (Join-Path $PSScriptRoot '..\src\Install-BarcodeReader.ps1'))

        $script:code = Join-Path $TestDrive 'code.png'
        $writer = New-Object ZXing.BarcodeWriter
        $writer.Format = 'QR_CODE'
        $writer.Options.Width = $writer.Options.Height = 300
        $bitmap = $writer.Write('https://example.com/from-a-code')
        $bitmap.Save($script:code)
        $bitmap.Dispose()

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
        & $script:search -Image $script:code
        $LASTEXITCODE | Should -Be 0
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'https://example.com/from-a-code' }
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

    It 'sends a picture to Lens under a name curl can read' {
        & $script:search -Image $script:photo
        $LASTEXITCODE | Should -Be 0
        $script:upload.WasThere | Should -BeTrue
        $script:upload.Path | Should -Not -Match '[,;]'
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'https://lens.example/result' }
        $script:photo | Should -Exist -Because 'only the copy may go'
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

    It 'leaves nothing behind when there is no text to find' {
        & $script:search -Image $script:photo -Mode text
        $LASTEXITCODE | Should -Be 1
        Should -Invoke Start-Process -Times 0 -Exactly
        Should -Invoke curl.exe -Times 0 -Exactly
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
