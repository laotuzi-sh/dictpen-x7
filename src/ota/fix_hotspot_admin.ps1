$ErrorActionPreference = 'Continue'
$dir = '<HOME>\WorkBuddy\2026-11-13-20-44-09\dictpen_analysis'
$out = Join-Path $dir 'hotspot_admin.txt'
$lines = @()

$lines += 'START=' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$lines += 'IS_ADMIN=' + $isAdmin
if (-not $isAdmin) {
    $lines += 'ABORT: not elevated'
    $lines -join "`r`n" | Set-Content -Path $out -Encoding utf8
    exit 1
}

[Windows.Networking.Connectivity.NetworkInformation, Windows.Networking.Connectivity, ContentType = WindowsRuntime] | Out-Null
[Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager, Windows.Networking.NetworkOperators, ContentType = WindowsRuntime] | Out-Null

$lines += '===== step1: stop tethering ====='
try {
    $profile0 = [Windows.Networking.Connectivity.NetworkInformation]::GetInternetConnectionProfile()
    $mgr0 = [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager]::CreateFromConnectionProfile($profile0)
    $null = $mgr0.StopTetheringAsync()
    $lines += '  stop requested, state=' + $mgr0.TetheringOperationalState
}
catch {
    $lines += '  stop error: ' + $_.Exception.Message
}
Start-Sleep -Seconds 8

$lines += '===== step2: narrow channel width ====='
foreach ($kw in @('ChannelWidth52', 'ChannelWidth24')) {
    try {
        Set-NetAdapterAdvancedProperty -Name 'WLAN' -RegistryKeyword $kw -RegistryValue 0 -NoRestart -ErrorAction Stop
        $lines += '  ' + $kw + ' -> 20MHz OK'
    }
    catch {
        $lines += '  ' + $kw + ' ERROR: ' + $_.Exception.Message
    }
}

$lines += '===== step3: cycle WLAN adapter ====='
try {
    Disable-NetAdapter -Name 'WLAN' -Confirm:$false -ErrorAction Stop
    $lines += '  Disable-NetAdapter OK'
}
catch {
    $lines += '  Disable-NetAdapter ERROR: ' + $_.Exception.Message
}
Start-Sleep -Seconds 6
try {
    Enable-NetAdapter -Name 'WLAN' -Confirm:$false -ErrorAction Stop
    $lines += '  Enable-NetAdapter OK'
}
catch {
    $lines += '  Enable-NetAdapter ERROR: ' + $_.Exception.Message
}
Start-Sleep -Seconds 10

$lines += '===== step4: wait for uplink ====='
$profile = $null
for ($i = 0; $i -lt 20; $i++) {
    $profile = [Windows.Networking.Connectivity.NetworkInformation]::GetInternetConnectionProfile()
    if ($null -ne $profile) { break }
    Start-Sleep -Seconds 5
}
if ($null -eq $profile) {
    $lines += '  uplink=None'
    $lines -join "`r`n" | Set-Content -Path $out -Encoding utf8
    exit 1
}
$lines += '  uplink=' + $profile.ProfileName

$lines += '===== step5: start hotspot ====='
try {
    [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager]::DisableNoConnectionsTimeout()
    $lines += '  timeout disabled'
}
catch {
    $lines += '  timeout disable error: ' + $_.Exception.Message
}
$mgr = [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager]::CreateFromConnectionProfile($profile)
$lines += '  state_before=' + $mgr.TetheringOperationalState
if ($mgr.TetheringOperationalState -ne 'On') {
    try {
        $null = $mgr.StartTetheringAsync()
        $lines += '  start called'
    }
    catch {
        $lines += '  start error: ' + $_.Exception.Message
    }
}
Start-Sleep -Seconds 15
$lines += '  state_final=' + $mgr.TetheringOperationalState
$lines += '  clients=' + $mgr.ClientCount
$cfg = $mgr.GetCurrentAccessPointConfiguration()
$lines += '  ap=' + $cfg.Ssid + '/' + $cfg.Passphrase + '/' + $cfg.Band + '/' + $cfg.AuthenticationKind

$lines += '===== step6: link info ====='
foreach ($a in (Get-NetAdapter | Sort-Object Name)) {
    $lines += '  ' + $a.Name + ' | ' + $a.InterfaceDescription + ' | ' + $a.Status + ' | ' + $a.LinkSpeed
}
foreach ($ip in (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -like '192.168.137.*' })) {
    $lines += '  ip ' + $ip.IPAddress + '/' + $ip.PrefixLength + ' on ' + $ip.InterfaceAlias
}

$lines += 'END=' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
$lines -join "`r`n" | Set-Content -Path $out -Encoding utf8
