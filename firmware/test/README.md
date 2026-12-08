# Firmware Test Suite

**Location:** `firmware/test/`  
**Target:** VeeR EL2 (RV32IMC), bare-metal  
**Toolchain:** `riscv32-unknown-elf-gcc -march=rv32imc -mabi=ilp32`

---

## Overview

Six self-contained test programs exercise every peripheral in the SoC. Each test is a single `main()` function that runs a series of subtests and reports results over UART using the shared utilities in [`test_common.h`](./test_common.h).

All tests follow the same output format, making pass/fail determination straightforward in both simulation (via `uart_monitor.v`) and on hardware (via a serial terminal):

```
====================================================
  TEST SUITE: <Test Name>
====================================================

[SUBTEST N] <Subtest description>...
  [PASS] <check name>
  [PASS] <check name>
  [FAIL] <check name>  expected=0x00000001 got=0x00000000

====================================================
  TEST SUMMARY REPORT
====================================================
  Total Passed: N
  Total Failed: M
>>> ALL TESTS PASSED SUCCESSFULLY! <<<   (or)
>>> TESTS FAILED — CHECK LOG <<<
```

---

## Test Programs

### MBIST Controller — [`firmware/test/mbist/test_mbist.c`](./mbist/test_mbist.c)

Tests the MBIST Controller IP (`0x4000_3000`).

| Subtest | Description |
|---|---|
| CSR readback | Write and read back `MBIST_ALGO_SEL`, `MBIST_ADDR_START`, `MBIST_ADDR_END` |
| Busy/done handshake | Verify `MBIST_BUSY` asserts on start, `MBIST_DONE` sets on completion |
| W1C on DONE | Write 1 to `MBIST_DONE`; verify it clears |
| Checkerboard — small window | 128-byte window; verify `MBIST_PASS_FAIL = 0` |
| Checkerboard — full DCCM | Full 8 KB window; verify PASS |
| March C- — small window | 128-byte window; verify PASS |
| March C- — full DCCM | Full 8 KB window; verify PASS |

Scan window constants used:

| Constant | Value | Meaning |
|---|---|---|
| `DCCM_BASE` | `0x0008_0000` | Start of DCCM region |
| `MB_END` | `0x0008_1FF8` | End of 8 KB MBIST window |
| `MB_SM_END` | `0x0008_0078` | End of small 128-byte window |
| `ALGO_CB` | `0x0` | Checkerboard algorithm |
| `ALGO_MC` | `0x1` | March C- algorithm |

---

### ECC Monitor — [`firmware/test/ecc/test_ecc.c`](./ecc/test_ecc.c)

Tests the ECC Monitor IP (`0x4000_4000`).

| Subtest | Description |
|---|---|
| Shadow register R/W | Write and read back `ECC_SHADOW_COUNT` and `ECC_SHADOW_THRESH` |
| Event suppression | Assert event while `ECC_ENABLE = 0`; verify `ECC_STATUS` stays clear |
| Correctable-seen flag | Enable monitor; write `ECC_EVENT = 1`; verify `ECC_STATUS[0]` sets |
| MBIST correlation | Start MBIST scan; write `ECC_EVENT = 1` while scan is running; verify `ECC_STATUS[1]` sets and `ECC_SUSPECT_ADDR` latches scan window address |
| W1C on EVENT | Write 1 to `ECC_EVENT`; verify it reads back 0 |

---

### Watchdog Timer — [`firmware/test/watchdog/test_watchdog.c`](./watchdog/test_watchdog.c)

Tests the Watchdog Timer IP (`0x4000_5000`).

| Subtest | Description |
|---|---|
| Enable/disable | Toggle `WDG_ENABLE`; verify countdown starts and stops |
| Load + countdown | Write `WDG_LOAD = N`; verify `WDG_COUNT` decrements each clock |
| Kick (service) | Write `WDG_KICK` before expiry; verify counter reloads and `WDG_STATUS` stays clear |
| Timeout | Let counter reach zero; verify `WDG_STATUS[0]` sets |
| Pre-timeout | Set `WDG_PRETIMEOUT`; verify pre-timeout event before timeout |
| Status W1C | Write 1 to `WDG_STATUS`; verify it clears |

---

### UART — [`firmware/test/uart/test_uart_external.c`](./uart/test_uart_external.c)

Tests the UART IP (`0x4000_0000`). The external test variant (`test_uart_external.c`) is used in simulation with the UART VIP providing the external serial stimulus.

| Subtest | Description |
|---|---|
| Baud divisor | Write `UART_BDIV = 434`; verify baud clock (115 200 bps at 50 MHz) |
| LCR config | Write 8N1 (`LCR = 0x03`); verify register readback |
| TX with THRE poll | Write byte to `UART_THR`; poll `LSR[5]` (THRE) for TX FIFO ready |
| TX complete (TEMT) | Poll `LSR[6]` (TEMT) until shift register drains |
| RX loopback | TX wired to RX in testbench; verify received byte in `UART_RBR` matches sent byte |
| TX FIFO depth | Write 16 bytes consecutively; verify FIFO full without overrun |

---

