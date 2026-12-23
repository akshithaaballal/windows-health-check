<#
.SYNOPSIS
  Windows health check with OK / WARN / FAIL results and an HTML + CSV report.
.EXAMPLE
  .\system_maintenance.ps1 -DiskLimit 80 -MemoryLimit 90
#>
[CmdletBinding()]
param(
    [ValidateRange(1,100)][int]$DiskLimit = 85,     # percent used
    [ValidateRange(1,100)][int]$MemoryLimit = 85,   # percent used
    [string[]]$Services = @('EventLog','Dnscache','LanmanWorkstation'),
    [string]$ReportDir = (Join-Path $PSScriptRoot 'reports')
)

$ErrorActionPreference = 'Stop'
$results = New-Object System.Collections.Generic.List[object]

function Add-Result($Check, $Status, $Detail) {
    $results.Add([pscustomobject]@{ Check = $Check; Status = $Status; Detail = $Detail })
}

# Runs one check; an error is recorded instead of stopping the script
function Invoke-Check($CheckName, [scriptblock]$Body) {
    try { & $Body } catch { Add-Result $CheckName 'FAIL' "Check failed: $($_.Exception.Message)" }
}

Invoke-Check 'System' {
    $os = Get-CimInstance Win32_OperatingSystem
    $up = (Get-Date) - $os.LastBootUpTime
    Add-Result 'System' 'OK' "$($os.Caption) $($os.Version), up $($up.Days)d $($up.Hours)h"
}

Invoke-Check 'Disk' {
    foreach ($d in Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3') {
        if (-not $d.Size) { continue }
        $used = [math]::Round(100 * ($d.Size - $d.FreeSpace) / $d.Size, 1)
        $status = if ($used -ge $DiskLimit) { 'WARN' } else { 'OK' }
        Add-Result "Disk $($d.DeviceID)" $status ("{0}% used, {1:N1} GB free" -f $used, ($d.FreeSpace / 1GB))
    }
}

Invoke-Check 'Memory' {
    $os = Get-CimInstance Win32_OperatingSystem
    $used = [math]::Round(100 * (1 - $os.FreePhysicalMemory / $os.TotalVisibleMemorySize), 1)
    $status = if ($used -ge $MemoryLimit) { 'WARN' } else { 'OK' }
    # WMI reports KB, so KB / 1MB gives GB
    Add-Result 'Memory' $status ("{0}% used of {1:N1} GB" -f $used, ($os.TotalVisibleMemorySize / 1MB))
}

foreach ($svc in $Services) {
    Invoke-Check "Service $svc" {
        $s = Get-Service -Name $svc
        $status = if ($s.Status -eq 'Running') { 'OK' } else { 'FAIL' }
        Add-Result "Service $svc" $status "$($s.Status)"
    }
}

Invoke-Check 'Top processes' {
    Get-Process | Sort-Object CPU -Descending | Select-Object -First 5 | ForEach-Object {
        Add-Result 'Top CPU time' 'INFO' ("{0} (PID {1}): {2:N0}s total" -f $_.ProcessName, $_.Id, $_.CPU)
    }
}

Invoke-Check 'Listening ports' {
    $ports = Get-NetTCPConnection -State Listen | Select-Object -ExpandProperty LocalPort | Sort-Object -Unique
    Add-Result 'Listening TCP ports' 'INFO' ($ports -join ', ')
}

$results | Format-Table -AutoSize -Wrap

New-Item -ItemType Directory -Path $ReportDir -Force | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$base = Join-Path $ReportDir "health-$stamp"
$results | Export-Csv "$base.csv" -NoTypeInformation
$style = '<style>body{font-family:Segoe UI,sans-serif}table{border-collapse:collapse}td,th{border:1px solid #ccc;padding:6px 10px}</style>'
$results | ConvertTo-Html -Head $style -PreContent "<h1>Health report: $env:COMPUTERNAME</h1><p>$(Get-Date)</p>" |
    Set-Content "$base.html"
Write-Host "Reports saved to $base.html and .csv"

# Exit code lets Task Scheduler or CI detect problems: 0 OK, 1 WARN, 2 FAIL
if ($results.Status -contains 'FAIL') { exit 2 }
if ($results.Status -contains 'WARN') { exit 1 }
exit 0
