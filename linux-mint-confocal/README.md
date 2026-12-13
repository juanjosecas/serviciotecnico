# Servidor de archivos para microscopio confocal

Linux Mint 22.x (XFCE o Cinnamon) y Windows XP 32 bits. Procedimiento para administrador; operación diaria sin terminal. Validar en hardware antes de producción.

## Red dedicada

Mint: 192.168.50.1/24; XP: 192.168.50.2/24. Sin gateway ni DNS. No modificar la interfaz que controla el microscopio: usar otra tarjeta si es necesario. No habilitar NAT, puente ni reenvío IP. XP debe permanecer aislado de Internet.

En Mint:
```bash
ip -br addr
nmcli device status
lsblk -f
df -h
sudo apt update
sudo apt install -y vsftpd acl ufw
# Sustituir enp3s0 por la interfaz dedicada comprobada.
sudo nmcli con add type ethernet ifname enp3s0 con-name CONFOCAL-XP ipv4.method manual ipv4.addresses 192.168.50.1/24 ipv4.never-default yes ipv6.method disabled
sudo nmcli con up CONFOCAL-XP
sysctl net.ipv4.ip_forward
```
Si existe un perfil en esa interfaz, modificarlo en lugar de duplicarlo. El reenvío debe ser 0. Instalar paquetes antes de desconectar Internet o preparar un repositorio offline de la misma versión.

En XP: Panel de control → Conexiones de red → interfaz dedicada → Propiedades → TCP/IP → IP manual 192.168.50.2, máscara 255.255.255.0, gateway y DNS vacíos. Registrar primero la configuración original con ipconfig /all. Probar ping 192.168.50.1.

## Permisos y FTP

```bash
sudo groupadd -f confocal
sudo adduser confocalftp
sudo usermod -aG confocal confocalftp
sudo usermod -aG confocal "$USER"
sudo install -d -o root -g confocal -m 0750 /srv/confocal
sudo install -d -o confocalftp -g confocal -m 2770 /srv/confocal/{imagenes,intercambio}
sudo setfacl -m d:g:confocal:rwx,d:m::rwx /srv/confocal/{imagenes,intercambio}
sudo cp -a /etc/vsftpd.conf /etc/vsftpd.conf.original
echo confocalftp | sudo tee /etc/vsftpd.user_list
```
Cerrar sesión gráfica y volver a entrar. Los operadores deben pertenecer al grupo confocal. La raíz queda sin escritura; las dos carpetas permiten crear, copiar, renombrar y borrar. No usar chmod 777. Si hay un disco separado, montarlo antes de crear datos.

Reemplazar /etc/vsftpd.conf por:
```ini
listen=YES
listen_ipv6=NO
listen_address=192.168.50.1
anonymous_enable=NO
local_enable=YES
write_enable=YES
local_umask=007
file_open_mode=0666
chroot_local_user=YES
local_root=/srv/confocal
pasv_enable=YES
pasv_address=192.168.50.1
pasv_min_port=40000
pasv_max_port=40010
userlist_enable=YES
userlist_deny=NO
userlist_file=/etc/vsftpd.user_list
xferlog_enable=YES
pam_service_name=vsftpd
secure_chroot_dir=/var/run/vsftpd/empty
```

```bash
sudo systemctl enable --now vsftpd
sudo systemctl restart vsftpd
sudo ufw allow from 192.168.50.2 to 192.168.50.1 port 21 proto tcp
sudo ufw allow from 192.168.50.2 to 192.168.50.1 port 40000:40010 proto tcp
sudo ufw status verbose
sudo systemctl status vsftpd
```
Revisar política y reglas existentes antes de habilitar UFW. FTP transmite credenciales sin cifrar; solo usar en enlace aislado.

## SFTP (preferido si el cliente XP negocia correctamente)

Instalar openssh-server. En una instalación dedicada, configurar ListenAddress 192.168.50.1 y restringir confocalftp mediante un bloque Match User al final de sshd_config:
```text
Match User confocalftp
    ForceCommand internal-sftp -d /imagenes -u 0007
    ChrootDirectory /srv/confocal
    DisableForwarding yes
    PermitTTY no
```
La raíz y todos sus ancestros deben pertenecer a root y no permitir escritura de grupo u otros. Revisar configuración existente, incluidas directivas Include y activación por socket. Ejecutar sudo sshd -t antes de reiniciar ssh; verificar escucha real con ss. Permitir TCP 22 desde XP solamente. No habilitar algoritmos obsoletos para resolver incompatibilidades sin diagnóstico.

## Samba opcional

Solo si se requiere unidad Z:. Instalar samba, detener servicios hasta configurarlos, respaldar smb.conf, ejecutar sudo smbpasswd -a confocalftp. En [global] restringir interfaces a lo y la interfaz dedicada, bind interfaces only = yes, server min protocol = NT1. Probar primero NTLMv2; no habilitar NTLMv1 salvo necesidad comprobada. Agregar:
```ini
[CONFOCAL]
path = /srv/confocal
read only = no
guest ok = no
valid users = confocalftp
force group = confocal
create mask = 0660
force create mode = 0660
directory mask = 2770
force directory mode = 2770
```
Ejecutar testparm -s, habilitar/reiniciar smbd y restringir TCP 445/139 al enlace XP. En XP: Mi PC → Herramientas → Conectar unidad de red → Z: → \\192.168.50.1\CONFOCAL. SMB1 es obsoleto: mantener deshabilitado si no es necesario.

## Clientes XP de 32 bits

- WinSCP portable 6.3.7: candidato para XP SP2 o posterior; verificar requisitos y negociación SFTP en el equipo real. Host 192.168.50.1, puerto 22, usuario confocalftp. Verificar huella SSH con administrador.
- Total Commander 32 bits: FTP integrado, shareware. Modo pasivo, puerto 21.
- FileZilla 3.8.0: alternativa histórica FTP; no usar fuera de la red aislada.
- Explorador XP: ftp://192.168.50.1; soporte de carpetas variable. Cliente cmd ftp: usar binary antes de transferir imágenes.

Descargas: https://winscp.net/eng/docs/requirements ; https://sourceforge.net/projects/winscp/files/WinSCP/ ; https://www.ghisler.com/download.htm ; https://filezilla-project.org/ . Versiones antiguas sin soporte: descargar en máquina moderna, verificar procedencia y transferir offline. Compatibilidad no ensayada.

## Operación diaria

1. Adquirir imágenes en disco local XP; cerrar adquisición.
2. Abrir cliente y sesión CONFOCAL.
3. Crear carpeta AAAA-MM-DD_Proyecto_Muestra dentro de imagenes.
4. Copiar (no mover) archivos y carpetas completas.
5. Verificar cantidad, tamaños y, para datos críticos, hashes.
6. Conservar originales hasta disponer de respaldo independiente.

En Mint, abrir /srv/confocal/imagenes desde Thunar o Nemo. Crear acceso directo en escritorio. Fiji con Bio-Formats permite visualizar formatos de microscopía; verificar formato nativo antes de instalar. https://imagej.net/software/fiji/downloads

## Validación y reversión

Probar control del microscopio, aislamiento XP, subida/descarga, renombrado, borrado de archivos de prueba, permisos cruzados, archivos >2 GB, reinicio y desconexión durante copia. Revisar df -h /srv/confocal y journalctl -u vsftpd. Restaurar configuración original y reiniciar servicio si falla; no borrar datos. Deshabilitar servicios opcionales si no se usan. Mantener backup independiente y probar restauración.

## Automatización

Ver scripts adjuntos. No ejecutan cambios de red en XP ni modifican configuración del microscopio. No incluyen contraseñas. 
