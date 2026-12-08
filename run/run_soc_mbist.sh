#!/usr/bin/env bash
# =============================================================================
# run_soc_mbist.sh  —  Run full-SoC simulation with MBIST firmware
#
# This script reuses the already-compiled soc_uart_sim binary (simv is up to
# date) and re-runs it with the MBIST test firmware instead of the UART test.
#
# The MBIST firmware (firmware/test/mbist/mbist.vhx) must already be built.
# Build it with:
#   cd firmware/test/mbist
#   riscv64-unknown-elf-gcc -march=rv32imc_zicsr -mabi=ilp32 -O1 \
#       -ffunction-sections -fdata-sections -nostartfiles -nostdlib \
#       -T ../../link.ld -I . -o mbist.elf ../../crt0.s test_mbist.c
#   riscv64-unknown-elf-objcopy -O ihex mbist.elf mbist.hex
#   python3 ../../../run/ihex2vhx.py --base 0xEE000000 --words 4096 \
#       mbist.hex mbist.vhx
#
# Testbench TCs exercised by MBIST firmware:
#   TC01 — Boot sanity (always)
#   TC02 — GPIO AR transaction (firmware reads GPIO_IN early in main())
#   TC03 — MBIST clean-pass scan (firmware calls MBIST_START=1)
#   TC04 — Double-bit fault injection + timer_tick auto-trigger (RTL-level)
#   TC05 — Single-bit ECC detection + timer_tick auto-trigger (RTL-level)
#   TC06 — WDT pretimeout IRQ routing (RTL-level)
#   TC07 — Timer-tick auto-MBIST (RTL-level, needs prior scan complete)
#   TC08 — UART PASS token (firmware prints test summary via uart_print)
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

FW_VHX="${PRJ_DIR}/firmware/test/mbist/mbist.vhx"
if [ ! -f "${FW_VHX}" ]; then
    echo "[ERROR] MBIST firmware VHX not found: ${FW_VHX}"
    echo "        Build it first — see header comment in this script."
    exit 1
fi

# Check if simv needs to be rebuilt
BUILD_DIR="${PRJ_DIR}/build/soc_uart_sim"
if [ ! -x "${BUILD_DIR}/simv" ]; then
    echo "[INFO] simv not found — compiling from scratch via run_soc_uart.sh..."
    # Compile only; do not run the UART simulation.
    # run_soc_uart.sh does not support --compile-only, so we invoke it and
    # allow it to run once with the UART firmware.  The resulting simv binary
    # is then reused immediately below for the MBIST firmware run.
    bash "${SCRIPT_DIR}/run_soc_uart.sh"
    if [ ! -x "${BUILD_DIR}/simv" ]; then
        echo "[ERROR] Compilation via run_soc_uart.sh did not produce simv. Aborting."
        exit 1
    fi
    echo "[INFO] simv built successfully. Proceeding with MBIST firmware run..."
fi

echo "=================================================================="
echo " Full-SoC MBIST Simulation"
echo " Firmware : ${FW_VHX}"
echo " Simv     : ${BUILD_DIR}/simv"
echo " Sim log  : ${BUILD_DIR}/sim_mbist.log"
echo "=================================================================="

echo "[1/1] Running simulation with MBIST firmware..."
cd "${BUILD_DIR}"
./simv \
    +firmware="${FW_VHX}" \
    +WAVES \
    +VERBOSE \
    -l "${BUILD_DIR}/sim_mbist.log"
SIM_STATUS=$?

echo ""
echo "=== RESULT SUMMARY ==="
grep -E "\[PASS\]|\[FAIL\]|INTEGRATION RESULTS|FAILURE" "${BUILD_DIR}/sim_mbist.log" || true
echo ""

if [ ${SIM_STATUS} -eq 0 ]; then
    echo "[DONE] Simulation finished. Log: ${BUILD_DIR}/sim_mbist.log"
else
    echo "[WARN] Simulation exited with status ${SIM_STATUS}. Check log for details."
fi

echo ""
echo "To open waveforms in Verdi:"
echo "  verdi -dbdir ${BUILD_DIR}/simv.daidir -ssf ${BUILD_DIR}/dump.fsdb &"
