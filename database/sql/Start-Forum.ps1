# Chay ForumHQT tren SQL Server Express cuc bo, dung tai khoan Windows hien tai.
[CmdletBinding()]
param(
    [ValidatePattern('^[A-Za-z0-9_]+$')][string]$Instance = 'SQLEXPRESS01',
    [switch]$GetDriver
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$settings = @{
    DB_CONNECTION = 'sqlsrv'; DB_HOST = "localhost\$Instance"; DB_PORT = '(null)'
    DB_DATABASE = 'ForumHQT'; DB_USERNAME = '(null)'; DB_PASSWORD = '(null)'; DB_URL = '(null)'
    DB_TRUST_SERVER_CERTIFICATE = 'yes'; SESSION_DRIVER = 'file'; SESSION_COOKIE = 'forumhqt_sql_session'
    CACHE_STORE = 'file'; QUEUE_CONNECTION = 'sync'; APP_DEBUG = 'false'
}
$original = @{}
$temp = $null
Push-Location $root
try {
    if (!(Test-Path 'vendor/autoload.php') -or !(Test-Path '.env')) {
        throw 'Can cai dat Laravel (composer install) va tao .env truoc.'
    }
    if (Test-Path 'bootstrap/cache/config.php') {
        throw 'Hay chay php artisan config:clear truoc khi doi ket noi.'
    }

    $php = Join-Path $env:LOCALAPPDATA 'php85\php.exe'
    if (Test-Path $php) {
        $settings['PHPRC'] = Split-Path $php
    } else {
        $php = (Get-Command php.exe -CommandType Application).Source
    }
    foreach ($key in $settings.Keys) {
        $original[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
        [Environment]::SetEnvironmentVariable($key, $settings[$key], 'Process')
    }

    $options = @()
    $build = & $php -r 'echo PHP_MAJOR_VERSION, PHP_MINOR_VERSION, chr(95), (int)PHP_ZTS, chr(95), PHP_INT_SIZE * 8;'
    if ($LASTEXITCODE -ne 0 -or $build -notmatch '^8[3456]_[01]_(32|64)$') {
        throw 'Kiem tra phien ban PHP CLI va php.ini. Du an can PHP 8.3 tro len.'
    }
    $version, $threadSafe, $bits = $build.Split('_')
    $ts = if ($threadSafe -eq '1') { 'ts' } else { 'nts' }
    $platform = if ($bits -eq '64') { 'x64' } else { 'x86' }
    if (!(Get-OdbcDriver -Name 'ODBC Driver * for SQL Server' -Platform "$bits-bit" |
            Where-Object { $_.Name -match 'Driver (17|18) ' })) {
        throw 'Can Microsoft ODBC Driver 18 for SQL Server. Cai driver tu https://learn.microsoft.com/sql/connect/odbc/download-odbc-driver-for-sql-server roi chay lai.'
    }

    if (!(& $php -m | Where-Object { $_ -eq 'pdo_sqlsrv' })) {
        if (!$GetDriver -or $build -notmatch '^8[456]_') {
            throw 'Thieu pdo_sqlsrv. Voi PHP 8.4 den 8.6, chay lai voi -GetDriver de tai ban Microsoft dung tam.'
        }
        $temp = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString()))
        $zip = Join-Path $temp.FullName 'driver.zip'
        Write-Host 'Dang tai Microsoft Drivers for PHP for SQL Server 5.14...'
        Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/microsoft/msphpsql/releases/download/v5.14.0/Windows_5.14.0RTW.zip' -OutFile $zip
        if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne '34183dc2d56a6d1d4059e2e150270801cab14fe51888bdce3162484ea56a0b9c') {
            throw 'Tep tai ve khong khop SHA256. Dung nap driver.'
        }
        Expand-Archive -LiteralPath $zip -DestinationPath $temp.FullName
        $dll = Join-Path $temp.FullName "Windows\php_pdo_sqlsrv_${version}_${ts}_$platform.dll"
        $options = @('-d', "extension=$dll")
        if (!(& $php @options -m | Where-Object { $_ -eq 'pdo_sqlsrv' })) {
            throw 'PHP khong nap duoc pdo_sqlsrv. Kiem tra phien ban PHP va ODBC.'
        }
    }
    Write-Host "ForumHQT | localhost\$Instance | Windows Authentication"
    & $php @options artisan forum:admin-demo
    if ($LASTEXITCODE -ne 0) { throw 'Kiem tra ten instance trong SSMS, quyen truy cap ForumHQT va tai khoan mau.' }
    Write-Host 'Dang nhap tai http://127.0.0.1:8000/login va mo http://127.0.0.1:8000/admin/categories'
    & $php @options -S 127.0.0.1:8000 -t public
} finally {
    foreach ($key in $original.Keys) {
        [Environment]::SetEnvironmentVariable($key, $original[$key], 'Process')
    }
    Pop-Location
    if ($temp) { Remove-Item -LiteralPath $temp.FullName -Recurse -Force }
}
