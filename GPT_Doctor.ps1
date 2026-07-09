param(
    [ValidateSet("Menu","Quick","Diagnostic","Full")]
    [string]$Mode = "Menu"
)

$ErrorActionPreference = "Continue"

function New-ReportDir {
    $root = Join-Path $env:USERPROFILE "Desktop\GPT_Doctor_Reports"
    if (-not (Test-Path $root)) { New-Item -ItemType Directory -Path $root | Out-Null }
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $dir = Join-Path $root $stamp
    New-Item -ItemType Directory -Path $dir | Out-Null
    return $dir
}

$ReportDir = New-ReportDir
$MainLog = Join-Path $ReportDir "GPT_Doctor_resumen.txt"

function Log {
    param([string]$Message)
    $line = "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $Message
    Write-Host $line
    $line | Out-File $MainLog -Append -Encoding UTF8
}

function Write-Section {
    param([string]$Title, [string]$Path)
    "`n=== $Title ===" | Out-File $Path -Append -Encoding UTF8
}

function Export-ProcessSnapshot {
    param([string]$Label)
    $out = Join-Path $ReportDir ("procesos_{0}.txt" -f $Label)
    "=== PROCESOS $Label ===" | Out-File $out -Encoding UTF8
    "Fecha: $(Get-Date)" | Out-File $out -Append
    Write-Section "Top RAM" $out
    Get-Process |
        Sort-Object WorkingSet64 -Descending |
        Select-Object -First 40 ProcessName, Id,
            @{Name="RAM_MB";Expression={[math]::Round($_.WorkingSet64/1MB,1)}},
            CPU, Path |
        Format-Table -AutoSize | Out-File $out -Append

    Write-Section "Top CPU acumulada" $out
    Get-Process |
        Where-Object { $_.CPU -ne $null } |
        Sort-Object CPU -Descending |
        Select-Object -First 40 ProcessName, Id,
            @{Name="RAM_MB";Expression={[math]::Round($_.WorkingSet64/1MB,1)}},
            CPU, Path |
        Format-Table -AutoSize | Out-File $out -Append

    Write-Section "Procesos dev/agentes/navegadores" $out
    Get-Process node,git,python,code,chrome,msedge,MsMpEng,SearchIndexer,explorer,WindowsTerminal -ErrorAction SilentlyContinue |
        Select-Object ProcessName, Id,
            @{Name="RAM_MB";Expression={[math]::Round($_.WorkingSet64/1MB,1)}},
            CPU, Path |
        Sort-Object ProcessName, Id |
        Format-Table -AutoSize | Out-File $out -Append
    Log "Snapshot de procesos guardado: $out"
}

