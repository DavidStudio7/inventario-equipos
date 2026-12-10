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
            Mensaje = "Solo tiene $($Equipo.RamGB) GB de RAM (mínimo recomendado: $($Umbrales.RamMinimaGB) GB)"
        }
    }

    # Regla 3: días sin reiniciar
    if ($Equipo.DiasEncendido -gt $Umbrales.DiasSinReiniciar) {
        $alertas += [pscustomobject]@{
            Nivel   = 'Aviso'
            Mensaje = "Lleva $([math]::Floor($Equipo.DiasEncendido)) días sin reiniciar"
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

function ConvertTo-InformeHtml {
    param(
        $Equipos
    )

    $fecha       = Get-Date -Format 'dd/MM/yyyy HH:mm'
    $total       = @($Equipos).Count
    $conCriticos = @($Equipos | Where-Object { @($_.Alertas | Where-Object { $_.Nivel -eq 'Critico' }).Count -gt 0 }).Count
    $conAvisos   = @($Equipos | Where-Object { @($_.Alertas | Where-Object { $_.Nivel -eq 'Aviso' }).Count -gt 0 }).Count

    # Una fila de la tabla principal por cada equipo
    $filas = foreach ($eq in $Equipos) {
        $criticos = @($eq.Alertas | Where-Object { $_.Nivel -eq 'Critico' }).Count
        $avisos   = @($eq.Alertas | Where-Object { $_.Nivel -eq 'Aviso' }).Count

        $etiquetas = ''
        if ($criticos -gt 0) { $etiquetas += "<span class='etiqueta critico'>$criticos crítica(s)</span> " }
        if ($avisos -gt 0)   { $etiquetas += "<span class='etiqueta aviso'>$avisos aviso(s)</span>" }
        if ($etiquetas -eq '') { $etiquetas = "<span class='etiqueta ok'>Sin alertas</span>" }

        $discoC = $eq.Discos | Where-Object { $_.Unidad -eq 'C:' }
        $usado  = [math]::Round(100 - $discoC.LibrePct)

        @"
<tr>
  <td><strong>$($eq.Equipo)</strong><br><small>$($eq.NumeroSerie)</small></td>
  <td>$($eq.Fabricante) $($eq.Modelo)</td>
  <td>$($eq.SistemaOperativo)</td>
  <td>$($eq.RamGB) GB</td>
  <td><div class='barra'><span style='width:$usado%'></span></div><small>$($discoC.LibreGB) GB libres ($($discoC.LibrePct)%)</small></td>
  <td>$($eq.DiasEncendido) días</td>
  <td>$etiquetas</td>
</tr>
"@
    }

    # Una tarjeta de detalle por cada equipo
    $detalles = foreach ($eq in $Equipos) {
        $listaAlertas = ($eq.Alertas | ForEach-Object {
            "<li class='$($_.Nivel.ToLower())'>$($_.Mensaje)</li>"
        }) -join "`n"
        if (-not $listaAlertas) { $listaAlertas = "<li class='ok'>Sin alertas</li>" }

        $filasDiscos = ($eq.Discos | ForEach-Object {
            "<tr><td>$($_.Unidad)</td><td>$($_.TotalGB) GB</td><td>$($_.LibreGB) GB</td><td>$($_.LibrePct)%</td></tr>"
        }) -join "`n"

        $filasRed = ($eq.Red | ForEach-Object {
            "<tr><td>$($_.Adaptador)</td><td>$($_.IPv4)</td><td>$($_.MAC)</td><td>$($_.Puerta)</td></tr>"
        }) -join "`n"

        $filasSoftware = ($eq.Software | ForEach-Object {
            "<tr><td>$($_.Nombre)</td><td>$($_.Version)</td><td>$($_.Editor)</td></tr>"
        }) -join "`n"

        @"
<section class='tarjeta'>
  <h2>$($eq.Equipo)</h2>
  <p class='suave'>$($eq.CPU) &middot; Último arranque: $($eq.UltimoArranque)</p>
  <h3>Alertas</h3>
  <ul class='alertas'>$listaAlertas</ul>
  <h3>Discos</h3>
  <table><tr><th>Unidad</th><th>Total</th><th>Libre</th><th>% libre</th></tr>$filasDiscos</table>
  <h3>Red</h3>
  <table><tr><th>Adaptador</th><th>IPv4</th><th>MAC</th><th>Puerta de enlace</th></tr>$filasRed</table>
  <h3>Software instalado ($($eq.Software.Count))</h3>
  <table><tr><th>Programa</th><th>Versión</th><th>Editor</th></tr>$filasSoftware</table>
</section>
"@
    }

    # Página completa
    @"
<!DOCTYPE html>
<html lang='es'>
<head>
<meta charset='utf-8'>
<title>Inventario de equipos</title>
<style>
  body { font-family: 'Segoe UI', sans-serif; background: #f3f4f6; color: #1f2937; margin: 0; }
  header { background: #1e3a5f; color: white; padding: 20px 32px; }
  header h1 { margin: 0; font-size: 24px; }
  header p { margin: 4px 0 0; opacity: 0.8; }
  main { padding: 24px 32px; max-width: 1200px; margin: auto; }
  .resumen { display: flex; gap: 16px; margin-bottom: 24px; }
  .cifra { flex: 1; background: white; border-radius: 10px; padding: 16px; border: 1px solid #e5e7eb; color: #6b7280; }
  .cifra b { display: block; font-size: 32px; color: #1f2937; }
  .cifra.critico b { color: #b91c1c; }
  .cifra.aviso b { color: #b45309; }
  .tarjeta { background: white; border-radius: 10px; padding: 16px 20px; border: 1px solid #e5e7eb; margin-bottom: 24px; }
  h2 { margin: 0 0 4px; }
  h3 { margin: 20px 0 8px; font-size: 15px; }
  table { width: 100%; border-collapse: collapse; }
  th, td { text-align: left; padding: 8px; border-bottom: 1px solid #e5e7eb; vertical-align: top; }
  th { background: #f9fafb; font-size: 12px; text-transform: uppercase; color: #6b7280; }
  small, .suave { color: #6b7280; }
  .etiqueta { display: inline-block; padding: 2px 8px; border-radius: 999px; font-size: 12px; font-weight: 600; }
  .etiqueta.critico { background: #fee2e2; color: #b91c1c; }
  .etiqueta.aviso { background: #fef3c7; color: #b45309; }
  .etiqueta.ok { background: #dcfce7; color: #15803d; }
  .barra { width: 120px; height: 8px; background: #e5e7eb; border-radius: 4px; overflow: hidden; margin-bottom: 4px; }
  .barra span { display: block; height: 100%; background: #2563eb; }
  ul.alertas { margin: 0; padding-left: 20px; }
  ul.alertas li.critico { color: #b91c1c; }
  ul.alertas li.aviso { color: #b45309; }
  ul.alertas li.ok { color: #15803d; }
</style>
</head>
<body>
<header>
  <h1>Inventario de equipos</h1>
  <p>Generado el $fecha</p>
</header>
<main>
  <div class='resumen'>
    <div class='cifra'><b>$total</b>Equipos</div>
    <div class='cifra critico'><b>$conCriticos</b>Con alertas críticas</div>
    <div class='cifra aviso'><b>$conAvisos</b>Con avisos</div>
  </div>
  <section class='tarjeta'>
    <table>
      <tr><th>Equipo</th><th>Modelo</th><th>Sistema</th><th>RAM</th><th>Disco C:</th><th>Encendido</th><th>Alertas</th></tr>
      $($filas -join "`n")
    </table>
  </section>
  $($detalles -join "`n")
</main>
</body>
</html>
"@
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

# 7. Informe HTML
ConvertTo-InformeHtml -Equipos @($equipo) | Set-Content -Path "$base.html" -Encoding UTF8

# 8. Mostrar el resultado en pantalla
Write-Host ''
Write-Host "Equipo: $($equipo.Equipo)" -ForegroundColor Cyan

if ($alertas.Count -eq 0) {
    Write-Host '  Sin alertas' -ForegroundColor Green
}
else {
    foreach ($alerta in $alertas) {
        if ($alerta.Nivel -eq 'Critico') {
            Write-Host "  [CRÍTICO] $($alerta.Mensaje)" -ForegroundColor Red
        }
        else {
            Write-Host "  [AVISO]   $($alerta.Mensaje)" -ForegroundColor Yellow
        }
    }
}

Write-Host ''
Write-Host "Archivos guardados en: $carpetaSalida" -ForegroundColor Green

# 9. Abrir el informe en el navegador
Invoke-Item -Path "$base.html"