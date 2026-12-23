<#
.SYNOPSIS
    Snip a region of the screen and look it up, the way Circle to Search does.

.DESCRIPTION
    Captures a region with the Windows snip overlay, then routes it by content:
    a QR code or barcode opens its link, a snip that is mostly text becomes a
    Google search for that text, and anything else goes to Google Lens.

    Text only counts as the subject of a snip when it covers enough of the
    snipped area, so a photo carrying a small caption still goes to Lens.

.PARAMETER Mode
    auto (default) routes by content. lens forces the visual search. text
    forces the text lookup and copies the text to the clipboard.

.PARAMETER Image
    Route this image file instead of snipping the screen. Useful for trying a
    change without reaching for the screen.

.PARAMETER TextCoverage
    How much of the snip text must cover before the snip counts as text rather
    than a picture. 0.05 means five percent.

.EXAMPLE
    Invoke-SnipSearch.ps1
    Snip, and let the content decide where it goes.

.EXAMPLE
    Invoke-SnipSearch.ps1 -Mode text
    Snip, read the text, and search for it even if it is a caption on a photo.

.EXAMPLE
    Invoke-SnipSearch.ps1 -Image .\screenshot.png
    Route an existing file, without snipping.
#>
[CmdletBinding()]
param(
    [ValidateSet('auto', 'lens', 'text')]
    [string]$Mode = 'auto',

    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$Image,

    [ValidateRange(0.0, 1.0)]
    [double]$TextCoverage = 0.05
)

Set-StrictMode -Version Latest

# Text recognition loads WinRT types, which only .NET Framework projects.
if ($PSVersionTable.PSEdition -eq 'Core') {
    throw 'Run this with Windows PowerShell 5.1 (powershell.exe), not PowerShell 7.'
}

Add-Type -AssemblyName System.Windows.Forms

# Links we should follow rather than search for, from a QR code or from OCR.
$LinkPattern = '^\s*((https?|ftp)://|www\.)\S+\s*$|^\s*(mailto|tel|bitcoin|upi):\S+\s*$'

function Show-Message {
    <# Behind a hotkey there is no console, so this is the way to say something. #>
    param([Parameter(Mandatory)][string]$Text, [string]$Title = 'SnipSearch')

    [Windows.Forms.MessageBox]::Show($Text, $Title) | Out-Null
}

function Open-Result {
    param([Parameter(Mandatory)][string]$Text)

    $trimmed = $Text.Trim()
    if ($trimmed -match $LinkPattern) {
        if ($trimmed -like 'www.*') { $trimmed = "https://$trimmed" }
        Start-Process $trimmed
    } else {
        if ($trimmed.Length -gt 300) { $trimmed = $trimmed.Substring(0, 300) }
        Start-Process ('https://www.google.com/search?q=' + [uri]::EscapeDataString($trimmed))
    }
}

function Save-ScreenSnip {
    <# Returns $false if the user cancelled, or went on to another search. #>
    param([Parameter(Mandatory)][string]$Destination)

    # Windows does not say when a snip is cancelled, so a search waits for its
    # picture until the time is up. It gives way to a newer one, or both would
    # take the next snip and look it up twice. The number of the newest lies in
    # memory that all of them share for as long as one holds on to it.
    $turn = Get-Random
    $shared = [IO.MemoryMappedFiles.MemoryMappedFile]::CreateOrOpen('SnipSearch', 4)
    $newest = $shared.CreateViewAccessor()
    $newest.Write(0, $turn)

    try { Set-Clipboard $null } catch { Write-Verbose 'Clipboard was busy.' }
    Start-Process 'explorer.exe' 'ms-screenclip:'

    $image = $null
    $deadline = (Get-Date).AddSeconds(60)
    while (-not $image -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 250
        try { $image = Get-Clipboard -Format Image } catch { Write-Verbose 'Clipboard was busy.' }
        if ($newest.ReadInt32(0) -ne $turn) { return $false }
    }
    if (-not $image) { return $false }

    $image.Save($Destination, [Drawing.Imaging.ImageFormat]::Png)
    $image.Dispose()
    $true
}

function Read-Barcode {
    <# Returns the payload of a QR code or barcode in the image, else $null.
       What Windows has for barcodes reads from cameras and scanners, so this
       needs the ZXing.NET assembly the installer fetches; without it the step
       is skipped rather than failing. #>
    param([Parameter(Mandatory)][string]$Path)

    $assembly = Join-Path $env:LOCALAPPDATA 'SnipSearch\zxing.dll'
    if (-not (Test-Path -LiteralPath $assembly)) {
        Write-Verbose 'ZXing.NET is not installed, skipping barcode detection.'
        return $null
    }

    try {
        Add-Type -Path $assembly
        Add-Type -AssemblyName System.Drawing

        $reader = New-Object ZXing.BarcodeReader
        $reader.AutoRotate = $true          # A snip of a screen is rarely square on.
        $reader.Options.TryHarder = $true

        $bitmap = New-Object System.Drawing.Bitmap $Path
        try { $result = $reader.Decode($bitmap) } finally { $bitmap.Dispose() }
    } catch {
        Write-Verbose "Barcode detection did not run: $_"
        return $null
    }

    if ($result) { $result.Text } else { $null }
}

