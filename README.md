# 🖥️ Inventario de equipos Windows con PowerShell

![Tests](https://github.com/DavidStudio7/inventario-equipos/actions/workflows/tests.yml/badge.svg)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?logo=powershell&logoColor=white)

Script en PowerShell que **inventaría el hardware y el software de equipos Windows**, locales o remotos, **detecta problemas** (disco casi lleno, poca RAM, sistema operativo sin soporte, equipos sin reiniciar o inaccesibles) y genera un **informe HTML**, además de exportaciones en CSV y JSON.

Pensado para el día a día de un departamento de IT: saber qué equipos hay, en qué estado están y cuáles necesitan atención.

![Informe de ejemplo](docs/captura-informe.png)

---

## ✨ Qué hace

### Datos que recoge

| Área | Datos |
|---|---|
| **Equipo** | Nombre, fabricante, modelo, número de serie |
| **Sistema** | Sistema operativo, último arranque, días encendido |
| **Hardware** | CPU, RAM, discos locales con espacio libre |
| **Red** | Adaptadores con IP, IPv4, MAC, puerta de enlace, DHCP |
| **Software** | Programas instalados (nombre, versión, editor) |

### Alertas

| Regla | Nivel | Umbral por defecto |
|---|---|---|
| Equipo no accesible | 🔴 Crítico | — |
| Espacio libre en disco | 🔴 Crítico / 🟠 Aviso | < 10 % / < 20 % |
| RAM insuficiente | 🟠 Aviso | < 8 GB |
| Días sin reiniciar | 🟠 Aviso | > 30 días |
| Sistema operativo sin soporte | 🔴 Crítico | Windows 7, 8 y 10 |

Las particiones pequeñas (menos de 10 GB, como las de recuperación o drivers del fabricante) no se revisan, para evitar falsos avisos.

Todos los umbrales se cambian en [`config/umbrales.psd1`](config/umbrales.psd1) **sin tocar el código**.

### Archivos que genera

Cada ejecución crea en la carpeta `salida/` (con la fecha y la hora en el nombre):

| Archivo | Contenido |
|---|---|
| `inventario_<fecha>.html` | Informe visual que se abre en el navegador |
| `inventario_<fecha>.csv` | Resumen con una fila por equipo (se abre en Excel) |
| `inventario_<fecha>_software.csv` | Software instalado en cada equipo |
| `inventario_<fecha>.json` | Todos los datos completos |

---

## 🚀 Uso

### Requisitos

- Windows 10/11 o Windows Server
- Windows PowerShell 5.1 (viene instalado en Windows)
- Para equipos remotos: PowerShell Remoting (WinRM) habilitado y una cuenta de administrador del equipo remoto

### Inventariar tu propio equipo

```powershell
git clone https://github.com/DavidStudio7/inventario-equipos.git
cd inventario-equipos
.\Invoke-Inventario.ps1
```

> Si Windows no deja ejecutar scripts, permítelo para tu usuario:
> `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`

### Inventariar varios equipos remotos

```powershell
$cred = Get-Credential
.\Invoke-Inventario.ps1 -ComputerName PC01, PC02, 192.168.56.102 -Credential $cred
```

Si un equipo está apagado o no responde, **el inventario no se detiene**: aparece en el informe como "No accesible" con el motivo del error.

### Preparar la conexión remota (equipos fuera de un dominio)

En un dominio de Active Directory la conexión remota funciona directamente. En un **grupo de trabajo** hay que prepararla:

**1. En el equipo remoto** (PowerShell como administrador):

```powershell
Enable-PSRemoting -Force
```

**2. En el equipo desde el que se lanza el inventario** (PowerShell como administrador), añadir el equipo remoto a la lista de confianza:

```powershell
Start-Service WinRM
Set-Item WSMan:\localhost\Client\TrustedHosts -Value '192.168.56.102' -Force
```

> 🔒 Es mejor añadir solo los equipos concretos que se necesitan, en lugar de usar `-Value '*'`, que confiaría en cualquier equipo.

**3. Comprobar la conexión:**

```powershell
Test-WSMan 192.168.56.102
```

---

## 🗂️ Estructura del proyecto

```
inventario-equipos/
├── Invoke-Inventario.ps1      # Script principal: parámetros y flujo del programa
├── src/
│   └── Inventario.ps1         # Funciones: recogida de datos, alertas e informe HTML
├── config/
│   └── umbrales.psd1          # Umbrales de las alertas
├── tests/
│   └── Alertas.Tests.ps1      # Tests con Pester
└── .github/workflows/
    └── tests.yml              # Ejecución automática de los tests en GitHub Actions
```

### Decisiones técnicas

- **CIM (`Get-CimInstance`) en lugar de WMI (`Get-WmiObject`)**, que está obsoleto.
- **El software se lee del registro** (64 y 32 bits) en lugar de usar `Win32_Product`, que es muy lento y puede lanzar reparaciones de los programas instalados con MSI.
- **La recogida de datos se ejecuta en el propio equipo remoto** con un único `Invoke-Command`, que devuelve el resultado ya procesado.
- **Gestión de errores con `try/catch`**: un equipo que falla no detiene el inventario, y si falta la configuración el script se para con un mensaje claro en lugar de dar resultados falsos.
- **CSV con `;` y UTF-8** para que Excel en español lo abra directamente con las columnas y las tildes correctas.

---

## 🧪 Tests

Las reglas de alertas tienen tests automáticos con [Pester](https://pester.dev/), que usan equipos inventados y no necesitan conectarse a ningún equipo real.

```powershell
Install-Module -Name Pester -MinimumVersion 5.5.0 -Scope CurrentUser -Force -SkipPublisherCheck
Invoke-Pester -Path .\tests -Output Detailed
```

En cada push, **GitHub Actions** ejecuta los tests en una máquina Windows en la nube.

---

## ⚠️ Limitaciones conocidas

- El software instalado **solo para un usuario** (por ejemplo, Visual Studio Code en su instalación por defecto) no aparece, porque se registra en `HKCU` y no en `HKLM`. En equipos remotos, `HKCU` sería el del usuario que lanza el inventario, no el del usuario del equipo.
- Los equipos se inventarían **uno detrás de otro**; con muchos equipos puede tardar.
- Las ediciones LTSC de Windows 10 tienen soporte extendido; si es tu caso, quita `Windows 10` de `SistemasSinSoporte`.

## 🛣️ Próximas mejoras

- [ ] Inventario en paralelo de varios equipos
- [ ] Obtener la lista de equipos directamente de Active Directory (`Get-ADComputer`)
- [ ] Estado del antivirus, BitLocker y actualizaciones pendientes
- [ ] Comparar dos inventarios y mostrar los cambios
- [ ] Envío del informe por correo con una tarea programada

---

## 📚 Qué he aprendido

- Consultar información del sistema con **CIM/WMI** y leer el **registro de Windows**.
- Ejecutar comandos en equipos remotos con **PowerShell Remoting (WinRM)**, y configurar **TrustedHosts** y credenciales en un grupo de trabajo.
- Montar un **laboratorio con Windows Server 2025 (Server Core)** en VirtualBox, con redes NAT y Host-Only.
- **Gestionar errores** con `try/catch` para que un fallo no detenga todo el proceso.
- Separar la **configuración del código** con archivos `.psd1`.
- Exportar datos a **CSV, JSON y HTML**.
- Resolver problemas reales de **permisos NTFS** (`icacls`) y de **codificación** (UTF-8 con BOM).
- Escribir **tests automatizados con Pester** e **integración continua con GitHub Actions**.