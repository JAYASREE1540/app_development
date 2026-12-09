param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$FlutterArgs
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$backendDir = Join-Path $root "backend"
$appPy = Join-Path $backendDir "app.py"
$outLog = Join-Path $backendDir "flask.out.log"
$errLog = Join-Path $backendDir "flask.err.log"

function Test-BackendReady {
    try {
        $res = Invoke-WebRequest -Uri "http://127.0.0.1:5000/api/health" -TimeoutSec 2 -UseBasicParsing
        return ($res.StatusCode -eq 200)
    } catch {
        return $false
    }
}

if (-not (Test-BackendReady)) {
    Write-Host "[MARG] Starting Python Flask backend on port 5000..."
    Start-Process -FilePath "python" `
        -ArgumentList "`"$appPy`"" `
        -WorkingDirectory $backendDir `
        -WindowStyle Hidden `
        -RedirectStandardOutput $outLog `
        -RedirectStandardError $errLog

    $ready = $false
    for ($i = 0; $i -lt 30; $i++) {
        if (Test-BackendReady) {
            $ready = $true
            break
        }
        Start-Sleep -Milliseconds 250
    }

    if (-not $ready) {
        Write-Host "[MARG] ERROR: Flask backend failed to start. Check $errLog"
        if (Test-Path $errLog) { Get-Content $errLog -Tail 30 }
        exit 1
    }
    Write-Host "[MARG] Flask backend is running on http://127.0.0.1:5000"
} else {
    Write-Host "[MARG] Flask backend already running on http://127.0.0.1:5000"
}

$adb = Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"
if (Test-Path $adb) {
    try {
        & $adb reverse tcp:5000 tcp:5000 2>$null | Out-Null
    } catch {}
}

Set-Location $root
& flutter run @FlutterArgs
