[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'Stop'
$os = Get-WmiObject Win32_OperatingSystem
$cpu = Get-WmiObject Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'"
$frequency = Get-WmiObject Win32_PerfFormattedData_Counters_ProcessorInformation -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^\d+,\d+$' -and $_.ProcessorFrequency -gt 0 } |
    Measure-Object -Property ProcessorFrequency -Average
$nominal = Get-WmiObject Win32_Processor -ErrorAction SilentlyContinue |
    Where-Object { $_.MaxClockSpeed -gt 0 } |
    Measure-Object -Property MaxClockSpeed -Average
$network = @(Get-WmiObject Win32_PerfFormattedData_Tcpip_NetworkInterface |
    Where-Object { $_.CurrentBandwidth -gt 0 -and $_.Name -notmatch 'Loopback' } |
    ForEach-Object {
        @{
            name = $_.Name
            rx = [double]$_.BytesReceivedPersec
            tx = [double]$_.BytesSentPersec
            capacity = [double]$_.CurrentBandwidth / 8
        }
    })
$disks = @([IO.DriveInfo]::GetDrives() |
    Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } |
    ForEach-Object {
        @{name = $_.Name; total = $_.TotalSize; used = $_.TotalSize - $_.TotalFreeSpace}
    })
$totalMemory = [long]$os.TotalVisibleMemorySize * 1024
$usedMemory = $totalMemory - [long]$os.FreePhysicalMemory * 1024
@{
    cpu = @{
        percent = [double]$cpu.PercentProcessorTime
        current_mhz = $frequency.Average
        reference_mhz = $nominal.Average
    }
    memory = @{ used = $usedMemory; total = $totalMemory }
    network = $network
    disks = $disks
} | ConvertTo-Json -Compress -Depth 4
