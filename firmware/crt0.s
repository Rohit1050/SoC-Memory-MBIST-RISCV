# =============================================================================
# crt0.s — Minimal startup for VeeR EL2 RV32IMC
#
# Linker script layout:
#   .text  → ICCM  0xEE00_0000  (rx)   — ICCM_SADR from el2_param.vh
#   .data  → DCCM  0xF004_0000  (rw), loaded from ICCM
#   .bss   → DCCM  (after .data)
#   _stack_top = 0xF004_0000 + 64K = 0xF005_0000
#
# Startup sequence:
#   1. Set stack pointer to _stack_top
#   2. Copy .data from ICCM load address to DCCM VMA
#   3. Zero .bss
#   4. Call main
#   5. Spin forever if main returns
# =============================================================================

    .section .text.init
    .global  _start
    .type    _start, @function

_start:
    # ── 0. Configure Memory Region Attributes (MRAC CSR 0x7C0) ───────────────
    # Region 4 (0x4000_0000) contains SoC MMIO peripherals: mark as side-effect
    # (bits [9:8] = 2'b10). This ensures unaligned/exact-address 32-bit I/O.
    li   t0, 0x5f555255
    csrw 0x7c0, t0
    fence

    # ── 1. Set stack pointer ─────────────────────────────────────────────────
    la   sp, _stack_top

    # ── 2. Copy .data from ICCM (LMA = _data_load) to DCCM (VMA = _data_start)
    la   a0, _data_load     # source (load address in ICCM)
    la   a1, _data_start    # destination (VMA in DCCM)
    la   a2, _data_end
    beq  a1, a2, .Lbss_init # skip if .data is empty
.Ldata_copy:
    lw   t0, 0(a0)
    sw   t0, 0(a1)
    addi a0, a0, 4
    addi a1, a1, 4
    blt  a1, a2, .Ldata_copy

    # ── 3. Zero .bss ─────────────────────────────────────────────────────────
.Lbss_init:
    la   a0, _bss_start
    la   a1, _bss_end
    beq  a0, a1, .Lcall_main
.Lbss_zero:
    sw   zero, 0(a0)
    addi a0, a0, 4
    blt  a0, a1, .Lbss_zero

    # ── 4. Call main ─────────────────────────────────────────────────────────
.Lcall_main:
    call main

    # ── 5. Spin if main returns ───────────────────────────────────────────────
.Lspin:
    j    .Lspin

    .size _start, . - _start
