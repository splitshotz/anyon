# shellcheck shell=bash
# source me: build environment for the engine (everything private to ~/.local/share/anyon)
export ANYON_HOME=${ANYON_HOME:-$HOME/.local/share/anyon}
_B=$ANYON_HOME/buildtools; _R=$ANYON_HOME/runtime/1
export PATH=$_B/usr/lib/llvm21/bin:$_B/usr/bin:$PATH
export LD_LIBRARY_PATH=$_B/usr/lib:$_B/usr/lib/llvm21/lib:$_R/lib
export CMAKE_LIBRARY_PATH=$_R/lib CMAKE_INCLUDE_PATH=$_R/x/usr/include PKG_CONFIG_PATH=$_R/pc
