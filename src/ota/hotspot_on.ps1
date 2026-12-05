$ErrorActionPreference = 'Continue'
$out = '<HOME>\WorkBuddy\2026-11-13-20-44-09\dictpen_analysis\hotspot_now.txt'
$lines = @()

[Windows.Networking.Connectivity.NetworkInformation, Windows.Networking.Connectivity, ContentType = WindowsRuntime] | Out-Null
[Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager, Windows.Networking.NetworkOperators, ContentType = WindowsRuntime] | Out-Null

try {
    [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager]::DisableNoConnectionsTimeout()
    $lines += 'TIMEOUT_DISABLED=True'
}
catch {
    $lines += 'TIMEOUT_DISABLED_ERROR=' + $_.Exception.Message
}

$profile = [Windows.Networking.Connectivity.NetworkInformation]::GetInternetConnectionProfile()
if ($null -eq $profile) {
    $lines += 'PROFILE=None'
}
else {
    $lines += 'PROFILE=' + $profile.ProfileName
    $mgr = [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager]::CreateFromConnectionProfile($profile)
    $lines += 'STATE_BEFORE=' + $mgr.TetheringOperationalState
    if ($mgr.TetheringOperationalState -ne 'On') {
        try {
            $op = $mgr.StartTetheringAsync()
            $lines += 'START_CALLED=True'
        }
        catch {
            $lines += 'START_ERROR=' + $_.Exception.Message
        }
    }
    Start-Sleep -Seconds 5
    $lines += 'STATE_AFTER=' + $mgr.TetheringOperationalState
    $lines += 'CLIENTS=' + $mgr.ClientCount
    try {
        $cfg = $mgr.GetCurrentAccessPointConfiguration()
        $lines += 'SSID=' + $cfg.Ssid
        $lines += 'PASS=' + $cfg.Passphrase
    }
    catch {
        $lines += 'CFG_ERROR=' + $_.Exception.Message
    }
}

$lines | Set-Content -Path $out -Encoding utf8
