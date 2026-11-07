#!/usr/bin/env bash
# =============================================================================
# Run full-SoC simulation with UART firmware and waveform dumping
# =============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PRJ_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
export RV_ROOT="${PRJ_DIR}/rtl/Core/Cores-VeeR-EL2"

# Setup Synopsys tools if not already in PATH
if ! command -v vcs &>/dev/null; then
    export SNPSLMD_LICENSE_FILE="27021@14.139.1.126"
    export VCS_HOME="/home/student/snps_tools_target/vcs/U-2023.03"
    export VERDI_HOME="/home/student/snps_tools_target/verdi/U-2023.03-SP1"
    export PATH="${VCS_HOME}/bin:${VERDI_HOME}/bin:${PATH}"
fi

BUILD_DIR="${PRJ_DIR}/build/soc_uart_sim"
mkdir -p "${BUILD_DIR}"

echo "[1/2] Compiling SoC + UART VIP + UVM..."
vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
    -kdb -debug_access+all \
    +incdir+"${RV_ROOT}/design/include" \
    +incdir+"${PRJ_DIR}/firmware" \
    +incdir+"${PRJ_DIR}/rtl/UART" \
    +incdir+"${PRJ_DIR}/rtl/gpio" \
    +incdir+"${PRJ_DIR}/rtl/system_timer" \
    +incdir+"${PRJ_DIR}/rtl/mbist_controller" \
    +incdir+"${PRJ_DIR}/rtl/ecc_monitor" \
    +incdir+"${PRJ_DIR}/rtl/watchdog_timer" \
    -file "${PRJ_DIR}/run/soc_firmware.f" \
    -o "${BUILD_DIR}/simv" \
    -Mdir="${BUILD_DIR}/csrc" \
    -l "${BUILD_DIR}/compile.log"

echo "[2/2] Running simulation with UART firmware..."
cd "${BUILD_DIR}"
./simv +firmware="${PRJ_DIR}/firmware/test/uart/uart_ext.vhx" +WAVES +VERBOSE -l sim.log

echo "[DONE] Simulation finished! Waveform saved at build/soc_uart_sim/dump.fsdb"
echo ""
echo "To open Verdi with full source code, module browser & waveforms:"
echo "  verdi -dbdir ${BUILD_DIR}/simv.daidir -ssf ${BUILD_DIR}/dump.fsdb &"
