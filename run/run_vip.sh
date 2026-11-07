#!/usr/bin/env bash
# =============================================================================
# run/run_vip.sh  —  Compile and simulate UVM VIP testbenches
#
# Usage (from project root):
#   ./run/run_vip.sh <vip>  [-clean] [-gui] [-fsdb] [-compile_only]
#
# VIP targets:
#   uart_vip         — UART_LCR_PARITY, UART_TX_THRE_POLL, UART_TEMT_DRAIN
#   gpio_vip         — GPIO_DIR_WALKING_ONES/ZEROS, OUT_CHECKERBOARD,
#                      OUTPUT_GATING, INPUT_SYNC
#   ecc_status_vip   — ECC_DCCM/ICCM_SINGLE/DOUBLE_BIT, BOOT_NO_SPURIOUS_ECC,
#                      DCCM_MBIST_INDIRECT_SINGLE
#   wdt_vip          — WDT_TIMEOUT_RESET, WDT_STATUS_STICKY, pretimeout IRQ
#   all_vip          — Run all four in sequence
#
# What this script does (for each VIP):
#   1. Sets up the Synopsys toolchain environment
#   2. Runs VCS to compile the RTL DUT + UVM VIP package into a simv binary
#   3. Runs the simv binary with +UVM_TESTNAME to start the UVM test
#
# VCS command breakdown (uart_vip example):
#
#   vcs                                     # Synopsys VCS compiler
#     -full64                               # 64-bit compile
#     -sverilog                             # enable SystemVerilog
#     -timescale=1ns/1ps                    # global timescale
#     +incdir+${VCS_HOME}/etc/uvm-1.2      # UVM header search path
#     ${VCS_HOME}/etc/uvm-1.2/uvm_pkg.sv  # UVM 1.2 base class library
#     -file run/uart_vip.f                  # filelist: RTL + interface + pkg
#     -o build/uart_vip_sim/simv            # output binary
#     -Mdir=build/uart_vip_sim/csrc        # incremental compile cache
#     -l build/uart_vip_sim/compile.log    # compiler log
#
#   ./simv
#     +UVM_TESTNAME=uart_test               # which uvm_test class to run
#     +UVM_VERBOSITY=UVM_MEDIUM             # log level
#     -l build/uart_vip_sim/sim.log        # simulation log
# =============================================================================

set -e

# ---------------------------------------------------------------------------
# 1. Locate project root (script lives in run/)
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PRJ_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# ---------------------------------------------------------------------------
# 2. Tool environment  (already set up by run_ip.sh conventions)
# ---------------------------------------------------------------------------
if ! command -v vcs &>/dev/null; then
    export SNPSLMD_LICENSE_FILE="27021@14.139.1.126"
    export VCS_HOME="/home/student/snps_tools_target/vcs/U-2023.03"
    export VERDI_HOME="/home/student/snps_tools_target/verdi/U-2023.03-SP1"
    export PATH="${VCS_HOME}/bin:${VERDI_HOME}/bin:${PATH}"
fi

if ! command -v vcs &>/dev/null; then
    echo "[ERROR] VCS not found after PATH update. Check VCS_HOME."
    exit 1
fi

UVM_HOME="${VCS_HOME}/etc/uvm-1.2"

# ---------------------------------------------------------------------------
# 3. Parse arguments
# ---------------------------------------------------------------------------
VIP_ARG=""
CLEAN=0
GUI_FLAG=""
FSDB_FLAGS=""
COMPILE_ONLY=0

for arg in "$@"; do
    case "$arg" in
        -clean)        CLEAN=1 ;;
        -gui)          GUI_FLAG="-gui" ;;
        -fsdb)         FSDB_FLAGS="-kdb -debug_access+all" ;;
        -compile_only) COMPILE_ONLY=1 ;;
        -h|--help)
            sed -n '2,30p' "$0"   # print the header comment
            exit 0
            ;;
        *)
            [ -z "$VIP_ARG" ] && VIP_ARG="$arg"
            ;;
    esac
done

if [ -z "$VIP_ARG" ]; then
    echo "[ERROR] No VIP specified."
    echo "Usage: $0 <uart_vip|gpio_vip|ecc_status_vip|wdt_vip|all_vip> [options]"
    exit 1
fi

# ---------------------------------------------------------------------------
# 4. VIP metadata table
# ---------------------------------------------------------------------------
vip_filelist() {
    case "$1" in
        uart_vip)        echo "uart_vip.f" ;;
        gpio_vip)        echo "gpio_vip.f" ;;
        ecc_status_vip)  echo "ecc_status_vip.f" ;;
        wdt_vip)         echo "wdt_vip.f" ;;
        *)               echo "" ;;
    esac
}

