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

    $rutasSoftware = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    $software = @(Get-ItemProperty -Path $rutasSoftware -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and $_.SystemComponent -ne 1 } |
        ForEach-Object {
            [pscustomobject]@{
                Nombre  = $_.DisplayName
                Version = $_.DisplayVersion
                Editor  = $_.Publisher
            }
        } |
        Sort-Object -Property Nombre)

    [pscustomobject]@{
        Equipo           = $cs.Name
        Fabricante       = $cs.Manufacturer
        Modelo           = $cs.Model
        NumeroSerie      = $bios.SerialNumber
        SistemaOperativo = $os.Caption
        RamGB            = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
        CPU              = $cpu.Name.Trim()
        UltimoArranque   = $os.LastBootUpTime.ToString('dd/MM/yyyy HH:mm')
        Discos           = $discos
        Red              = $red
        Software         = $software
    }
}

# ---------- Programa principal ----------

# 1. Preparar la carpeta de salida y el nombre de los archivos
$carpetaSalida = Join-Path -Path $PSScriptRoot -ChildPath 'salida'
if (-not (Test-Path -Path $carpetaSalida)) {
    New-Item -ItemType Directory -Path $carpetaSalida | Out-Null
}
$fecha = Get-Date -Format 'yyyy-MM-dd_HHmm'
$base  = Join-Path -Path $carpetaSalida -ChildPath "inventario_$fecha"

# 2. Recoger los datos
$equipo = Get-InventarioEquipo

# 3. JSON con todos los datos
$equipo | ConvertTo-Json -Depth 4 | Set-Content -Path "$base.json" -Encoding UTF8

# 4. CSV resumen (una fila por equipo)
$discoC = $equipo.Discos | Where-Object { $_.Unidad -eq 'C:' }

[pscustomobject]@{
    Equipo           = $equipo.Equipo
    Fabricante       = $equipo.Fabricante
    Modelo           = $equipo.Modelo
    NumeroSerie      = $equipo.NumeroSerie
    SistemaOperativo = $equipo.SistemaOperativo
    RamGB            = $equipo.RamGB
    CPU              = $equipo.CPU
    UltimoArranque   = $equipo.UltimoArranque
    DiscoC_LibreGB   = $discoC.LibreGB
    DiscoC_LibrePct  = $discoC.LibrePct
    IPv4             = ($equipo.Red.IPv4 | Where-Object { $_ }) -join ', '
    Programas        = $equipo.Software.Count
} | Export-Csv -Path "$base.csv" -NoTypeInformation -Delimiter ';' -Encoding UTF8

# 5. CSV de software (una fila por programa)
$equipo.Software |
    Select-Object @{ Name = 'Equipo'; Expression = { $equipo.Equipo } }, Nombre, Version, Editor |
    Export-Csv -Path "${base}_software.csv" -NoTypeInformation -Delimiter ';' -Encoding UTF8

Write-Host "Inventario de $($equipo.Equipo) guardado en: $carpetaSalida" -ForegroundColor Green