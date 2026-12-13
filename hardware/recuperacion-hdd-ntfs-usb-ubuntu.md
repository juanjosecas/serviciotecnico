# Recuperación de un HDD USB con NTFS ilegible en Ubuntu

## Alcance y prioridad

Procedimiento **no destructivo** para identificar un HDD externo que Windows informa como **RAW** y que Linux no consigue montar, cuando hay archivos por recuperar y **no se dispone de espacio para una imagen completa**. El objetivo es rescatar primero archivos **activos**, conservando rutas y nombres cuando los metadatos lo permitan. Es un caso de rescate, no de reutilización del disco.

**No ejecutar en el original:** `chkdsk /f`, `ntfsfix` sin `--no-action`, `fsck` reparador, TestDisk `Write` / `Repair MFT` / `Rebuild BS`, formateo, ni pruebas de superficie o SMART extendidas. No recuperar archivos al mismo HDD. Un mensaje automático de `ntfs-3g` recomendando `chkdsk /f` **no** invalida esta precaución.

El procedimiento de recuperación directa tiene más riesgo que trabajar sobre una imagen, especialmente si el disco se deteriora durante la lectura. Para datos irremplazables, valorar detener el uso y recurrir a recuperación profesional.

## Caso documentado (Ubuntu, noviembre de 2026)

| Componente | Resultado observado |
|---|---|
| Dispositivo durante el diagnóstico | `/dev/sda` (puede cambiar en otra sesión) |
| HDD | TOSHIBA MQ01ABD050, 2,5", 5400 rpm, 500 GB |
| Enlace | USB 3.0, puente SAT compatible con SMART |
| Partición | MBR/DOS; `/dev/sda1` tipo 0x07, desde LBA 2048 |
| Identificación | NTFS 3.1, etiqueta `TOSHIBA EXT`, UUID `90DAA583DAA565E6` |
| SMART global | `PASSED`, **no equivale a disco sano** |
| Sectores reasignados (ID 5) | **3104** |
| Sectores pendientes (ID 197) | **1352** |
| Errores ATA registrados | **1966**; ejemplos UNC en LBA 6371998, 6371999 y 70475392 |
| Horas de funcionamiento | 6669 |
| `TestDisk → Advanced → Boot` | Boot sector `OK`, respaldo `OK`, idénticos |
| `TestDisk → List` | Solo muestra `$RECYCLE.BIN` vacío |
| `ntfsfix --no-action` | Comprobaciones básicas de MFT, MFTMirr y boot alternativo completadas |
| `ntfs-3g -o ro` | Falla con `ntfs_pread failed`, `Failed to calculate free MFT records` y `Failed to read NTFS $Bitmap` |
| `ntfsinfo -m` | MFT: LCN 786432; clústeres 4096 B; registro MFT 1024 B; error de E/S al calcular registros libres |
| Destino disponible | SSD interno Ubuntu: **453 GiB** libres; imagen completa de 465,76 GiB **no cabe** |

**Interpretación:** el HDD tiene daño físico confirmado mediante SMART y errores ATA UNC. La tabla MBR y los sectores de arranque NTFS son legibles, pero fallan lecturas de metadatos; la MFT y/o `$Bitmap` podrían estar afectados. La ubicación de algunos errores UNC es próxima al inicio calculado de la MFT, pero eso **no demuestra** que un sector concreto pertenezca a uno de sus tramos. Tampoco `ntfsfix --no-action` verifica íntegramente la MFT. La etiqueta RAW de Windows no prueba por sí sola un MBR corrupto.

Nota sobre logs: un `device offline error` observado tras desconectar una memoria **SanDisk** correspondía a esa memoria, no al Toshiba. El Toshiba sí mostró un `reset SuperSpeed USB device`, por lo que conviene vigilar estabilidad del enlace, cable y alimentación, sin confundir esos eventos con los errores ATA internos.

## 1. Identificar el dispositivo (solo lectura)

**Nunca asumir que el disco seguirá siendo `/dev/sda`.**

```bash
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN,FSTYPE,LABEL,UUID,MOUNTPOINTS
sudo fdisk -l
sudo smartctl --scan-open
```

Confirmar modelo y tamaño antes de cada operación. El disco del sistema de este caso era `/dev/nvme0n1`; no intervenir sobre él salvo como **destino de archivos**.

## 2. Verificar el daño físico y los errores

```bash
sudo apt update
sudo apt install smartmontools ntfs-3g testdisk gddrescue
sudo smartctl -a -d sat /dev/sda
sudo journalctl -k -b --no-pager | grep -Ei 'sda|usb|uas|reset|I/O error|medium error'
```

Si SMART no está disponible mediante SAT, verificar el tipo de puente USB antes de probar otras opciones. No ejecutar tests largos con miles de sectores pendientes.

Para inspeccionar firmas sin borrarlas:

```bash
sudo blkid -p /dev/sda1
sudo wipefs -n /dev/sda1
sudo ntfsfix --no-action /dev/sda1
sudo ntfsinfo -m /dev/sda1
```

