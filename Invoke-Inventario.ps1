function Get-InventarioEquipo {
    $cs   = Get-CimInstance -ClassName Win32_ComputerSystem
    $os   = Get-CimInstance -ClassName Win32_OperatingSystem
    $bios = Get-CimInstance -ClassName Win32_BIOS
    $cpu  = Get-CimInstance -ClassName Win32_Processor

    $discos = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' | ForEach-Object {
        [pscustomobject]@{
            Unidad   = $_.DeviceID
            TotalGB  = [math]::Round($_.Size / 1GB, 1)
            LibreGB  = [math]::Round($_.FreeSpace / 1GB, 1)
            LibrePct = [math]::Round($_.FreeSpace / $_.Size * 100, 1)
        }
    })

    [pscustomobject]@{
        Equipo           = $cs.Name
        Fabricante       = $cs.Manufacturer
        Modelo           = $cs.Model
        NumeroSerie      = $bios.SerialNumber
        SistemaOperativo = $os.Caption
        RamGB            = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
        CPU              = $cpu.Name
        UltimoArranque   = $os.LastBootUpTime
        Discos           = $discos
    }
}

Get-InventarioEquipo