# Fedora 44: VirtualBox rc=-1908 y conflicto entre Oracle y RPM Fusion

## Alcance y estado

Caso observado en Fedora 44 con kernel `7.2.15-200.fc44.x86_64`. **Diagnóstico confirmado; reparación pendiente de verificación**. No se registró todavía una desinstalación exitosa ni la carga final de `vboxdrv`.

Error al iniciar una VM:

```text
Kernel driver not installed (rc=-1908)
VERR_VM_DRIVER_NOT_INSTALLED (-1908)
modprobe: FATAL: Module vboxdrv not found in directory /lib/modules/7.2.15-200.fc44.x86_64
```

## Evidencia

```text
uname -r
7.2.15-200.fc44.x86_64

VirtualBox-7.2-7.2.8_173730_fedora40-1.x86_64
virtualbox-guest-additions-7.2.22-1.fc44.x86_64
akmods-0.6.2-14.fc44.noarch

modinfo: ERROR: Module vboxdrv not found.
mokutil --sb-state
EFI variables are not supported on this system
```

Al intentar instalar `akmod-VirtualBox` de RPM Fusion, DNF quiso instalar `VirtualBox-server-7.2.22-1.fc44`, pero RPM detectó conflicto de archivos (`/usr/bin/VBox`, `/usr/bin/vbox-img`, `/usr/bin/vboximg-mount`) con el paquete de Oracle para Fedora 40. **La transacción se abortó**: esos paquetes nuevos no quedaron instalados por ese intento.

El comando `sudo akmods --force --kernels "$(uname -r)"` mostró `Checking kmods exist ... [ OK ]`, pero `sudo modprobe vboxdrv` siguió fallando. Ese mensaje de `akmods` no demuestra que el módulo específico exista.

Al ejecutar `sudo dnf remove VirtualBox-7.2`, el script `%preun` de Oracle abortó con:

```text
A copy of VirtualBox is currently running. Please close it and try again.
```

## Procedimiento propuesto

### 1. Comprobar procesos y proteger las VMs

Antes de modificar paquetes, apagar correctamente cualquier VM en ejecución. **No terminar a la fuerza procesos de una VM en ejecución**: puede perder datos o corromper discos virtuales. Los archivos de VM (habitualmente `~/VirtualBox VMs/`) no deberían eliminarse al desinstalar el paquete, pero conviene disponer de respaldo.

```bash
pgrep -af 'VirtualBox|VBox|vbox'
VBoxManage list runningvms
```

Si no hay VMs corriendo, cerrar la interfaz gráfica de VirtualBox y esperar a que terminen `VBoxSVC` y otros procesos auxiliares. Repetir `pgrep`. Si persisten procesos, identificarlos individualmente antes de terminarlos.

### 2. Retirar el paquete de Oracle

```bash
sudo dnf remove VirtualBox-7.2
```

Revisar la lista antes de confirmar. En el caso observado, DNF proponía quitar **un solo paquete** de Oracle. Si vuelve a fallar `%preun`, inspeccionar procesos antes de seguir. Evitar `rpm --noscripts` como primer recurso.

### 3. Instalar una sola distribución de VirtualBox

```bash
sudo dnf install VirtualBox akmod-VirtualBox "kernel-devel-$(uname -r)"
```

La instalación debe proceder exclusivamente de RPM Fusion para evitar volver a mezclar binarios de Oracle con `VirtualBox-server` de RPM Fusion. Confirmar el origen de los paquetes en la transacción.

### 4. Construir y cargar el módulo para el kernel activo

```bash
sudo akmods --force --kernels "$(uname -r)"
sudo depmod -a "$(uname -r)"
modinfo vboxdrv
sudo modprobe vboxdrv
```

Si falla la construcción, consultar los registros de `akmods` antes de intentar reinstalar paquetes:

```bash
sudo find /var/cache/akmods/VirtualBox -type f -name '*.log' -print
journalctl -b | grep -Ei 'vboxdrv|virtualbox|akmods'
```

### 5. Verificación

```bash
modinfo vboxdrv | grep -E 'filename|version|vermagic'
lsmod | grep vbox
VBoxManage --version
VirtualBox
```

El `vermagic` debe coincidir con el kernel en uso. La verificación definitiva incluye iniciar una VM y comprobar su funcionamiento.

## Secure Boot

`mokutil --sb-state` devolvió `EFI variables are not supported on this system`. **No permite concluir por sí solo si Secure Boot está activado**. Comprobar modo de arranque:

```bash
test -d /sys/firmware/efi && echo 'UEFI' || echo 'BIOS/Legacy'
```

Si el módulo existe pero `modprobe` devuelve `Key was rejected by service`, investigar firma y registro de clave MOK. No desactivar Secure Boot como solución por defecto.

## Errores y diferenciación

| Síntoma | Interpretación probable |
| --- | --- |
| `Module vboxdrv not found` | No hay módulo instalado para el kernel cargado. |
| Conflicto `/usr/bin/VBox` en DNF | Paquetes Oracle y RPM Fusion mezclados. |
| `%preun`: VirtualBox is currently running | El desinstalador detecta procesos activos. |
| `Key was rejected by service` | Rechazo por política de firma de módulos. |
| `Invalid module format` | Módulo incompatible con el kernel cargado; revisar `vermagic`. |

**Estado final del incidente:** pendiente. Última evidencia: la eliminación de Oracle fue bloqueada por procesos VirtualBox activos.
