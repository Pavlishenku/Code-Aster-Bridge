# AsterBridge: environment for building code_aster with the prerequisites of
# the pixi environment (pixi.toml, conda-forge). Used through
#   pixi run env ASTER_CONFIG=$PWD/env.d/asterbridge_pixi.sh ./waf_mpi configure ...
if [ -z "${CONDA_PREFIX}" ]; then
    echo "CONDA_PREFIX not set: run through 'pixi run' or 'pixi shell'."
    return 1
fi
export DEVTOOLS_COMPUTER_ID=asterbridge_pixi
export ASTER_BUILD=mpi
export ENABLE_MPI=1
export CC=mpicc CXX=mpicxx FC=mpif90 F90=mpif90
export INCLUDES="${CONDA_PREFIX}/include"
export LIBPATH="${CONDA_PREFIX}/lib"
export INCLUDES_BOOST="${CONDA_PREFIX}/include"
export TFELHOME="${CONDA_PREFIX}"
export LD_LIBRARY_PATH="${CONDA_PREFIX}/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
