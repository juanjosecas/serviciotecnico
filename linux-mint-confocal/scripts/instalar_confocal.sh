#!/usr/bin/env bash
set -euo pipefail
[[ $EUID == 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
ip -4 -o addr show | grep -F '192.168.50.1/24' >/dev/null || { echo "Configurar IP dedicada primero"; exit 1; }
[[ $(sysctl -n net.ipv4.ip_forward) == 0 ]] || { echo "Revisar reenvio IP"; exit 1; }
apt-get update
apt-get install -y vsftpd acl ufw
getent group confocal >/dev/null || groupadd confocal
id confocalftp >/dev/null 2>&1 || adduser --disabled-password --gecos "" confocalftp
usermod -aG confocal confocalftp
install -d -o root -g confocal -m 0750 /srv/confocal
install -d -o confocalftp -g confocal -m 2770 /srv/confocal/{imagenes,intercambio}
setfacl -m d:g:confocal:rwx,d:m::rwx /srv/confocal/{imagenes,intercambio}
cp -a /etc/vsftpd.conf "/etc/vsftpd.conf.bak.$(date +%Y%m%d%H%M%S)"
printf 'confocalftp\n' >/etc/vsftpd.user_list
cat >/etc/vsftpd.conf <<'EOF'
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
EOF
systemctl enable vsftpd
systemctl restart vsftpd
ufw allow from 192.168.50.2 to 192.168.50.1 port 21 proto tcp
ufw allow from 192.168.50.2 to 192.168.50.1 port 40000:40010 proto tcp
ufw status verbose
echo "Asignar contraseña: sudo passwd confocalftp"
echo "Agregar operador: sudo usermod -aG confocal NOMBRE_USUARIO"
echo "Revisar firewall antes de habilitarlo."
