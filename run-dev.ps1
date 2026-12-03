param(
    [int]$BackendPort = 8001,
    [int]$WebPort = 5173,
    [ValidateSet('chrome', 'web-server')]
    [string]$Device = 'chrome'
)

$ErrorActionPreference = 'Stop'
$projectRoot = $PSScriptRoot
$backendDirectory = Join-Path $projectRoot 'backend_django'
$frontendDirectory = Join-Path $projectRoot 'flutter_login'
$backendPython = Join-Path $backendDirectory 'venv\Scripts\python.exe'
$logDirectory = Join-Path $projectRoot '.local'

if (-not (Test-Path -LiteralPath $backendPython)) {
    throw 'Backend venv is missing. Install backend_django/requirements.txt first.'
}
$flutterCommand = (Get-Command flutter -ErrorAction Stop).Source

# Refuse to overlap an existing server; stop only the process started here.
foreach ($port in @($BackendPort, $WebPort)) {
    $portProbe = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $port)
    try { $portProbe.Start() }
    catch { throw "Port $port is already in use. Close its server or choose -BackendPort / -WebPort." }
    finally { $portProbe.Stop() }
}

New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
$backendProcess = $null
Push-Location $backendDirectory
try {
    & $backendPython -B manage.py migrate --noinput
    if ($LASTEXITCODE -ne 0) { throw 'Database migration failed.' }
    $backendProcess = Start-Process -FilePath $backendPython -ArgumentList @(
        '-B', '-u', 'manage.py', 'runserver', "127.0.0.1:$BackendPort", '--noreload'
    ) -WorkingDirectory $backendDirectory -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $logDirectory 'backend.log') `
        -RedirectStandardError (Join-Path $logDirectory 'backend-error.log')

    Set-Location -LiteralPath $frontendDirectory
    Write-Host "API: http://127.0.0.1:$BackendPort/api/"
    Write-Host "Web: http://localhost:$WebPort (Sign Up to create an account)"
    & $flutterCommand run -d $Device --web-port $WebPort "--dart-define=MAP_API_BASE_URL=http://127.0.0.1:$BackendPort/api/"
}
finally {
    Pop-Location
    if ($null -ne $backendProcess -and -not $backendProcess.HasExited) {
        Stop-Process -Id $backendProcess.Id -ErrorAction SilentlyContinue
    }
}