Estas consultas son de lectura, pero pueden encontrar sectores dañados y producir errores de E/S.

## 3. Recuperación selectiva recomendada: metadatos NTFS

**Prioridad:** herramienta que reconstruya el árbol de directorios desde los registros NTFS y permita distinguir registros activos de eliminados. En el caso observado, TestDisk abrió la raíz, pero no enumeró los archivos esperados; repetir `List` sin cambios no aporta mucho.

Una opción es [DMDE para Linux](https://dmde.com/es/), que es software de terceros con restricciones en la edición gratuita. Comprobar las condiciones vigentes en el sitio del fabricante.

1. Descargar la versión Linux adecuada desde la web oficial y extraerla en el SSD sano.
2. Ejecutarla con permisos suficientes para leer el dispositivo físico, cuando sea necesario.
3. Elegir el **Toshiba físico de 500 GB**; nunca el SSD interno.
4. Abrir la partición NTFS identificada, **sin escribir ni reparar**.
5. Intentar primero el árbol de directorios y registros encontrados, **sin escaneo completo**.
6. Priorizar entradas activas/existentes cuando la herramienta permita distinguirlas. La clasificación depende de que los metadatos estén legibles.
7. Recuperar archivos importantes **a una carpeta del SSD interno**, en lotes pequeños; verificar apertura, tamaño y contenido.

```bash
mkdir -p "$HOME/recuperacion_toshiba/dmde"
df -h "$HOME"
```

La presencia de una entrada activa no garantiza que sus datos sean legibles. Interrumpir si aparecen desconexiones, ruidos anómalos, errores reiterados o lentitud extrema.

## 4. Alternativa: PhotoRec por firmas

Si no se puede reconstruir un árbol útil de NTFS, PhotoRec identifica contenido por firmas. **No permite garantizar que los archivos recuperados hayan estado activos**: puede devolver eliminados, duplicados y fragmentos; habitualmente pierde nombres y jerarquía de carpetas, y tiene limitaciones con archivos fragmentados.

```bash
sudo apt install testdisk
mkdir -p "$HOME/recuperacion_toshiba/photorec"
sudo photorec /dev/sda
```

En la interfaz:

1. Seleccionar el disco Toshiba y la partición NTFS.
2. En `File Opt`, habilitar solamente las familias de archivos importantes, para reducir salida y esfuerzo posterior de clasificación.
3. Seleccionar `Search` → `Other` (NTFS).
4. `Whole` busca firmas en toda la partición, incluidos espacios libres y contenido eliminado; es la opción viable cuando los metadatos de asignación no son confiables.
5. Seleccionar **como destino** `/home/juan/recuperacion_toshiba/photorec`, nunca `/dev/sda1` ni un directorio del Toshiba.

La exploración completa causa muchas lecturas sobre un HDD dañado. Si los datos son críticos, es preferible evitarla hasta tener una imagen o asistencia especializada.

## 5. Alternativa de preservación: ddrescue si aparece espacio

Una imagen sectorial de este HDD requiere ~500,1 GB (**465,76 GiB**) más espacio para el mapa. En el caso documentado, los **453 GiB** libres no alcanzaban. Si se libera espacio suficiente (más un margen operativo para Ubuntu), conservar primero el disco es una estrategia más segura.

Comprobar otra vez el origen y el destino:

```bash
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN,MOUNTPOINTS
df -h "$HOME"
sudo apt install gddrescue
```

**Solo con espacio suficiente y origen verificado:**

```bash
mkdir -p "$HOME/recuperacion_toshiba"
sudo ddrescue -n /dev/sda "$HOME/recuperacion_toshiba/toshiba.img" "$HOME/recuperacion_toshiba/toshiba.map"
```

El archivo `.map` permite reanudar. No invertir origen/destino. Esta imagen puede consumir casi toda la capacidad libre y no deja necesariamente lugar para extraer archivos.

## 6. Verificación y criterio de cierre

- Confirmar que los archivos rescatados **abren** y contienen datos válidos, no solo que tienen nombre o tamaño.
- Separar **recuperados completos**, **parciales/ilegibles** y **sin localizar**. No interpretar los resultados de PhotoRec como una lista de archivos previamente existentes.
- Cuando terminen los rescates, no seguir utilizando el Toshiba como medio de almacenamiento confiable: los atributos SMART documentan un deterioro avanzado.
- No hay evidencia de reparación exitosa en este caso: la recuperación directa con DMDE/PhotoRec era la **estrategia propuesta**, no una acción ya ejecutada y verificada.

## Referencias

- [GNU ddrescue (GNU)](https://www.gnu.org/software/ddrescue/manual/ddrescue_manual.html)
- [TestDisk / PhotoRec (CGSecurity)](https://www.cgsecurity.org/wiki/TestDisk)
- [PhotoRec paso a paso](https://www.cgsecurity.org/wiki/PhotoRec_Step_By_Step)
- [DMDE](https://dmde.com/es/)
- [smartmontools](https://www.smartmontools.org/)
