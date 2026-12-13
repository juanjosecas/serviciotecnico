# Migración de Miniforge3 a otro disco Linux

Caso original: Fedora, /home/juan/miniforge3 (71 GiB), SSD secundario ext4 /mnt/data2 y HDD ext4 /mnt/data1. Adaptar rutas al equipo. Se eligió trasladar toda la instalación al SSD secundario para preservar hardlinks y rendimiento.

## Diagnóstico
```bash
du -sh ~/miniforge3 ~/.cache/pip ~/.cache/uv
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS,MODEL
df -h /home /mnt/data1 /mnt/data2
findmnt /mnt/data2
conda env list
conda config --show envs_dirs pkgs_dirs
```
Verificar montaje persistente, espacio, permisos y ausencia de noexec. Usar un directorio privado. Cerrar Jupyter, IDE y procesos que utilicen Conda; desactivar todos los entornos. No continuar si existe un destino o backup previo sin revisar.

## Copia y cambio de ruta
```bash
mkdir -p /mnt/data2/juan
chmod 700 /mnt/data2/juan
rsync -aHAXS --info=progress2 ~/miniforge3/ /mnt/data2/juan/miniforge3/
rsync -aHAXScn --delete --itemize-changes ~/miniforge3/ /mnt/data2/juan/miniforge3/
```
Solo si ambas operaciones terminan correctamente y la comparación no muestra diferencias:
```bash
mv ~/miniforge3 ~/miniforge3.backup
ln -s /mnt/data2/juan/miniforge3 ~/miniforge3
```
Abrir otra terminal y comprobar:
```bash
conda info
mamba info
conda env list
for env in base md_env ml_env pharmatoxai-gpu yolo; do
    conda run -n "$env" python -c 'import sys; print(sys.executable, sys.version)'
done
```
Probar también las aplicaciones y bibliotecas reales (Torch/CUDA, RDKit, OpenMM). Los enlaces simbólicos conservan la ruta lógica, pero algunos programas pueden resolver la ruta física. Mantener el backup hasta verificar incluso después de reiniciar.

## Cachés regenerables
Crear /mnt/data1/juan/cache/{pip,uv} y proteger el directorio privado. Agregar a ~/.bashrc:
```bash
export PIP_CACHE_DIR=/mnt/data1/juan/cache/pip
export UV_CACHE_DIR=/mnt/data1/juan/cache/uv
```
Abrir otra terminal, verificar con python -m pip cache dir y uv cache dir. Solo entonces, sin procesos activos, eliminar las antiguas cachés ~/.cache/pip y ~/.cache/uv si son prescindibles. No eliminar el backup de Miniforge hasta completar todas las pruebas.

## Reversión
Cerrar procesos y desactivar Conda. Si ~/miniforge3 es efectivamente el enlace creado y existe el backup:
```bash
unlink ~/miniforge3
mv ~/miniforge3.backup ~/miniforge3
```
El ahorro físico puede diferir de du por compresión Btrfs y hardlinks. No se ha demostrado que la migración sea causa de los fallos posteriores de libsolv.
