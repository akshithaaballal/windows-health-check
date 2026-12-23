# Windows Health Check

A PowerShell script that checks a Windows machine for common problems and saves a report.

## Features
- Disk and memory usage checks with configurable limits
- Service status checks
- Top processes by total CPU time and listening TCP ports
- Timestamped HTML and CSV reports
- Exit codes for automation: 0 = OK, 1 = warning, 2 = failure

## Usage
    .\system_maintenance.ps1
    .\system_maintenance.ps1 -DiskLimit 80 -MemoryLimit 90 -Services EventLog,Spooler

Reports are saved in the `reports` folder. Requires Windows with PowerShell 5.1 or later.

If script execution is blocked, run it once with:

    powershell -ExecutionPolicy Bypass -File .\system_maintenance.ps1
