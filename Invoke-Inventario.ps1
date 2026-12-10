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

    $red = @(Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=True' | ForEach-Object {
        [pscustomobject]@{
            Adaptador = $_.Description
            IPv4      = ($_.IPAddress | Where-Object { $_ -notlike '*:*' }) -join ', '
            MAC       = $_.MACAddress
            Puerta    = $_.DefaultIPGateway -join ', '
            DHCP      = $_.DHCPEnabled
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
        Red              = $red
    }
}

Get-InventarioEquipo