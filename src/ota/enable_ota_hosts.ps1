$ErrorActionPreference = 'Stop'
$hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$workDir = '<HOME>\WorkBuddy\2026-11-13-20-44-09\dictpen_analysis'
$backupPath = Join-Path $workDir 'hosts_backup_before_dictpen_ota.txt'
$statusPath = Join-Path $workDir 'enable_ota_hosts_result.txt'
$entry = '192.168.137.1 iotapi.abupdate.com'

New-Item -ItemType Directory -Force -Path $workDir | Out-Null
if (-not (Test-Path -LiteralPath $backupPath)) {
    Copy-Item -LiteralPath $hostsPath -Destination $backupPath -Force
}

$content = [System.IO.File]::ReadAllText($hostsPath)
if ($content -match '(?m)^\s*192\.168\.137\.1\s+iotapi\.abupdate\.com\s*$') {
    $state = 'already_present'
}
elseif ($content -match 'iotapi\.abupdate\.com') {
    throw 'hosts already contains another iotapi.abupdate.com entry; refusing to modify it automatically.'
}
else {
    if (-not $content.EndsWith("`n")) {
        [System.IO.File]::AppendAllText($hostsPath, "`r`n", [System.Text.UTF8Encoding]::new($false))
    }
    [System.IO.File]::AppendAllText($hostsPath, "$entry`r`n", [System.Text.UTF8Encoding]::new($false))
    $state = 'appended'
}

Clear-DnsClientCache
$result = @(
    "STATE=$state",
    "HOSTS=$hostsPath",
    "BACKUP=$backupPath",
    "ENTRY=$entry",
    "DNS_CACHE=CLEARED"
)
[System.IO.File]::WriteAllText($statusPath, ($result -join "`r`n") + "`r`n", [System.Text.UTF8Encoding]::new($false))
Write-Output ($result -join "`n")
