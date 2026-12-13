# Fedora: recuperar NVIDIA después de actualizar el kernel (RPM Fusion / akmods)

## Alcance

Diagnóstico y recuperación de controladores NVIDIA instalados mediante RPM Fusion (`akmod-nvidia`) que dejan de funcionar después de `dnf upgrade`. Evitar reinstalaciones y cambios en GRUB, Secure Boot o initramfs sin evidencia.

**Caso observado (12/11/2026, Fedora 44):**

| Componente | Estado observado |
| --- | --- |
| GPU | NVIDIA GeForce RTX 3060 LHR (GA106, PCI 10de:2504) |
| Kernel nuevo | `7.3.3-200.fc44.x86_64` |
| Kernel anterior | `7.2.15-200.fc44.x86_64` |
| Controlador RPM Fusion | `akmod-nvidia-615.71.09-3.fc44` |
| Módulo en kernel nuevo | Ausente |
| Módulos en kernels 7.2.13 y 7.2.15 | Presentes en `/lib/modules/<versión>/extra/nvidia/` |
| Driver cargado en kernel nuevo | `nouveau` |
| Servicio `akmods` | Terminó con status 0, **pero el build de NVIDIA falló** |

El log del caso muestra:

```text
nvidia/os-interface.c:3031:48: error: passing argument 1 of
‘dmem_cgroup_register_region’ makes pointer from integer without a cast
[-Wint-conversion]
```

Interpretación: error de compilación por discordancia de tipos con la API del kernel en esa combinación de versiones. El registro presentado **no demuestra** todavía cuál es la versión mínima del driver que lo corrige ni que el arranque con el kernel anterior haya sido exitoso.

## 1. Diagnóstico (solo lectura)

Ejecutar en una terminal con privilegios de administrador cuando corresponda:

```bash
uname -r
rpm -qa | grep -E '^(kernel-core|kernel-devel|kernel-headers|akmod-nvidia|kmod-nvidia|xorg-x11-drv-nvidia)' | sort
lspci -nnk | grep -A 4 -Ei 'VGA|3D|Display'
find /lib/modules -name 'nvidia*.ko*'
modinfo -F version nvidia
nvidia-smi
systemctl status akmods --no-pager
journalctl -b -u akmods --no-pager -n 100
```

**Precauciones de interpretación:**
- `modinfo -F version nvidia` usa `-F` mayúscula; `modinfo -f` no sirve para consultar el campo.
- `modinfo` sin `-k` consulta el kernel activo. Para otro kernel: `modinfo -k 7.2.15-200.fc44.x86_64 -F version nvidia` (sustituir por la versión instalada).
- `akmods.service` puede figurar `active (exited)` / `SUCCESS` aunque un módulo concreto **no** haya compilado: revisar su journal.
- `nvcc: command not found` indica ausencia del compilador CUDA en `PATH` o del toolkit, y por sí solo no diagnostica una falla del módulo del driver.
- `mokutil --sb-state` con «EFI variables are not supported» no permite concluir que Secure Boot sea la causa.

Para ver mensajes de compilación:

```bash
find /var/cache/akmods/nvidia -type f -name '*.failed.log' -print
grep -nEi 'error:|fatal error:|failed|unsupported|undefined|no such file' /var/cache/akmods/nvidia/*.failed.log | tail -80
tail -n 100 /var/cache/akmods/nvidia/*.failed.log
```

Si no existen archivos `*.failed.log`, revisar los logs disponibles en `/var/cache/akmods/nvidia/` y el journal del servicio.

## 2. Distinguir las causas

1. **`kernel-devel` faltante o de otra versión:** instalar el paquete que coincida *exactamente* con `uname -r`.
2. **Error en fuentes NVIDIA contra la API del kernel:** revisar el error C exacto; recompilar el mismo código sin corregir la incompatibilidad no debería cambiar el resultado.
3. **Módulo compilado pero no cargado:** revisar `modprobe nvidia`, `journalctl -k -b`, firmas/Secure Boot, conflicto con `nouveau` e initramfs según evidencia.
4. **Módulo cargado pero `nvidia-smi` falla:** comprobar versiones de módulo y bibliotecas, dispositivos `/dev/nvidia*` y mensajes del kernel.

No atribuir automáticamente todas las fallas posactualización a Secure Boot ni desactivar `nouveau` sin diagnóstico.

## 3. Recuperación de bajo riesgo: volver temporalmente al kernel anterior

Esta opción solo tiene sentido si el kernel anterior está instalado y **contiene un módulo NVIDIA**; su existencia en disco no garantiza por sí sola que cargará.

Verificar entradas de arranque y módulos:

```bash
grubby --info=ALL | grep -E '^(index|kernel|title)='
find /lib/modules/7.2.15-200.fc44.x86_64/extra/nvidia -maxdepth 1 -name 'nvidia*.ko*'
modinfo -k 7.2.15-200.fc44.x86_64 -F version nvidia
```

Para el caso documentado, seleccionar el kernel anterior como predeterminado:

```bash
sudo grubby --set-default /boot/vmlinuz-7.2.15-200.fc44.x86_64
grubby --default-kernel
sudo reboot
```

**Advertencia:** cambia persistentemente el kernel por defecto y requiere reinicio, con interrupción de servicios/sesiones. Verificar que los archivos y la entrada GRUB existan antes de aplicarlo; no ejecutar estos números de versión a ciegas en otra máquina.

Tras iniciar:

```bash
uname -r
lsmod | grep '^nvidia'
nvidia-smi
lspci -nnk | grep -A 4 -Ei 'VGA|3D|Display'
```

El caso original **no incluye todavía una confirmación de que estas verificaciones posteriores hayan resultado satisfactorias**.

## 4. Reparación del kernel actualizado

Comprobar primero si RPM Fusion ya ofrece un controlador corregido compatible:

```bash
sudo dnf upgrade --refresh
rpm -q akmod-nvidia
uname -r
```

Después, si hay una versión corregida o se resolvió la causa identificada:

```bash
sudo dnf install "kernel-devel-7.3.3-200.fc44.x86_64" akmods gcc make
sudo akmods --force --rebuild --kernels 7.3.3-200.fc44.x86_64
modinfo -k 7.3.3-200.fc44.x86_64 -F version nvidia
```

**Importante:** los comandos de este bloque usan versiones del incidente; adaptarlos al kernel que se pretende recuperar. Si `dnf` no encuentra el `kernel-devel` exacto, detenerse y revisar el estado de paquetes/kernel. Si el error sigue siendo `dmem_cgroup_register_region`, conservar el log y no insistir con reconstrucciones idénticas.

Tras verificar que el módulo existe para el kernel actualizado, restaurar el arranque habitual:

```bash
sudo grubby --set-default /boot/vmlinuz-7.3.3-200.fc44.x86_64
grubby --default-kernel
sudo reboot
```

Validar en ese arranque con `uname -r`, `nvidia-smi` y `lsmod | grep '^nvidia'`. La existencia del archivo de módulo por sí sola no demuestra que se cargue.

## 5. Reversión y prevención

Si el kernel actualizado continúa fallando, regresar al anterior mediante GRUB o `grubby --set-default`, según la sección 3. Mantener al menos un kernel anterior funcional mientras se comprueba la corrección. Evitar eliminar kernels manualmente, instalar el controlador con un `.run` sobre paquetes RPM Fusion o aplicar parches de terceros sin verificar su procedencia y compatibilidad.

**Estado de este incidente:** causa inmediata confirmada (falló el build de NVIDIA para 7.3.3); recuperación con 7.2.15 propuesta, **pendiente de verificación**.
