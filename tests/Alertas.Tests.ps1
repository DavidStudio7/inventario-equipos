# Tests de las reglas de alertas.
# Usan equipos inventados, asi que no necesitan conectarse a ningun equipo real.

BeforeAll {
    # Cargar las funciones del inventario
    . (Join-Path -Path $PSScriptRoot -ChildPath '..\src\Inventario.ps1')

    # Los mismos umbrales que config\umbrales.psd1
    $umbrales = @{
        DiscoCriticoPct          = 10
        DiscoAvisoPct            = 20
        IgnorarDiscosMenoresDeGB = 10
        RamMinimaGB              = 8
        DiasSinReiniciar         = 30
        SistemasSinSoporte       = @('Windows 7', 'Windows 8', 'Windows 10')
    }

    # Devuelve un equipo inventado SIN ningun problema.
    # Cada test lo modifica para provocar la alerta que quiere comprobar.
    function Get-EquipoSano {
        [pscustomobject]@{
            Equipo           = 'PC-PRUEBA'
            Estado           = 'OK'
            Error            = $null
            SistemaOperativo = 'Microsoft Windows 11 Pro'
            RamGB            = 16
            DiasEncendido    = 2
            Discos           = @(
                [pscustomobject]@{ Unidad = 'C:'; TotalGB = 500; LibreGB = 200; LibrePct = 40 }
            )
        }
    }
}

Describe 'Get-AlertasEquipo' {

    It 'No da alertas para un equipo sano' {
        $equipo = Get-EquipoSano

        $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)

        $alertas.Count | Should -Be 0
    }

    It 'Da una alerta critica si el disco tiene menos del 10% libre' {
        $equipo = Get-EquipoSano
        $equipo.Discos = @([pscustomobject]@{ Unidad = 'C:'; TotalGB = 500; LibreGB = 25; LibrePct = 5 })

        $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)

        $alertas.Count | Should -Be 1
        $alertas[0].Nivel | Should -Be 'Critico'
    }

    It 'Da un aviso si el disco tiene entre el 10% y el 20% libre' {
        $equipo = Get-EquipoSano
        $equipo.Discos = @([pscustomobject]@{ Unidad = 'C:'; TotalGB = 500; LibreGB = 75; LibrePct = 15 })

        $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)

        $alertas.Count | Should -Be 1
        $alertas[0].Nivel | Should -Be 'Aviso'
    }

    It 'Ignora las particiones pequenas aunque esten casi llenas' {
        $equipo = Get-EquipoSano
        $equipo.Discos += [pscustomobject]@{ Unidad = 'D:'; TotalGB = 3.7; LibreGB = 0.2; LibrePct = 5 }

        $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)

        $alertas.Count | Should -Be 0
    }

    It 'Da un aviso si tiene poca RAM' {
        $equipo = Get-EquipoSano
        $equipo.RamGB = 4

        $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)

        $alertas.Count | Should -Be 1
        $alertas[0].Nivel | Should -Be 'Aviso'
        $alertas[0].Mensaje | Should -BeLike '*RAM*'
    }

    It 'Da un aviso si lleva mas de 30 dias sin reiniciar' {
        $equipo = Get-EquipoSano
        $equipo.DiasEncendido = 45.6

        $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)

        $alertas.Count | Should -Be 1
        $alertas[0].Mensaje | Should -BeLike '*45*'
    }

    It 'Da una alerta critica si el sistema operativo no tiene soporte' {
        $equipo = Get-EquipoSano
        $equipo.SistemaOperativo = 'Microsoft Windows 10 Pro'

        $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)

        $alertas.Count | Should -Be 1
        $alertas[0].Nivel | Should -Be 'Critico'
    }

    It 'Da una unica alerta critica si el equipo no es accesible' {
        $equipo = [pscustomobject]@{ Equipo = 'PC-FALSO'; Estado = 'Error'; Error = 'WinRM no responde' }

        $alertas = @(Get-AlertasEquipo -Equipo $equipo -Umbrales $umbrales)

        $alertas.Count | Should -Be 1
        $alertas[0].Nivel | Should -Be 'Critico'
        $alertas[0].Mensaje | Should -BeLike '*WinRM no responde*'
    }
}