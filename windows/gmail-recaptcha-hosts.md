# Gmail y reCAPTCHA: fallos por redirecciones en hosts (Windows 11)

Caso resuelto el 9 de diciembre de 2026. Chrome y Edge mostraban el formulario de Google, pero al pulsar Siguiente no avanzaban o borraban el correo. También se habían observado fallos de CAPTCHA.

## Diagnóstico

1. Probar navegación privada y otro navegador. En este caso ambos fallaban.
2. Abrir https://accounts.google.com/ y pulsar F12. En Network activar Preserve log y Disable cache, recargar y revisar las solicitudes fallidas. En Console buscar errores de conexión.
3. Inspeccionar Request URL en Headers. En el caso real, un módulo JavaScript de AccountsSignInUi y una imagen alojados en www.gstatic.com fallaban con ERR_CONNECTION_TIMED_OUT después de unos 20 segundos. El documento principal devolvía HTTP 200.
4. Revisar el certificado de accounts.google.com. El emisor observado era WE2, Google Trust Services; no había evidencia de sustitución del certificado.
5. Ejecutar en PowerShell:

```powershell
Resolve-DnsName www.gstatic.com -Type A
Resolve-DnsName www.gstatic.com -Type AAAA
Resolve-DnsName www.gstatic.com -Server 8.8.8.8 -Type A
Resolve-DnsName www.gstatic.com -Server 1.1.1.1 -Type A
Test-NetConnection www.gstatic.com -Port 443
curl.exe -4 -v --connect-timeout 10 --max-time 15 https://www.gstatic.com/
netsh winhttp show proxy
Get-Content "$env:SystemRoot\System32\drivers\etc\hosts"
```

Se encontraron estas entradas activas:

```text
5.149.252.98 www.gstatic.com
5.149.252.98 www.google-analytics.com
5.149.252.98 adservice.google.com
```

La resolución local apuntaba a 5.149.252.98, mientras que los DNS públicos devolvían direcciones 142.251.x.x. TCP 443 hacia la IP local fallaba.

### Confirmación sin modificar el sistema

Usar una IPv4 obtenida en ese momento mediante un DNS público (la IP siguiente es solo un ejemplo histórico):

```powershell
curl.exe -v --resolve www.gstatic.com:443:142.251.153.120 --max-time 15 https://www.gstatic.com/
```

En el caso real se obtuvo HTTP 404, lo que confirmó conectividad TCP/TLS/HTTP correcta al evitar hosts. No desactivar la validación TLS. Un 404 en la raíz de gstatic es normal.

## Reparación verificada

Ejecutar PowerShell como administrador. Conservar una copia de seguridad y revisar las entradas antes de eliminarlas. El filtro siguiente es específico del caso; no eliminar otras entradas legítimas.

```powershell
$hosts = "$env:SystemRoot\System32\drivers\etc\hosts"
$backup = "$hosts.bak_$(Get-Date -Format yyyyMMdd_HHmmss)"
Copy-Item -LiteralPath $hosts -Destination $backup -ErrorAction Stop
$contenido = Get-Content -LiteralPath $hosts -ErrorAction Stop
$contenido = $contenido | Where-Object {
    $_ -notmatch '^\s*5\.149\.252\.98\s+(www\.gstatic\.com|www\.google-analytics\.com|adservice\.google\.com)\s*$'
}
Set-Content -LiteralPath $hosts -Value $contenido -Encoding ASCII -ErrorAction Stop
ipconfig /flushdns
```

Leer todo el archivo antes de escribir. La tubería directa Get-Content | Set-Content sobre el mismo archivo produjo un error de acceso concurrente en este caso; separar ambas operaciones lo resolvió. Si el archivo contiene caracteres no ASCII, preservar su codificación original en lugar de usar ASCII.

Si persiste el error, revisar atributos y permisos con attrib e icacls; usar resmon.exe > CPU > Identificadores asociados y buscar `\etc\hosts`. No cambiar permisos ni finalizar procesos sin identificar la causa. Un antivirus podría proteger hosts, pero no se demostró participación de Avira.

## Verificación

```powershell
Get-Content $hosts
Resolve-DnsName www.gstatic.com
Test-NetConnection www.gstatic.com -Port 443
curl.exe -I --max-time 15 https://www.gstatic.com/
```

Resultado observado: DNS IPv4/IPv6 normal, TcpTestSucceeded True y HTTP 404. Un ping fallido no invalida una conexión HTTPS correcta. Cerrar y reabrir los navegadores y probar el inicio de sesión. El usuario confirmó que Gmail volvió a funcionar.

Restablecer QUIC a Default si se modificó durante las pruebas y reactivar cualquier protección desactivada. No fue necesario cambiar DNS, reinstalar navegadores ni desinstalar Avira.

## Seguridad y seguimiento

- Ejecutar un análisis completo del antivirus.
- Revisar actividad de seguridad de la cuenta Google y extensiones instaladas.
- Reiniciar y comprobar que las entradas no reaparezcan:

```powershell
Get-Content "$env:SystemRoot\System32\drivers\etc\hosts" |
    Where-Object { $_ -match '^\s*[^#\s]' }
```

- Conservar el respaldo para investigación. Restaurarlo únicamente si se necesita recuperar entradas legítimas: hacerlo completo reintroduciría el fallo.

## Conclusiones y límites

Causa confirmada: resolución local incorrecta de www.gstatic.com por hosts, con fallo de descarga de JavaScript de autenticación. El origen de las entradas no fue identificado. La fecha de modificación anterior era diciembre de 2019, pero no demuestra cuándo se agregaron. Un bloqueador antiguo, software de terceros o malware son hipótesis, no hechos. No hay evidencia de robo de credenciales.

Los fallos de reCAPTCHA son compatibles con el mismo mecanismo porque reCAPTCHA utiliza recursos de gstatic; su recuperación no fue verificada en este caso. Tampoco se estableció la causa del cierre inicial de sesiones.
