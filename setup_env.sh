#!/bin/bash
set -e

VENV_DIR="gpu4pyscf_env"

# Detect CUDA version
CUDA_MAJOR=""
if command -v nvcc &>/dev/null; then
    CUDA_MAJOR=$(nvcc --version | grep -oP 'release \K[0-9]+')
    echo "Detected CUDA major version: $CUDA_MAJOR"
elif [ -f /usr/local/cuda/version.json ]; then
    CUDA_MAJOR=$(python3 -c "import json; print(json.load(open('/usr/local/cuda/version.json'))['cuda']['version'].split('.')[0])" 2>/dev/null)
    echo "Detected CUDA major version from /usr/local/cuda: $CUDA_MAJOR"
elif ls /opt/apps/cuda/*/bin/nvcc &>/dev/null 2>&1; then
    CUDA_MAJOR=$(ls -d /opt/apps/cuda/*/ 2>/dev/null | sort -V | tail -1 | grep -oP '[0-9]+' | head -1)
    echo "Detected CUDA major version from /opt/apps/cuda: $CUDA_MAJOR"
fi

if [ -z "$CUDA_MAJOR" ]; then
    echo "No CUDA detected. Installing CPU-only packages."
    CUDA_SUFFIX=""
elif [ "$CUDA_MAJOR" -ge 12 ]; then
    CUDA_SUFFIX="cuda12x"
    echo "Using CUDA 12.x packages"
elif [ "$CUDA_MAJOR" -ge 11 ]; then
    CUDA_SUFFIX="cuda11x"
    echo "Using CUDA 11.x packages"
else
    echo "Unsupported CUDA version. Installing CPU-only packages."
    CUDA_SUFFIX=""
fi

# Create virtual environment
echo "Creating virtual environment in $VENV_DIR..."
python3 -m venv "$VENV_DIR"
source "$VENV_DIR/bin/activate"

pip install --upgrade pip

# Install core packages
echo "Installing PySCF and dependencies..."
pip install pyscf==2.12.1 pyscf-dispersion==1.5.0 h5py numpy scipy geometric

if [ -n "$CUDA_SUFFIX" ]; then
    echo "Installing GPU packages..."
    pip install "cupy-${CUDA_SUFFIX}==14.0.1"
    pip install "gpu4pyscf-${CUDA_SUFFIX}==1.5.2"
    pip install "gpu4pyscf-libxc-${CUDA_SUFFIX}==0.5"

    CU_SHORT="${CUDA_MAJOR}"
    pip install "cutensor-cu${CU_SHORT}==2.5.0" || echo "WARNING: cutensor install failed (optional, performance only)"

    # Patch GPU4PySCF for CuPy 14 compatibility
    PYVER=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')
    DF_FILE="$VENV_DIR/lib/python${PYVER}/site-packages/gpu4pyscf/df/df.py"
    if [ -f "$DF_FILE" ]; then
        if grep -q "copy=False" "$DF_FILE"; then
            echo "Applying CuPy 14 compatibility patch to df.py..."
            sed -i "s/cupy\.array(cd_low, order='F', copy=False)/cupy.array(cd_low, order='F', copy=True)/" "$DF_FILE"
            echo "Patch applied."
        else
            echo "Patch already applied or not needed."
        fi
    else
        echo "WARNING: Could not find $DF_FILE to patch."
    fi
fi

echo ""
echo "=============================="
echo "Setup complete!"
echo "Activate with:  source $VENV_DIR/bin/activate"
if [ -n "$CUDA_SUFFIX" ]; then
    echo "GPU support:    YES ($CUDA_SUFFIX)"
else
    echo "GPU support:    NO (CPU only)"
fi
echo "=============================="
