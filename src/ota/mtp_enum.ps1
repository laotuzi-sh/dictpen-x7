$ErrorActionPreference = 'Continue'
$dir = '<HOME>\WorkBuddy\2026-11-13-20-44-09\dictpen_analysis'
$out = Join-Path $dir 'mtp_enum.txt'
$lines = New-Object System.Collections.Generic.List[string]

function Walk($folder, $indent, $depth) {
    if ($depth -gt 4) { return }
    try {
        foreach ($item in $folder.Items()) {
            $lines.Add(($indent + $item.Name)) | Out-Null
            try {
                $sub = $item.GetFolder
                if ($null -ne $sub) {
                    Walk $sub ($indent + '  ') ($depth + 1)
                }
            }
            catch {}
        }
    }
    catch {
        $lines.Add(($indent + 'ERR: ' + $_.Exception.Message)) | Out-Null
    }
}

try {
    $lines.Add('creating shell com') | Out-Null
    $shell = New-Object -ComObject Shell.Application
    $lines.Add('shell com ok') | Out-Null

    $lines.Add('===== ssfDRIVES (17) =====') | Out-Null
    try {
        $drives = $shell.Namespace(17)
        foreach ($item in $drives.Items()) { $lines.Add('  ' + $item.Name) | Out-Null }
    }
    catch { $lines.Add('  ERR: ' + $_.Exception.Message) | Out-Null }

    $lines.Add('===== ssfDEVICEMFCONTENTS? portable 0x11 =====') | Out-Null
    try {
        $pd = $shell.Namespace(0x11)
        foreach ($item in $pd.Items()) {
            $lines.Add('  DEVICE: ' + $item.Name) | Out-Null
            try {
                $fld = $item.GetFolder
                if ($fld) { Walk $fld '    ' 1 }
            }
            catch { $lines.Add('    ERR: ' + $_.Exception.Message) | Out-Null }
        }
    }
    catch { $lines.Add('  ERR: ' + $_.Exception.Message) | Out-Null }
}
catch {
    $lines.Add('FATAL: ' + $_.Exception.Message) | Out-Null
}
finally {
    $lines -join "`r`n" | Set-Content -Path $out -Encoding utf8
}