function Export-SystemSnapshot {
    $out = Join-Path $ReportDir "sistema_disco_defender_eventos.txt"
    "=== SISTEMA / DISCO / DEFENDER / EVENTOS ===" | Out-File $out -Encoding UTF8
    "Fecha: $(Get-Date)" | Out-File $out -Append

    Write-Section "Sistema" $out
    Get-CimInstance Win32_OperatingSystem |
        Select-Object Caption, Version, BuildNumber, LastBootUpTime,
            @{Name="RAM_Total_GB";Expression={[math]::Round($_.TotalVisibleMemorySize/1MB,2)}},
            @{Name="RAM_Libre_GB";Expression={[math]::Round($_.FreePhysicalMemory/1MB,2)}} |
        Format-List | Out-File $out -Append

    Write-Section "CPU" $out
    Get-CimInstance Win32_Processor |
        Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed |
        Format-List | Out-File $out -Append

    Write-Section "Discos logicos" $out
    Get-CimInstance Win32_LogicalDisk |
        Select-Object DeviceID, DriveType,
            @{Name="Size_GB";Expression={[math]::Round($_.Size/1GB,2)}},
            @{Name="Free_GB";Expression={[math]::Round($_.FreeSpace/1GB,2)}} |
        Format-Table -AutoSize | Out-File $out -Append

    Write-Section "Discos fisicos" $out
    Get-PhysicalDisk -ErrorAction SilentlyContinue |
        Select-Object FriendlyName, MediaType, HealthStatus, OperationalStatus,
            @{Name="Size_GB";Expression={[math]::Round($_.Size/1GB,1)}} |
        Format-Table -AutoSize | Out-File $out -Append

    Get-CimInstance Win32_DiskDrive |
        Select-Object Model, Status, InterfaceType, MediaType,
            @{Name="Size_GB";Expression={[math]::Round($_.Size/1GB,1)}} |
        Format-Table -AutoSize | Out-File $out -Append

    Write-Section "Defender" $out
    Get-Process MsMpEng -ErrorAction SilentlyContinue |
        Select-Object ProcessName, Id,
            @{Name="RAM_MB";Expression={[math]::Round($_.WorkingSet64/1MB,1)}},
            CPU, Path |
        Format-Table -AutoSize | Out-File $out -Append

    Get-MpComputerStatus -ErrorAction SilentlyContinue |
        Select-Object AMServiceEnabled, AntivirusEnabled, RealTimeProtectionEnabled,
            FullScanAge, QuickScanAge, AntivirusSignatureLastUpdated |
        Format-List | Out-File $out -Append

    Write-Section "Inicio de Windows" $out
    Get-CimInstance Win32_StartupCommand |
        Select-Object Name, Command, Location, User |
        Format-Table -AutoSize | Out-File $out -Append

    Write-Section "Eventos recientes de disco/NTFS/controlador" $out
    Get-WinEvent -LogName System -MaxEvents 300 -ErrorAction SilentlyContinue |
        Where-Object {
            $_.ProviderName -match "disk|ntfs|storahci|stornvme|iaStor|volmgr|WHEA|Kernel-Power"
        } |
        Select-Object TimeCreated, LevelDisplayName, ProviderName, Id, Message |
        Format-List | Out-File $out -Append

    Log "Snapshot de sistema guardado: $out"
}

function Export-CpuHotspots {
    param([int]$Samples = 12, [int]$Interval = 5)
    $out = Join-Path $ReportDir "cpu_hotspots.txt"
    $logical = (Get-CimInstance Win32_Processor | Measure-Object NumberOfLogicalProcessors -Sum).Sum
    "=== CPU HOTSPOTS ===" | Out-File $out -Encoding UTF8
    "Fecha: $(Get-Date)" | Out-File $out -Append
    "Muestras: $Samples" | Out-File $out -Append
    "Intervalo: $Interval segundos" | Out-File $out -Append
    "Procesadores logicos: $logical" | Out-File $out -Append

    1..$Samples | ForEach-Object {
        "`n=== MUESTRA $_ ===" | Tee-Object -FilePath $out -Append
        $before = @{}
        Get-Process | Where-Object { $_.CPU -ne $null } | ForEach-Object {
            $before[[int]$_.Id] = $_.CPU
        }

        Start-Sleep -Seconds $Interval

        Get-Process | Where-Object { $_.CPU -ne $null } | ForEach-Object {
            $pidInt = [int]$_.Id
            if ($before.ContainsKey($pidInt)) {
                $delta = $_.CPU - $before[$pidInt]
                if ($delta -gt 0.10) {
                    [pscustomobject]@{
                        Process = $_.ProcessName
                        Id = $_.Id
                        CPU_1Core_Pct = [math]::Round(($delta / $Interval) * 100, 1)
                        CPU_Total_Pct = [math]::Round(($delta / $Interval / $logical) * 100, 1)
                        RAM_MB = [math]::Round($_.WorkingSet64 / 1MB, 1)
                        Path = $_.Path
                    }
                }
            }
        } |
        Sort-Object CPU_1Core_Pct -Descending |
        Select-Object -First 15 |
        Format-Table -AutoSize |
        Tee-Object -FilePath $out -Append
    }
    Log "Hotspots CPU guardados: $out"
}

