# OpenFOAM v2406 con Docker en Linux

## Requisitos y diagnóstico

Docker instalado y daemon activo:

```bash
sudo systemctl enable --now docker
docker info
```

Si aparece `permission denied` sobre `/var/run/docker.sock`:

```bash
sudo usermod -aG docker "$USER"
newgrp docker
docker info
```

El grupo docker otorga privilegios equivalentes a root. No usar chmod 666 sobre el socket.

## Lanzar el entorno interactivo

Desde el directorio del caso (que contiene 0/, constant/ y system/):

```bash
docker run -it --rm -v "$PWD:/workspace" -w /workspace --entrypoint /bin/bash opencfd/openfoam-default:2406 -c 'source /usr/lib/openfoam/openfoam2406/etc/bashrc && exec bash'
```

La imagen se descarga automáticamente si no existe. Los resultados persisten en el directorio del host. Este comando usa el usuario predeterminado del contenedor (root); los archivos generados pueden quedar con ese propietario.

## Ejecutar el caso dentro del contenedor

```bash
command -v blockMesh
command -v pimpleFoam
ls
cat Allrun
```

Si Allrun prepara la malla y ejecuta el solver, basta con:

```bash
./Allrun
```

Si se desea preparar y verificar la malla por separado y el caso dispone de Allmesh:

```bash
./Allmesh
checkMesh
./Allrun
```

Para casos sin scripts, ejecutar las etapas y el solver que correspondan al caso; no todos utilizan blockMesh o pimpleFoam.

## Seguimiento

Desde otra terminal del host, en el directorio del caso:

```bash
docker ps
ls -lh log.*
tail -f log.pimpleFoam
```

El nombre del log depende del solver y del script. Los directorios temporales contienen los campos calculados.

## Errores frecuentes

### blockMesh: command not found

Cargar el entorno dentro del contenedor:

```bash
source /usr/lib/openfoam/openfoam2406/etc/bashrc
command -v blockMesh
```

### Entry 'pFinal' not found

En un caso pimpleFoam que ya tiene un solver p, agregar dentro del bloque solvers de system/fvSolution:

```cpp
pFinal
{
    $p;
    relTol 0;
}
```

Reutiliza la configuración de p y desactiva la tolerancia relativa en la corrección final. No garantiza por sí solo la estabilidad de la simulación.

## Limpieza y salida

Inspeccionar Allclean antes de ejecutarlo: puede eliminar mallas y resultados.

```bash
cat Allclean
# Solo si se desea eliminar los resultados:
./Allclean
exit
```

## Referencia

- [Casos del manual OpenFOAM](https://github.com/juanjosecas/openFOAM-manual)

La ruta de bashrc y la disponibilidad de blockMesh y pimpleFoam se comprobaron en la imagen v2406. La simulación completa no fue validada en esta consulta.
