$ErrorActionPreference = 'Continue'
$dir = '<HOME>\WorkBuddy\2026-11-13-20-44-09\dictpen_analysis'
$out = Join-Path $dir 'usb_state.txt'
$lines = @()

$lines += 'TIME=' + (Get-Date).ToString('HH:mm:ss')
$lines += '===== USB / Android / Rockchip devices ====='
$pat = 'Android|ADB|Rockchip|RK3|MTP|Youdao|DictionaryPen|USB'
foreach ($d in (Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object {
            $_.FriendlyName -match $pat -or $_.InstanceId -match 'VID_2207|VID_18D1|VID_2D01'
        })) {
    $lines += ('  [' + $d.Status + '] ' + $d.Class + ' | ' + $d.FriendlyName + ' | ' + $d.InstanceId)
}

$lines += ''
$lines += '===== all USB VID/PID present ====='
foreach ($d in (Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -like 'USB\VID_*' })) {
    if ($d.InstanceId -match 'USB\\VID_([0-9A-F]{4})&PID_([0-9A-F]{4})') {
        $lines += ('  ' + $matches[1] + ':' + $matches[2] + ' | ' + $d.Status + ' | ' + $d.FriendlyName)
    }
}

$lines -join "`r`n" | Set-Content -Path $out -Encoding utf8