### GPIO — [`firmware/test/gpio/test_gpio.c`](./gpio/test_gpio.c)

Tests the GPIO IP (`0x4000_2000`).

| Subtest | Description |
|---|---|
| Direction control | Write all-output, all-input, alternating patterns to `GPIO_DIR` |
| Output drive | Write patterns to `GPIO_OUT`; testbench samples `gpio_out` pins |
| Input read | Testbench drives `gpio_in` pins; firmware reads `GPIO_IN` register and verifies |
| Bit-level control | Set and clear individual bits; verify no unintended side effects on adjacent bits |
| Reset state | Verify `GPIO_DIR = 0` (all inputs), `GPIO_OUT = 0` after reset |

---

### System Timer — [`firmware/test/timer/test_timer.c`](./timer/test_timer.c)

Tests the System Timer IP (`0x4000_1000`).

| Subtest | Description |
|---|---|
| Enable/disable | Toggle `TMR_EN`; verify counter starts and freezes |
| Reload value | Write `TMR_RELOAD`; verify counter starts from new value |
| Countdown | Verify `TMR_COUNT` decrements each clock cycle |
| Wrap-around | Let counter reach zero; verify re-arm / interrupt behavior |

---

## Shared Utilities — [`test_common.h`](./test_common.h)

All tests include this header. It defines peripheral base addresses, register offset macros, and test helper functions.

### Peripheral Register Macros

**UART** (`UART_BASE = 0x4000_0000`):
`UART_THR`, `UART_RBR`, `UART_IER`, `UART_BDIV`, `UART_LCR`, `UART_LSR`

**System Timer** (`TIMER_BASE = 0x4000_1000`):
`TMR_EN`, `TMR_RELOAD`, `TMR_COUNT`

**GPIO** (`GPIO_BASE = 0x4000_2000`):
`GPIO_DIR`, `GPIO_OUT`, `GPIO_IN`

**MBIST Controller** (`MBIST_BASE = 0x4000_3000`):
`MBIST_START`, `MBIST_ALGO_SEL`, `MBIST_ADDR_START`, `MBIST_ADDR_END`,
`MBIST_BUSY`, `MBIST_DONE`, `MBIST_PASS_FAIL`, `MBIST_FAULT_ADDR`, `MBIST_FAULT_COUNT`

**ECC Monitor** (`ECC_BASE = 0x4000_4000`):
`ECC_ENABLE`, `ECC_SHADOW_COUNT`, `ECC_SHADOW_THRESH`, `ECC_EVENT`, `ECC_SUSPECT_ADDR`, `ECC_STATUS`

**Watchdog Timer** (`WDT_BASE = 0x4000_5000`):
`WDG_ENABLE`, `WDG_LOAD`, `WDG_KICK`, `WDG_COUNT`, `WDG_STATUS`, `WDG_PRETIMEOUT`

### Helper Functions

| Function | Description |
|---|---|
| `uart_putc(c)` | Blocking single-character TX with THRE poll |
| `uart_print(str)` | Null-terminated string output; `\n` → `\r\n` |
| `uart_print_hex(v)` | Print 32-bit value as `0xXXXXXXXX` |
| `uart_print_dec(v)` | Print 32-bit value as decimal string |
| `report_test(name, pass)` | Print `[PASS]`/`[FAIL]` + name; update global counters |
| `test_header(title)` | Print decorated banner |
| `test_summary()` | Print pass/fail totals and final verdict |
| `mbist_run(algo, start, end)` | Configure + launch MBIST scan |
| `mbist_wait()` | Poll `MBIST_DONE` with timeout |
| `delay(n)` | Spin-loop `nop` delay |

---

## Build

No Makefile is committed yet. Example manual build:

```bash
cd /path/to/SoC-Memory-MBIST-RISCV

riscv32-unknown-elf-gcc \
  -march=rv32imc -mabi=ilp32 \
  -nostartfiles -nostdlib \
  -T firmware/link.ld \
  firmware/crt0.s \
  firmware/test/mbist/test_mbist.c \
  -o test_mbist.elf

# Generate .vhx for simulation ($readmemh)
riscv32-unknown-elf-objcopy -O verilog test_mbist.elf \
  firmware/test/mbist/mbist.vhx

# Generate Intel HEX (alternative)
riscv32-unknown-elf-objcopy -O ihex test_mbist.elf \
  firmware/test/mbist/mbist.hex

# Check memory footprint (must fit: 16 KB ICCM, 8 KB DCCM)
riscv32-unknown-elf-size test_mbist.elf
```

Pre-built `.hex` and `.vhx` files for each test are already committed in the respective subdirectories.

---

## Related

| Item | Location |
|---|---|
| Firmware startup + linker | [`firmware/crt0.s`](../crt0.s), [`firmware/link.ld`](../link.ld) |
| Full firmware documentation | [`firmware/README.md`](../README.md) |
| Unit testbenches | [`tb/`](../../tb/) |
| Full-SoC testbench | [`tb/top/tb_soc_top.sv`](../../tb/top/tb_soc_top.sv) |
| Simulation scripts | [`run/README.md`](../../run/README.md) |
| RTL register maps | [`rtl/README.md`](../../rtl/README.md) |
