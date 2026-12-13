# Entorno CFD incremental con Mamba, Python 3.12 y JAX

## Incidente
Mamba abortó durante la resolución del YAML original con:
```text
solver_addrule: Assertion `!p2 && d > 0' failed.
```
Es un fallo interno de libsolv, no una incompatibilidad demostrada. El YAML combinaba VTK, OpenCV, GDAL, Numba, Jupyter y otros paquetes sin versiones fijadas, con Python 3.11. El bloque pip (PhiFlow y JAX CUDA 13) se ejecuta después de la resolución Conda.

## Diagnóstico
```bash
conda --version
mamba --version
conda list -n base | grep -E '^(conda|mamba|libmamba|libsolv)'
conda clean --index-cache -y
conda env create -f environment.yml --solver classic --dry-run
```
Si el solver clásico funciona, puede utilizarse para crear el entorno. No reinstalar Miniforge sin evidencia.

## Instalación incremental
Ejecutar cada bloque por separado y detenerse ante cualquier fallo. Si cfd-env ya existe, inspeccionarlo antes de crear otro. Python 3.12 se mantiene explícitamente en cada transacción. NumPy 2.x es una restricción inicial opcional, no un requisito demostrado.
```bash
mamba create -n cfd-env --override-channels -c conda-forge --strict-channel-priority python=3.12 pip
mamba activate cfd-env
mamba install --override-channels -c conda-forge python=3.12 'numpy>=2,<3' scipy pandas numba sympy h5py
mamba install --override-channels -c conda-forge python=3.12 matplotlib seaborn plotly pillow imageio
mamba install --override-channels -c conda-forge python=3.12 ffmpeg imageio-ffmpeg opencv scikit-image
mamba install --override-channels -c conda-forge python=3.12 shapely trimesh meshio
mamba install --override-channels -c conda-forge python=3.12 pyvista vtk
mamba install --override-channels -c conda-forge python=3.12 geopandas pyproj rasterio pyogrio
mamba install --override-channels -c conda-forge python=3.12 osmnx contextily
mamba install --override-channels -c conda-forge python=3.12 jupyterlab notebook ipykernel ipywidgets ipympl
mamba install --override-channels -c conda-forge python=3.12 trame trame-vtk trame-vuetify
mamba install --override-channels -c conda-forge python=3.12 tqdm requests pyyaml psutil
```
Revisar las transacciones antes de confirmarlas. Si un bloque falla, probar paquetes individuales o el solver clásico. Instalar pip al final:
```bash
nvidia-smi
python -m pip install phiflow 'jax[cuda13]'
python -m pip check
python -c 'import jax; print(jax.__version__, jax.devices())'
python -c "from phi.jax.flow import *; print('PhiFlow JAX OK')"
```
Para una instalación exclusivamente CPU, usar jax sin el extra cuda13 en un entorno separado. Verificar compatibilidad de GPU, driver y wheels antes de instalar CUDA.

## Verificación integral
```python
import importlib
modules = "numpy scipy pandas numba sympy h5py matplotlib seaborn plotly pyvista vtk imageio imageio_ffmpeg PIL skimage cv2 shapely trimesh meshio geopandas pyproj rasterio osmnx contextily pyogrio jupyterlab notebook ipykernel ipywidgets ipympl trame trame_vtk trame_vuetify tqdm requests yaml psutil jax phi".split()
failed = []
for name in modules:
    try:
        module = importlib.import_module(name)
        print("OK", name, getattr(module, "__version__", ""))
    except Exception as exc:
        failed.append(name)
        print("ERROR", name, exc)
raise SystemExit(bool(failed))
```
Ejecutar además una simulación pequeña con el backend deseado; importar módulos no demuestra funcionamiento numérico ni aceleración GPU.

## Reproducibilidad
```bash
conda env export --no-builds > environment-resolved.yml
conda env export --from-history > environment-minimal.yml
conda list --explicit > conda-linux-64.lock
python -m pip freeze > pip-freeze.txt
```
Eliminar rutas prefix locales de los YAML antes de distribuirlos. El lock explícito solo cubre Conda; pip freeze es un inventario, no un lock completo. Reincorporar las dependencias pip al YAML mínimo.

Estado: procedimiento propuesto a partir del incidente; no se certifica que todos los bloques resuelvan en cualquier fecha o plataforma.