vip_testname() {
    case "$1" in
        uart_vip)        echo "uart_test" ;;
        gpio_vip)        echo "gpio_test" ;;
        ecc_status_vip)  echo "ecc_status_test" ;;
        wdt_vip)         echo "wdt_timeout_test" ;;
        *)               echo "" ;;
    esac
}

# ---------------------------------------------------------------------------
# 5. Core compile + simulate function
# ---------------------------------------------------------------------------
run_vip() {
    local vip="$1"
    local flist build_dir simv_bin

    flist="$(vip_filelist "$vip")"
    if [ -z "$flist" ]; then
        echo "[ERROR] Unknown VIP: '$vip'"
        echo "Valid: uart_vip  gpio_vip  ecc_status_vip  wdt_vip"
        return 1
    fi

    local flist_path="${PRJ_DIR}/run/${flist}"
    if [ ! -f "$flist_path" ]; then
        echo "[ERROR] Filelist not found: ${flist_path}"
        return 1
    fi

    build_dir="${PRJ_DIR}/build/${vip}_sim"
    simv_bin="${build_dir}/simv"

    if [ "$CLEAN" -eq 1 ]; then
        echo "[INFO] Cleaning ${build_dir} ..."
        rm -rf "${build_dir}"
    fi
    mkdir -p "${build_dir}"

    # ------------------------------------------------------------------ #
    #  VCS compile command                                                 #
    # ------------------------------------------------------------------ #
    echo ""
    echo "=================================================================="
    echo "  VIP : ${vip}"
    echo "  Step 1/2 — Compiling"
    echo ""
    echo "  vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \\"
    echo "      -file ${flist_path} \\"
    echo "      -o ${simv_bin} \\"
    echo "      -Mdir=${build_dir}/csrc \\"
    echo "      -l ${build_dir}/compile.log"
    echo "=================================================================="

    vcs \
        -full64 \
        -sverilog \
        -ntb_opts uvm-1.2 \
        -timescale=1ns/1ps \
        ${GUI_FLAG} ${FSDB_FLAGS} \
        -file "${flist_path}" \
        -o "${simv_bin}" \
        -Mdir="${build_dir}/csrc" \
        -l "${build_dir}/compile.log"

    echo "[OK] Compile finished. Log: ${build_dir}/compile.log"

    [ "$COMPILE_ONLY" -eq 1 ] && { echo "[INFO] -compile_only set, skipping sim."; return 0; }

    # ------------------------------------------------------------------ #
    #  Simulation command                                                  #
    # ------------------------------------------------------------------ #
    local testname
    testname="$(vip_testname "$vip")"

    echo ""
    echo "  Step 2/2 — Simulating"
    echo ""
    echo "  ${simv_bin} \\"
    echo "      +UVM_TESTNAME=${testname} \\"
    echo "      +UVM_VERBOSITY=UVM_MEDIUM \\"
    echo "      -no_save \\"
    echo "      -l ${build_dir}/sim.log"
    echo "=================================================================="

    set +e
    (cd "${build_dir}" && ./simv \
        +UVM_TESTNAME="${testname}" \
        +UVM_VERBOSITY=UVM_MEDIUM \
        -no_save \
        -l "${build_dir}/sim.log")
    local rc=$?
    set -e

    if [ $rc -eq 0 ]; then
        echo "[PASS] ${vip} simulation completed successfully."
        echo "       Log: ${build_dir}/sim.log"
    else
        echo "[FAIL] ${vip} simulation FAILED (exit ${rc})."
        echo "       Log: ${build_dir}/sim.log"
    fi
    echo ""
    return $rc
}

# ---------------------------------------------------------------------------
# 6. Run one or all VIPs
# ---------------------------------------------------------------------------
if [ "$VIP_ARG" = "all_vip" ]; then
    VIPS=(uart_vip gpio_vip ecc_status_vip wdt_vip)
    PASSED=()
    FAILED=()

    for v in "${VIPS[@]}"; do
        if run_vip "$v"; then
            PASSED+=("$v")
        else
            FAILED+=("$v")
        fi
    done

    echo "======================================================"
    echo " VIP RUN SUMMARY"
    echo " PASSED : ${PASSED[*]:-none}"
    echo " FAILED : ${FAILED[*]:-none}"
    echo "======================================================"
    [ ${#FAILED[@]} -eq 0 ] && exit 0 || exit 1
else
    run_vip "$VIP_ARG"
fi
