# Ubuntu: usuario invitado sin contraseña con LightDM

## Objetivo
Cuenta local persistente, sin sudo, con acceso gráfico sin contraseña y servicios habituales del escritorio. Procedimiento probado en Ubuntu con LightDM el 2 de diciembre de 2026; versión exacta de Ubuntu no registrada. Se confirmó la conexión Wi-Fi.

## Identificar el gestor

```bash
cat /etc/X11/default-display-manager
```

Debe devolver `/usr/sbin/lightdm`. No aplicar estas modificaciones a GDM o SDDM.

## Crear la cuenta

Desde una sesión administrativa:

```bash
sudo adduser --disabled-password --gecos 'Invitado' invitado
sudo groupadd -f nopasswdlogin
sudo usermod -aG nopasswdlogin invitado
sudo passwd -l invitado
```

Si la cuenta ya existe, omitir adduser. Mantener la contraseña bloqueada, no vacía, para evitar autenticación por contraseña en otros servicios.

## Configurar PAM

```bash
cat /etc/pam.d/lightdm
sudo cp -an /etc/pam.d/lightdm /etc/pam.d/lightdm.bak
sudoedit /etc/pam.d/lightdm
```

Agregar una sola vez, inmediatamente antes de `@include common-auth`:

```text
auth sufficient pam_succeed_if.so user ingroup nopasswdlogin
```

Conservar `pam_nologin.so` y todas las comprobaciones de cuenta y sesión existentes. No reemplazar el archivo completo.

## Verificación

```bash
id invitado
sudo passwd -S invitado
sudo diff -u /etc/pam.d/lightdm.bak /etc/pam.d/lightdm
```

Resultado observado: UID 1001, pertenencia a nopasswdlogin, ausencia del grupo sudo, contraseña en estado L y una única línea agregada a PAM. Probar mediante Cambiar de usuario, conservando abierta la sesión administrativa. No hace falta reiniciar LightDM.

## Wi-Fi y servicios comunes

Desde la sesión gráfica activa de invitado:

```bash
whoami
nmcli general permissions
nmcli device wifi list
```

Comprobar conexión desde el escritorio. En el caso probado funcionó; no se confirmó que hiciera falta una regla adicional de polkit. No confundir los permisos de la cuenta administrativa con los del invitado.

Si una operación concreta requiere autorización, identificar primero su acción polkit. Para versiones compatibles con reglas JavaScript, puede crearse `/etc/polkit-1/rules.d/49-invitado.rules` con una excepción limitada a sesiones locales activas, por ejemplo para crear conexiones personales:

```javascript
polkit.addRule(function(action, subject) {
    if (subject.user === 'invitado' && subject.local && subject.active &&
        action.id === 'org.freedesktop.NetworkManager.settings.modify.own') {
        return polkit.Result.YES;
    }
});
```

Ejemplo condicional, no validado en el equipo. No habilitar modificación de conexiones globales ni otras acciones indiscriminadamente. Verificar con `nmcli general permissions` y `sudo journalctl -u polkit -n 30 --no-pager`.

Probar también USB, impresoras configuradas, Bluetooth, audio, cámara y suspensión según necesidad. No otorgar sudo ni grupos privilegiados para resolver problemas de escritorio.

## Privacidad y límites

Revisar permisos de los directorios personales con `ls -ld /home/*`. Si se necesita privacidad, ejecutar `chmod 700 "$HOME"` desde la cuenta propietaria, considerando posibles servicios compartidos. El invitado conserva archivos entre sesiones. Cualquier persona con acceso físico puede entrar en esa cuenta. La conectividad Wi-Fi no implica aislamiento de red.

## Reversión

```bash
sudo gpasswd -d invitado nopasswdlogin
sudo passwd invitado
```

Si no hay otros usuarios que necesiten la excepción, eliminar la línea añadida con sudoedit o restaurar el respaldo si no hubo cambios posteriores:

```bash
sudo cp -a /etc/pam.d/lightdm.bak /etc/pam.d/lightdm
```

Si se creó la regla opcional de polkit, eliminar únicamente ese archivo. No borrar la cuenta ni su directorio personal salvo que se solicite expresamente.
