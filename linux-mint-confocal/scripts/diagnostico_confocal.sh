#!/usr/bin/env bash
date
ip -br addr
ip route
sysctl net.ipv4.ip_forward
systemctl is-active vsftpd ssh smbd
sudo ss -lntp
df -h /srv/confocal
getfacl -p /srv/confocal/imagenes
sudo ufw status verbose
ping -c 2 -W 2 192.168.50.2