function Export-DiskHotspots {
    param([int]$Samples = 12, [int]$Interval = 3)
    $out = Join-Path $ReportDir "disk_hotspots.txt"
    "=== DISK HOTSPOTS ===" | Out-File $out -Encoding UTF8
    "Fecha: $(Get-Date)" | Out-File $out -Append
    "Muestras: $Samples" | Out-File $out -Append
    "Intervalo: $Interval segundos" | Out-File $out -Append

    1..$Samples | ForEach-Object {
        "`n=== MUESTRA $_ ===" | Tee-Object -FilePath $out -Append

        "---- Disco logico ----" | Tee-Object -FilePath $out -Append
        Get-CimInstance Win32_PerfFormattedData_PerfDisk_LogicalDisk -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq "C:" -or $_.Name -eq "_Total" } |
            Select-Object Name,
                PercentDiskTime,
                AvgDiskQueueLength,
                DiskReadsPersec,
                DiskWritesPersec,
                @{Name="Read_MB_s";Expression={[math]::Round($_.DiskReadBytesPersec/1MB,2)}},
                @{Name="Write_MB_s";Expression={[math]::Round($_.DiskWriteBytesPersec/1MB,2)}} |
            Format-Table -AutoSize |
            Tee-Object -FilePath $out -Append

        "---- Procesos con I/O > 1 MB/s ----" | Tee-Object -FilePath $out -Append
        Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch "^Idle$|^_Total$" -and $_.IODataBytesPersec -gt 1048576 } |
            Sort-Object IODataBytesPersec -Descending |
            Select-Object -First 15 Name, IDProcess,
                @{Name="IO_MB_s";Expression={[math]::Round($_.IODataBytesPersec/1MB,2)}},
                @{Name="Read_MB_s";Expression={[math]::Round($_.IOReadBytesPersec/1MB,2)}},
                @{Name="Write_MB_s";Expression={[math]::Round($_.IOWriteBytesPersec/1MB,2)}},
                PercentProcessorTime |
            Format-Table -AutoSize |
            Tee-Object -FilePath $out -Append

        Start-Sleep -Seconds $Interval
    }
    Log "Hotspots de disco guardados: $out"
}

function Stop-TargetProcesses {
    param(
        [string[]]$Names,
        [string]$Reason
    )
    foreach ($name in $Names) {
        $procs = Get-Process $name -ErrorAction SilentlyContinue
        if ($procs) {
            foreach ($p in $procs) {
                try {
                    Log "Cerrando $($p.ProcessName) PID=$($p.Id) RAM=$([math]::Round($p.WorkingSet64/1MB,1)) MB. Motivo: $Reason"
                    Stop-Process -Id $p.Id -Force -ErrorAction Stop
                } catch {
                    Log "No se pudo cerrar $name PID=$($p.Id): $($_.Exception.Message)"
                }
            }
        } else {
            Log "No encontrado: $name"
        }
    }
}

function Restart-Explorer {
    try {
        Log "Reiniciando Explorer..."
        Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
        Start-Process explorer.exe
        Log "Explorer reiniciado."
    } catch {
        Log "No se pudo reiniciar Explorer: $($_.Exception.Message)"
    }
}

function Stop-WslIfRunning {
    $svc = Get-Service WSLService -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -eq "Running") {
        try {
            Log "Deteniendo WSLService en esta sesion..."
            Stop-Service WSLService -ErrorAction Stop
            Log "WSLService detenido. No se cambio el tipo de inicio."
        } catch {
            Log "No se pudo detener WSLService sin permisos de administrador: $($_.Exception.Message)"
        }
    } elseif ($svc) {
        Log "WSLService existe pero no esta corriendo."
    } else {
        Log "WSLService no encontrado."
    }
}

