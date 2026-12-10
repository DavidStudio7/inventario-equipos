$cs   = Get-CimInstance -ClassName Win32_ComputerSystem
$os   = Get-CimInstance -ClassName Win32_OperatingSystem
$bios = Get-CimInstance -ClassName Win32_BIOS

[pscustomobject]@{
    Equipo           = $cs.Name
    Fabricante       = $cs.Manufacturer
    Modelo           = $cs.Model
    NumeroSerie      = $bios.SerialNumber
    SistemaOperativo = $os.Caption
    RamGB            = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
}