# Optimización de Bash en Fedora y Linux

Configuración modular para estaciones científicas. Caso original: Fedora 44, RTX 3060, CUDA 13.0/13.1 y Miniforge con Mamba. Adaptar rutas y versiones a cada equipo.

## Backup y aplicación

```bash
cp -p ~/.bashrc ~/.bashrc.backup.$(date +%Y%m%d_%H%M%S)
mkdir -p ~/.bashrc.d
```

Conservar las definiciones globales de la distribución y los bloques gestionados por instaladores. Cargar los módulos una sola vez, al final de ~/.bashrc, después de Conda y Mamba:

```bash
for rc in "$HOME"/.bashrc.d/*.sh; do
    [[ -f "$rc" ]] && source "$rc"
done
unset rc
```

Eliminar el cargador anterior si existe y trasladar las definiciones duplicadas a los módulos correspondientes. No reemplazar todo el archivo sin revisar las rutas particulares.

## CUDA y PATH

nvidia-smi indica la compatibilidad del driver, no la versión instalada del toolkit. Si nvcc no aparece:

```bash
rpm -qa | grep -E 'cuda-nvcc|cuda-toolkit'
readlink -f /usr/local/cuda
ls -l /usr/local/cuda-*/bin/nvcc
/usr/local/cuda-13.1/bin/nvcc --version
```

Ejecutar como usuario habitual, no como root. En el caso original ya estaban instalados los compiladores 13.0 y 13.1; no era necesario reinstalar el driver.

Archivo ~/.bashrc.d/20-path.sh:

```bash
path_prepend() {
    [[ -d "$1" ]] || return 0
    case ":$PATH:" in
        *":$1:"*) ;;
        *) export PATH="$1:$PATH" ;;
    esac
}
path_prepend "$HOME/bin"
path_prepend "$HOME/.local/bin"
if [[ -x /usr/local/cuda-13.1/bin/nvcc ]]; then
    export CUDA_HOME=/usr/local/cuda-13.1
    export CUDA_PATH="$CUDA_HOME"
    path_prepend "$CUDA_HOME/bin"
fi
```

Si Conda contiene su propio compilador CUDA, revisar la precedencia con type -a nvcc. Para evitar interferencias, no exportar globalmente LD_LIBRARY_PATH para CUDA ni OpenMPI; activar bibliotecas específicas cuando una aplicación lo requiera. Eliminar las exportaciones antiguas y abrir una terminal nueva.

## Conda y Mamba

Mantener intacto el bloque generado por conda init. Después de su marcador final, añadir el hook de Mamba si mamba activate informa que el shell no está inicializado:

```bash
# <<< conda initialize <<<
if [[ -x "$HOME/miniforge3/bin/mamba" ]]; then
    if __mamba_setup="$("$HOME/miniforge3/bin/mamba" shell hook --shell bash)"; then
        eval "$__mamba_setup"
    fi
    unset __mamba_setup
fi
```

Adaptar la ruta si Miniforge fue instalado en otro lugar. No inicializar un segundo root prefix sin necesidad.

```bash
type -t conda
type -t mamba
conda info --base
mamba info
mamba activate md_env
echo "$CONDA_PREFIX"
```

Ambos comandos deben ser funciones y utilizar el prefijo previsto. En el caso original se confirmó /home/juan/miniforge3 y el entorno envs/md_env. También se puede usar conda activate y reservar Mamba para instalar paquetes.

## Prompt con entorno y Git

Desactivar la modificación automática del prompt:

```bash
conda config --set changeps1 false
```

Archivo ~/.bashrc.d/90-prompt.sh:

```bash
export PROMPT_DIRTRIM=3

__conda_prompt() {
    if [[ -n "${CONDA_DEFAULT_ENV:-}" ]]; then
        printf '(%s) ' "$CONDA_DEFAULT_ENV"
    fi
}

__git_prompt() {
    git rev-parse --is-inside-work-tree &>/dev/null || return 0
    local branch dirty=""
    branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) ||
        branch=$(git rev-parse --short HEAD 2>/dev/null) || return 0
    [[ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ]] && dirty="*"
    printf ' [%s%s]' "$branch" "$dirty"
}

PS1='\[\e[1;33m\]$(__conda_prompt)\[\e[1;32m\]\u@\h \[\e[1;34m\]\w\[\e[1;35m\]$(__git_prompt)\[\e[0m\]\n\$ '
```

Ejemplo: (md_env) usuario@fedora ~/proyecto [main*]. El asterisco indica cambios versionados, incluidos los preparados para commit; no detecta archivos nuevos sin seguimiento. En repositorios muy grandes se puede omitir git status para reducir latencia.

## Caso práctico: acortar rutas sin perder el entorno Conda

**Síntoma:** después de redefinir `PS1` para mostrar solo los últimos tres directorios, desaparece el prefijo `(base)` o el nombre del entorno activo.

Ejemplo esperado:

```text
(base) juan@fedora .../informe_llm/20261111_160403_271898/termodinamica_xtb
$
```

**Causa:** reemplazar `PS1` puede eliminar la modificación que Conda había aplicado al prompt. Además, si Conda sigue cambiando `PS1` y un script propio agrega el nombre del entorno, pueden aparecer prefijos duplicados.

### Solución mínima si Conda administra el prompt

Primero probar **sin modificar PS1**:

```bash
export PROMPT_DIRTRIM=3
```

Este ajuste acorta las rutas que `PS1` representa mediante `\\w`, manteniendo normalmente el indicador de Conda. Para persistirlo, agregar `export PROMPT_DIRTRIM=3` al final de `~/.bashrc`. Si `PS1` ya fue sobrescrito, restaurar la definición original o adoptar la opción siguiente.