function Read-ImageText {
    <# Returns the OCR text and the fraction of the image it covers. #>
    param([Parameter(Mandatory)][string]$Path)

    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
            $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
            $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]

    function Await($operation, $type) {
        $task = $asTask.MakeGenericMethod($type).Invoke($null, @($operation))
        $task.Wait() | Out-Null
        $task.Result
    }

    $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
    $null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
    $null = [Windows.Media.Ocr.OcrEngine, Windows.Media.Ocr, ContentType = WindowsRuntime]

    $result = [pscustomobject]@{ Text = ''; Coverage = 0.0 }
    try {
        $file = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($Path)) ([Windows.Storage.StorageFile])
        $stream = Await ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
        $decoder = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])

        # Windows finds nothing in a picture less than 40 pixels wide or high,
        # and a snip of one line of text is lower than that.
        $times = [Math]::Ceiling(40 / [Math]::Min($decoder.PixelWidth, $decoder.PixelHeight))
        $size = New-Object Windows.Graphics.Imaging.BitmapTransform
        $size.ScaledWidth = $decoder.PixelWidth * $times
        $size.ScaledHeight = $decoder.PixelHeight * $times
        $size.InterpolationMode = 'Fant'
        $bitmap = Await ($decoder.GetSoftwareBitmapAsync('Bgra8', 'Premultiplied', $size, 'RespectExifOrientation', 'DoNotColorManage')) ([Windows.Graphics.Imaging.SoftwareBitmap])

        $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
        if (-not $engine) { return $result }

        $ocr = Await ($engine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])
        $inked = 0.0
        foreach ($line in $ocr.Lines) {
            foreach ($word in $line.Words) {
                $inked += $word.BoundingRect.Width * $word.BoundingRect.Height
            }
        }
        $result.Text = ($ocr.Text -replace '\s+', ' ').Trim()
        $result.Coverage = $inked / ($bitmap.PixelWidth * $bitmap.PixelHeight)
    } catch {
        Write-Verbose "OCR did not run: $_"
    }
    $result
}

function Search-WithLens {
    param([Parameter(Mandatory)][string]$Path)

    # curl.exe ships with Windows; the upload answers with the results page.
    $url = & curl.exe --silent --location --max-time 20 --output NUL --write-out '%{url_effective}' `
        --user-agent 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)' `
        --form "encoded_image=@$Path" 'https://lens.google.com/v3/upload'

    if ($url -like 'http*') {
        Start-Process $url
        return $true
    }

    # Nothing opened, so say so rather than failing silently behind a hotkey.
    Show-Message 'The snip could not be uploaded to Google Lens.'
    $false
}

# Always a copy with a name of our own: curl takes a comma or a semicolon in a
# path for one of its options, and the copy can go when the search is over.
$snip = Join-Path $env:TEMP ('snipsearch-{0}{1}' -f [guid]::NewGuid(), $(
        if ($Image) { [IO.Path]::GetExtension($Image) } else { '.png' }))

try {
    if ($Image) {
        Copy-Item -LiteralPath $Image -Destination $snip -ErrorAction Stop
    } elseif (-not (Save-ScreenSnip -Destination $snip)) {
        exit 1
    }

    if ($Mode -eq 'auto') {
        $barcode = Read-Barcode -Path $snip
        if ($barcode) {
            if ($barcode -match $LinkPattern) {
                Open-Result -Text $barcode
            } else {
                Set-Clipboard $barcode
                Show-Message $barcode -Title 'Barcode content'
            }
            exit 0
        }
    }

    if ($Mode -ne 'lens') {
        $ocr = Read-ImageText -Path $snip
        Write-Verbose ('Text covers {0:P1} of the snip.' -f $ocr.Coverage)
        # One short word is no reason to take a picture for text, unless text is
        # what was asked for.
        $wordy = ((($ocr.Text -split ' ').Count -ge 2 -and $ocr.Text.Length -ge 4) -or $ocr.Text.Length -ge 8)
        $isText = if ($Mode -eq 'text') { [bool]$ocr.Text } else { $wordy -and $ocr.Coverage -ge $TextCoverage }
        if ($isText) {
            Set-Clipboard $ocr.Text
            Open-Result -Text $ocr.Text
            exit 0
        }
        if ($Mode -eq 'text') {
            Show-Message 'No text found in the snip.'
            exit 1
        }
    }

    if (Search-WithLens -Path $snip) { exit 0 } else { exit 1 }
} finally {
    Remove-Item -LiteralPath $snip -ErrorAction SilentlyContinue
}
