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
        DiasEncendido    = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalDays, 1)
        Discos           = $discos
        Red              = $red
        Software         = $software
    }
}

function Get-AlertasEquipo {
    param(
        $Equipo,
        $Umbrales
    )

    $alertas = @()

    # Regla 1: espacio libre en disco
    foreach ($disco in $Equipo.Discos) {
        if ($disco.TotalGB -lt $Umbrales.IgnorarDiscosMenoresDeGB) {
            continue
        }

        $texto = "Disco $($disco.Unidad) con $($disco.LibrePct)% libre ($($disco.LibreGB) GB)"

        if ($disco.LibrePct -lt $Umbrales.DiscoCriticoPct) {
            $alertas += [pscustomobject]@{ Nivel = 'Critico'; Mensaje = $texto }
        }
        elseif ($disco.LibrePct -lt $Umbrales.DiscoAvisoPct) {
            $alertas += [pscustomobject]@{ Nivel = 'Aviso'; Mensaje = $texto }
        }
    }

    # Regla 2: memoria RAM
    if ($Equipo.RamGB -lt $Umbrales.RamMinimaGB) {
        $alertas += [pscustomobject]@{
            Nivel   = 'Aviso'
            Mensaje = "Solo tiene $($Equipo.RamGB) GB de RAM (minimo recomendado: $($Umbrales.RamMinimaGB) GB)"
        }
    }

    # Regla 3: dias sin reiniciar
    if ($Equipo.DiasEncendido -gt $Umbrales.DiasSinReiniciar) {
        $alertas += [pscustomobject]@{
            Nivel   = 'Aviso'
            Mensaje = "Lleva $([math]::Floor($Equipo.DiasEncendido)) dias sin reiniciar"
        }
    }

    # Regla 4: sistema operativo sin soporte
    foreach ($sistema in $Umbrales.SistemasSinSoporte) {
        if ($Equipo.SistemaOperativo -like "*$sistema*") {
            $alertas += [pscustomobject]@{
                Nivel   = 'Critico'
                Mensaje = "$($Equipo.SistemaOperativo) ya no recibe actualizaciones de seguridad"
            }
        }
    }

    $alertas
}

# ---------- Programa principal ----------

# 1. Preparar la carpeta de salida y el nombre de los archivos
$carpetaSalida = Join-Path -Path $PSScriptRoot -ChildPath 'salida'
if (-not (Test-Path -Path $carpetaSalida)) {
    New-Item -ItemType Directory -Path $carpetaSalida | Out-Null
}
$fecha = Get-Date -Format 'yyyy-MM-dd_HHmm'
$base  = Join-Path -Path $carpetaSalida -ChildPath "inventario_$fecha"

# 2. Cargar los umbrales de las alertas
$umbrales = Import-PowerShellDataFile -Path (Join-Path -Path $PSScriptRoot -ChildPath 'config\umbrales.psd1')

# 3. Recoger los datos y calcular las alertas
$equipo  = Get-InventarioEquipo
$alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)
$equipo | Add-Member -NotePropertyName Alertas -NotePropertyValue $alertas

# 4. JSON con todos los datos
$equipo | ConvertTo-Json -Depth 4 | Set-Content -Path "$base.json" -Encoding UTF8

# 5. CSV resumen (una fila por equipo)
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
    DiasEncendido    = $equipo.DiasEncendido
    DiscoC_LibreGB   = $discoC.LibreGB
    DiscoC_LibrePct  = $discoC.LibrePct
    IPv4             = ($equipo.Red.IPv4 | Where-Object { $_ }) -join ', '
    Programas        = $equipo.Software.Count
    AlertasCriticas  = @($alertas | Where-Object { $_.Nivel -eq 'Critico' }).Count
    Avisos           = @($alertas | Where-Object { $_.Nivel -eq 'Aviso' }).Count
} | Export-Csv -Path "$base.csv" -NoTypeInformation -Delimiter ';' -Encoding UTF8

# 6. CSV de software (una fila por programa)
$equipo.Software |
    Select-Object @{ Name = 'Equipo'; Expression = { $equipo.Equipo } }, Nombre, Version, Editor |
    Export-Csv -Path "${base}_software.csv" -NoTypeInformation -Delimiter ';' -Encoding UTF8

# 7. Mostrar el resultado en pantalla
Write-Host ''
Write-Host "Equipo: $($equipo.Equipo)" -ForegroundColor Cyan

if ($alertas.Count -eq 0) {
    Write-Host '  Sin alertas' -ForegroundColor Green
}
else {
    foreach ($alerta in $alertas) {
        if ($alerta.Nivel -eq 'Critico') {
            Write-Host "  [CRITICO] $($alerta.Mensaje)" -ForegroundColor Red
        }
        else {
            Write-Host "  [AVISO]   $($alerta.Mensaje)" -ForegroundColor Yellow
        }
    }
}

Write-Host ''
Write-Host "Archivos guardados en: $carpetaSalida" -ForegroundColor Green