function Quick-Relief {
    Log "=== GPT Doctor: alivio rapido ==="
    Log "Carpeta de reportes: $ReportDir"
    Export-ProcessSnapshot "antes"
    Stop-TargetProcesses -Names @("node","git") -Reason "residuos frecuentes de agentes/dev"
    Stop-TargetProcesses -Names @("msedge") -Reason "Edge en segundo plano/autolaunch"
    Stop-WslIfRunning
    Restart-Explorer
    Export-ProcessSnapshot "despues"
    Log "Alivio rapido terminado."
    Log "No se borro nada. No se desactivo Defender. No se cambiaron servicios de inicio."
}

function Diagnostic-Only {
    Log "=== GPT Doctor: diagnostico ==="
    Log "Carpeta de reportes: $ReportDir"
    Export-SystemSnapshot
    Export-ProcessSnapshot "diagnostico"
    Export-CpuHotspots -Samples 12 -Interval 5
    Export-DiskHotspots -Samples 12 -Interval 3
    Log "Diagnostico terminado."
}

function Full-Run {
    Log "=== GPT Doctor: full run ==="
    Log "Carpeta de reportes: $ReportDir"
    Export-SystemSnapshot
    Export-ProcessSnapshot "antes"
    Export-CpuHotspots -Samples 12 -Interval 5
    Export-DiskHotspots -Samples 12 -Interval 3
    Stop-TargetProcesses -Names @("node","git") -Reason "residuos frecuentes de agentes/dev"
    Stop-TargetProcesses -Names @("msedge") -Reason "Edge en segundo plano/autolaunch"
    Stop-WslIfRunning
    Restart-Explorer
    Export-ProcessSnapshot "despues"
    Log "Full run terminado."
}

function Show-Menu {
    Clear-Host
    Write-Host "======================================"
    Write-Host " GPT Doctor"
    Write-Host "======================================"
    Write-Host ""
    Write-Host "No borra archivos."
    Write-Host "No desactiva Defender."
    Write-Host "No cambia configuraciones permanentes salvo reiniciar Explorer y cerrar procesos elegidos."
    Write-Host ""
    Write-Host "Reportes: Desktop\GPT_Doctor_Reports"
    Write-Host ""
    Write-Host "1) Alivio rapido recomendado"
    Write-Host "   Cierra node, git, msedge; intenta detener WSLService en esta sesion; reinicia Explorer; guarda snapshot."
    Write-Host ""
    Write-Host "2) Solo diagnostico"
    Write-Host "   No cierra nada. Mide procesos, CPU, disco, Defender, inicio y eventos."
    Write-Host ""
    Write-Host "3) Diagnostico + alivio"
    Write-Host "   Mide primero y luego aplica alivio rapido."
    Write-Host ""
    Write-Host "4) Cerrar Chrome tambien + reiniciar Explorer"
    Write-Host "   Usar solo si no necesitas mantener pestañas abiertas."
    Write-Host ""
    Write-Host "0) Salir"
    Write-Host ""
    $choice = Read-Host "Elegir opcion"

    switch ($choice) {
        "1" { Quick-Relief }
        "2" { Diagnostic-Only }
        "3" { Full-Run }
        "4" {
            Log "=== GPT Doctor: cerrar Chrome + Explorer ==="
            Log "Carpeta de reportes: $ReportDir"
            Export-ProcessSnapshot "antes"
            Stop-TargetProcesses -Names @("chrome","msedge","node","git") -Reason "alivio fuerte manual"
            Restart-Explorer
            Export-ProcessSnapshot "despues"
            Log "Cierre fuerte terminado."
        }
        "0" { Log "Salida sin cambios."; return }
        default { Log "Opcion no reconocida. Salida sin cambios." }
    }
}

try {
    switch ($Mode) {
        "Quick" { Quick-Relief }
        "Diagnostic" { Diagnostic-Only }
        "Full" { Full-Run }
        default { Show-Menu }
    }
} finally {
    Log "Reportes en: $ReportDir"
    Write-Host ""
    Write-Host "Listo. Reportes en:"
    Write-Host $ReportDir
    Write-Host ""
}
