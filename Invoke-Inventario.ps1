param(
    [string[]]$ComputerName = @($env:COMPUTERNAME),
    [System.Management.Automation.PSCredential]$Credential
)

# Cargar las funciones del inventario
. (Join-Path -Path $PSScriptRoot -ChildPath 'src\Inventario.ps1')

# ---------- Programa principal ----------

# 1. Cargar la configuración (si no existe, paramos con un mensaje claro)
$rutaUmbrales = Join-Path -Path $PSScriptRoot -ChildPath 'config\umbrales.psd1'
if (-not (Test-Path -Path $rutaUmbrales)) {
    Write-Host "ERROR: no se encuentra el archivo de configuración: $rutaUmbrales" -ForegroundColor Red
    exit 1
}
$umbrales = Import-PowerShellDataFile -Path $rutaUmbrales

# 2. Preparar la carpeta de salida (si no se puede crear, paramos)
$carpetaSalida = Join-Path -Path $PSScriptRoot -ChildPath 'salida'
try {
    if (-not (Test-Path -Path $carpetaSalida)) {
        New-Item -ItemType Directory -Path $carpetaSalida -ErrorAction Stop | Out-Null
    }
}
catch {
    Write-Host "ERROR: no se pudo crear la carpeta de salida: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
$fecha = Get-Date -Format 'yyyy-MM-dd_HHmm'
$base  = Join-Path -Path $carpetaSalida -ChildPath "inventario_$fecha"

# 3. Inventariar cada equipo y calcular sus alertas
$equipos = @(foreach ($nombre in $ComputerName) {
    Write-Host "Inventariando $nombre..." -ForegroundColor Cyan
    $equipo  = Get-InventarioEquipo -ComputerName $nombre -Credential $Credential
    $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)
    $equipo | Add-Member -NotePropertyName Alertas -NotePropertyValue $alertas
    $equipo
})

# 4. JSON con todos los datos
ConvertTo-Json -InputObject $equipos -Depth 4 | Set-Content -Path "$base.json" -Encoding UTF8

# 5. CSV resumen (una fila por equipo)
$filasResumen = foreach ($eq in $equipos) {
    $discoC = $eq.Discos | Where-Object { $_.Unidad -eq 'C:' }
    [pscustomobject]@{
        Equipo           = $eq.Equipo
        Estado           = $eq.Estado
        Fabricante       = $eq.Fabricante
        Modelo           = $eq.Modelo
        NumeroSerie      = $eq.NumeroSerie
        SistemaOperativo = $eq.SistemaOperativo
        RamGB            = $eq.RamGB
        CPU              = $eq.CPU
        UltimoArranque   = $eq.UltimoArranque
        DiasEncendido    = $eq.DiasEncendido
        DiscoC_LibreGB   = $discoC.LibreGB
        DiscoC_LibrePct  = $discoC.LibrePct
        IPv4             = ($eq.Red.IPv4 | Where-Object { $_ }) -join ', '
        Programas        = @($eq.Software).Count
        AlertasCriticas  = @($eq.Alertas | Where-Object { $_.Nivel -eq 'Critico' }).Count
        Avisos           = @($eq.Alertas | Where-Object { $_.Nivel -eq 'Aviso' }).Count
        Error            = $eq.Error
    }
}
$filasResumen | Export-Csv -Path "$base.csv" -NoTypeInformation -Delimiter ';' -Encoding UTF8

# 6. CSV de software (una fila por programa y equipo)
$filasSoftware = foreach ($eq in $equipos) {
    foreach ($programa in $eq.Software) {
        [pscustomobject]@{
            Equipo  = $eq.Equipo
            Nombre  = $programa.Nombre
            Version = $programa.Version
            Editor  = $programa.Editor
        }
    }
}
if ($filasSoftware) {
    $filasSoftware | Export-Csv -Path "${base}_software.csv" -NoTypeInformation -Delimiter ';' -Encoding UTF8
}

# 7. Informe HTML
ConvertTo-InformeHtml -Equipos $equipos | Set-Content -Path "$base.html" -Encoding UTF8

# 8. Mostrar el resultado en pantalla
foreach ($eq in $equipos) {
    Write-Host ''
    Write-Host "Equipo: $($eq.Equipo)" -ForegroundColor Cyan

    if ($eq.Alertas.Count -eq 0) {
        Write-Host '  Sin alertas' -ForegroundColor Green
    }
    else {
        foreach ($alerta in $eq.Alertas) {
            if ($alerta.Nivel -eq 'Critico') {
                Write-Host "  [CRÍTICO] $($alerta.Mensaje)" -ForegroundColor Red
            }
            else {
                Write-Host "  [AVISO]   $($alerta.Mensaje)" -ForegroundColor Yellow
            }
        }
    }
}

Write-Host ''
Write-Host "Archivos guardados en: $carpetaSalida" -ForegroundColor Green

# 9. Abrir el informe en el navegador
Invoke-Item -Path "$base.html"