### Solución con prompt personalizado de dos líneas

La configuración modular de la sección anterior usa `CONDA_DEFAULT_ENV` y una función `__conda_prompt`. En ese caso, deshabilitar la alteración automática del prompt y dejar que el módulo `90-prompt.sh` construya el prefijo:

```bash
conda config --set changeps1 false
```

Ubicar `~/.bashrc.d/90-prompt.sh` **después** de la inicialización de Conda y del hook de Mamba, mediante el cargador del principio de este documento. No definir un segundo `PS1` después de ese cargador.

La función `__conda_prompt` de la sección anterior mantiene visibles `(base)` y otros entornos; `PROMPT_DIRTRIM=3` conserva los tres componentes finales de la ruta. El prompt también puede mostrar la rama Git.

### Comprobación

```bash
printf 'CONDA_DEFAULT_ENV=%s\\n' "${CONDA_DEFAULT_ENV:-}"
printf 'CONDA_PROMPT_MODIFIER=%s\\n' "${CONDA_PROMPT_MODIFIER:-}"
printf 'PROMPT_DIRTRIM=%s\\n' "${PROMPT_DIRTRIM:-}"
declare -p PS1
conda activate base
conda deactivate
```

Verificar el prefijo después de activar y desactivar entornos. `source ~/.bashrc` carga el archivo, pero las modificaciones de Conda en la sesión actual pueden diferir de una terminal nueva: validar también en una nueva sesión interactiva.

**Reversión:** retirar la configuración personalizada y ejecutar `conda config --set changeps1 true` si se desea devolver a Conda el control del prefijo. Restaurar la copia previa de `~/.bashrc` si se cambió su estructura.

## Alias optimizados

Archivo ~/.bashrc.d/30-aliases.sh:

```bash
alias ls='ls --color=auto -hF'
alias ll='ls -lah --group-directories-first'
alias la='ls -A'
alias df='df -h'
alias du='du -h'
alias free='free -h'
alias grep='grep --color=auto'
alias diff='diff --color=auto'
alias ip='ip -color=auto'
alias less='less -R'
alias dd='dd status=progress'
alias cp='cp -i'
alias mv='mv -i'
alias rm='rm -i'
alias wget='wget --no-verbose --show-progress'
alias rcopy='rsync -avh --info=progress2'
alias curlget='curl -fL --progress-bar'
alias ping4='ping -c 4'
alias watchdiff='watch -d'
alias disks='lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS,MODEL'
alias ports='ss -tulpen'
alias failed='systemctl --failed'
alias booterrors='journalctl -b -p err --no-pager'
alias temps='sensors'
alias gpu='nvidia-smi'
alias gpumon='nvidia-smi -l 2'
alias topcpu='ps aux --sort=-%cpu | head -15'
alias topmem='ps aux --sort=-%mem | head -15'
alias gs='git status -sb'
alias gl='git log --oneline --graph --decorate -20'
alias gd='git diff --color=auto'
alias gds='git diff --cached'
alias gb='git branch -avv'
alias envs='conda env list'
alias pipcheck='python -m pip check'
```

No redefinir globalmente rsync con -a, grep con -n, stat con formato fijo, ni curl con -fL: cambian la semántica o la salida. Los alias interactivos no suelen expandirse en scripts independientes. Usar command rm, command dd, etc. para omitir un alias. Los alias de confirmación no sustituyen backups. dd sigue siendo destructivo si se selecciona un dispositivo incorrecto.

## Navegación e historial

Archivo ~/.bashrc.d/40-navigation.sh:

```bash
mkcd() { [[ $# -eq 1 ]] && mkdir -p -- "$1" && cd -- "$1"; }
cdup() {
    local n="${1:-1}" target="" i
    [[ "$n" =~ ^[1-9][0-9]*$ ]] || return 1
    for ((i=0; i<n; i++)); do target+="../"; done
    cd -- "$target"
}
alias ..='cdup 1'
alias ...='cdup 2'
alias ....='cdup 3'
croot() {
    local root
    root=$(git rev-parse --show-toplevel 2>/dev/null) || return 1
    cd -- "$root"
}
shopt -s cdspell checkwinsize globstar
export HISTSIZE=20000 HISTFILESIZE=50000
export HISTCONTROL=ignoredups:ignorespace
export HISTTIMEFORMAT='%F %T '
shopt -s histappend cmdhist
```

El historial puede contener secretos: evitar contraseñas en comandos. Para sincronizar entre sesiones se puede ejecutar history -a y history -n desde PROMPT_COMMAND, preservando los hooks existentes.

## Verificación y reversión

```bash
bash -n ~/.bashrc
for rc in ~/.bashrc.d/*.sh; do bash -n "$rc" || break; done
```

Abrir una terminal nueva y comprobar:

```bash
type -a conda mamba nvcc
nvcc --version
nvidia-smi
mamba activate md_env
echo "$CONDA_PREFIX"
printf '%s\n' "$PATH" | tr ':' '\n' | sort | uniq -d
```

Comprobar el prompt dentro y fuera de un repositorio y después de desactivar el entorno. Para revertir, restaurar la copia de ~/.bashrc y retirar únicamente los módulos añadidos. Si se desea recuperar la gestión automática del prompt, ejecutar conda config --set changeps1 true.

## Referencias oficiales

- Bash: https://www.gnu.org/software/bash/manual/
- Conda: https://docs.conda.io/projects/conda/en/latest/commands/init.html
- Mamba: https://mamba.readthedocs.io/
- CUDA: https://docs.nvidia.com/cuda/cuda-installation-guide-linux/
- Git: https://git-scm.com/docs/git-status

Los fragmentos son una configuración de referencia; verificar en el equipo antes de sustituir configuraciones existentes.
