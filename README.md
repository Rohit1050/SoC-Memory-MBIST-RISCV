# RISC-V SoC with Memory MBIST and ECC Fault Detection

[![Language: SystemVerilog/Verilog](https://img.shields.io/badge/RTL-SystemVerilog%20%7C%20Verilog--2005-blue)](#)
[![Core: VeeR EL2](https://img.shields.io/badge/Core-CHIPS%20Alliance%20VeeR%20EL2%20RV32IMC-green)](https://github.com/chipsalliance/Cores-VeeR-EL2)
[![Bus: AMBA AXI4](https://img.shields.io/badge/Bus-AMBA%20AXI4%20%7C%20AXI4--Lite-orange)](#)
[![Firmware: RV32IMC Bare-Metal C](https://img.shields.io/badge/Firmware-RV32IMC%20Bare--Metal%20C-lightgrey)](#)
[![Simulator: Synopsys VCS](https://img.shields.io/badge/Simulator-Synopsys%20VCS-red)](#)
[![Verification: UVM](https://img.shields.io/badge/Verification-UVM%20VIPs-purple)](#)

A RISC-V SoC built around the [CHIPS Alliance VeeR EL2](https://github.com/chipsalliance/Cores-VeeR-EL2) core (RV32IMC) that autonomously tests its own DCCM for structural memory faults and correlates the results with the core's native SECDED ECC activity — without external test equipment.

---

## Table of Contents

1. [Project Overview](#1-project-overview)
2. [Key Features](#2-key-features)
3. [System Architecture](#3-system-architecture)
4. [Memory Map](#4-memory-map)
5. [Technology Stack](#5-technology-stack)
6. [Quick Navigation](#6-quick-navigation)
7. [Repository Structure](#7-repository-structure)
8. [RTL Modules](#8-rtl-modules)
9. [Memory Architecture and MBIST](#9-memory-architecture-and-mbist)
10. [VeeR EL2 Core Integration](#10-veer-el2-core-integration)
11. [Firmware and Software](#11-firmware-and-software)
12. [Simulation and Verification](#12-simulation-and-verification)
13. [UVM Verification IPs](#13-uvm-verification-ips)
14. [Known Limitations and Future Work](#14-known-limitations-and-future-work)
15. [References](#15-references)

---

## 1. Project Overview

Embedded memories are among the most defect-prone structures in a modern SoC. Once a device is deployed in the field, conventional logic scan chains cannot verify them. The VeeR EL2 core's DCCM has native SECDED (Single-Error Correcting, Double-Error Detecting) ECC with in-line correction of single-bit errors, but per the core's reference manual, **no address is recorded for individual correctable errors — only a running count**. This makes it impossible to distinguish a transient soft error from a developing hard fault at a specific cell.

This project solves both problems with three custom IPs alongside the VeeR EL2 core:

| IP | Function |
|---|---|
| **MBIST Controller** | Runs Checkerboard and March C- test algorithms against DCCM via the core's DMA Slave Port, independent of CPU load/store traffic |
| **ECC Monitor** | A firmware-fed shadow of the core's `mdccmect` correctable-error counter, correlated against the active MBIST scan window to localize suspect addresses |
| **Watchdog Timer** | Supervises firmware liveness and forces a system reset if a self-test scan or firmware loop hangs |

Results are reported over **UART** and indicated via **GPIO** LEDs, with a **System Timer** driving periodic, autonomous self-test scheduling.

---

## 2. Key Features

- **Autonomous MBIST** — Checkerboard and March C- algorithms exercise DCCM cells through the core's AXI4 DMA Slave Port without halting normal CPU operation
- **Dual-mode fault detection** — Double-bit / address-decode faults detected directly via `RRESP = SLVERR`; single-bit faults inferred from `mdccmect` counter rise during a known scan window
- **Fully AXI4 / AXI4-Lite interconnect** — Eliminates the write-idle-cycle penalty of AHB-Lite documented in the VeeR EL2 PRM errata
- **Non-intrusive ECC monitoring** — ECC Monitor is a passive observer with zero impact on MBIST or Watchdog paths; removable without logic changes
- **Bare-metal firmware** — Six self-contained test programs in RV32IMC C, covering every peripheral
- **Four UVM VIPs** — Independently reusable UVM agents for UART, GPIO, ECC Status, and Watchdog Timeout interfaces
- **Six unit testbenches** — One per custom IP, all sharing a common AXI4-Lite BFM master
- **Full-SoC integration testbench** — Behavioral ICCM/DCCM models loaded via `$readmemh` from firmware `.vhx` files

---

## 3. System Architecture

```
                    ┌───────────────────────────────┐
                    │      VeeR EL2 (RV32IMC)        │
                    │   IFU ──AXI4(64b)──► s00       │
                    │   LSU ──AXI4(64b)──► s01       │
                    │   Debug─AXI4(64b)──► s02       │
                    │   DMA Slave Port ◄── m00        │
                    └───────────────┬───────────────-┘
                                    │
                    ┌───────────────▼───────────────-┐
                    │   AXI4 Crossbar (4M × 7S)       │
                    │   axi_interconnect_wrap_4x7     │
                    │   DATA=64b, ADDR=32b, ID=4b     │
                    └───────────────┬────────────────┘
                                    │ m01–m06 (via AXI4→AXI4-Lite bridge)
        ┌──────────┬────────────┬───┴────────┬──────────┬───────────┐
        ▼          ▼            ▼            ▼          ▼           ▼
    ┌────────┐ ┌────────┐ ┌────────┐ ┌──────────┐ ┌────────┐ ┌────────┐
    │  UART  │ │  Sys   │ │  GPIO  │ │  MBIST   │ │  ECC   │ │  WDT   │
    │        │ │ Timer  │ │  8-bit │ │  Ctrl    │ │  Mon   │ │        │
    └────────┘ └────────┘ └────────┘ └────┬─────┘ └────────┘ └────────┘
    0x4000_0000 0x4000_1000 0x4000_2000  │       0x4000_4000 0x4000_5000
                                      0x4000_3000
                                          │
                                          │ AXI4 DMA master (64b) → s03
                                          ▼
                              ┌───────────────────────┐
                              │  VeeR EL2 DMA Slave   │
                              │  Port → DCCM / ICCM   │
                              └───────────────────────┘
```

**Signal paths:**
- VeeR EL2 IFU, LSU, and Debug masters feed the crossbar as slave ports s00–s02
- The MBIST DMA master feeds the crossbar as slave port s03; the crossbar routes it to m00, which connects to the core's DMA Slave Port, giving the MBIST engine direct access to DCCM
- CPU firmware accesses peripherals at `0x4000_xxxx` through the crossbar master ports m01–m06, through the AXI4→AXI4-Lite bridge, to the peripheral AXI4-Lite slave ports
- Two PIC interrupts are wired: `extintsrc_req[1]` = MBIST done, `extintsrc_req[2]` = WDT pre-timeout

```mermaid
graph TD
    subgraph CPU["VeeR EL2 Core (RV32IMC)"]
        IFU["IFU (AXI4 Master)"]
        LSU["LSU (AXI4 Master)"]
        DBG["Debug (AXI4 Master)"]
        DMA["DMA Slave Port"]
    end

    subgraph XB["AXI4 Crossbar — axi_interconnect_wrap_4x7"]
        S00["s00"] 
        S01["s01"]
        S02["s02"]
        S03["s03 ← MBIST DMA"]
        M00["m00 → DMA Slave"]
        M01["m01 → UART"]
        M02["m02 → SysTimer"]
        M03["m03 → GPIO"]
        M04["m04 → MBIST CSR"]
        M05["m05 → ECC Mon"]
        M06["m06 → WDT"]
    end

    subgraph MBIST_IP["MBIST Controller"]
        CSR["AXI4-Lite CSR Slave"]
        ALG["Algorithm Engine"]
        DMA_M["AXI4 DMA Master (64b)"]
    end

    IFU --> S00
    LSU --> S01
    DBG --> S02
    DMA_M --> S03
    M00 --> DMA
    M04 --> CSR
    ALG --> DMA_M
    CSR --> ALG
```

---

## 4. Memory Map

| Base Address | Size | Block | Access Path |
|---|---|---|---|
| `0xEE00_0000` | 64 KB | ICCM (instruction memory) | DMA Slave Port |
| `0xF004_0000` | 64 KB | DCCM (data memory, SECDED ECC) | DMA Slave Port |
| `0x4000_0000` | 4 KB | UART | AXI4-Lite via crossbar m01 |
| `0x4000_1000` | 4 KB | System Timer | AXI4-Lite via crossbar m02 |
| `0x4000_2000` | 4 KB | GPIO | AXI4-Lite via crossbar m03 |
| `0x4000_3000` | 4 KB | MBIST Controller (CSR) | AXI4-Lite via crossbar m04 |
| `0x4000_4000` | 4 KB | ECC Monitor | AXI4-Lite via crossbar m05 |
| `0x4000_5000` | 4 KB | Watchdog Timer | AXI4-Lite via crossbar m06 |

> ICCM and DCCM addresses come from `el2_param.vh`: `ICCM_REGION=0x0E` → `ICCM_SADR=0xEE00_0000`, `DCCM_REGION=0x0F` → `DCCM_SADR=0xF004_0000`. Confirmed by `firmware/link.ld` origins and by the reset vector `rst_vec = 31'h7700_0000` = `0xEE00_0000 >> 1` in `soc_core_integration.sv`. The linker places `.data`/`.bss` at DCCM base `0xF004_0000`; stack top is `0xF005_0000`.

Full register maps for all IPs: [`doc/01_design_decisions_and_ip_specs.md`](./doc/01_design_decisions_and_ip_specs.md)

---

## 5. Technology Stack

| Category | Tool / Technology |
|---|---|
| RTL Language | SystemVerilog (top), Verilog-2005 (IPs) |
| Processor Core | [CHIPS Alliance VeeR EL2](https://github.com/chipsalliance/Cores-VeeR-EL2) (RV32IMC) |
| Bus Standard | AMBA AXI4 (64-bit) / AXI4-Lite (32-bit) |
| Verification | UVM (IEEE 1800.2), Synopsys VCS |
| Firmware Toolchain | `riscv32-unknown-elf-gcc` (`-march=rv32imc -mabi=ilp32`) |
| Waveform Viewer | Synopsys Verdi / DVE |
| ISS | WD Whisper (`firmware/whisper.json`) |
| Synthesis (target) | Yosys / Synopsys DC / Cadence Genus |

---

## 6. Quick Navigation

| Area | Link |
|---|---|
| **RTL — All IPs** | [`rtl/`](./rtl/) |
| **SoC Top Integration** | [`rtl/top/soc_core_integration.sv`](./rtl/top/soc_core_integration.sv) |
| **AXI4 Crossbar** | [`rtl/interconnect/`](./rtl/interconnect/) |
| **MBIST Controller** | [`rtl/mbist_controller/`](./rtl/mbist_controller/) |
| **ECC Monitor** | [`rtl/ecc_monitor/`](./rtl/ecc_monitor/) |
| **Watchdog Timer** | [`rtl/watchdog_timer/`](./rtl/watchdog_timer/) |
| **System Timer** | [`rtl/system_timer/`](./rtl/system_timer/) |
| **UART** | [`rtl/UART/`](./rtl/UART/) |
| **GPIO** | [`rtl/gpio/`](./rtl/gpio/) |
| **VeeR EL2 Core** | [`rtl/Core/Cores-VeeR-EL2/`](./rtl/Core/Cores-VeeR-EL2/) |
| **Firmware** | [`firmware/`](./firmware/) |
| **Firmware Tests** | [`firmware/test/`](./firmware/test/) |
| **Testbenches** | [`tb/`](./tb/) |
| **UVM VIPs** | [`VIPs/`](./VIPs/) |
| **Simulation Scripts** | [`run/`](./run/) |
| **Documentation** | [`doc/`](./doc/) |

---

## 7. Repository Structure

```
SoC-Memory-MBIST-RISCV/
├── rtl/                                    RTL sources
│   ├── top/
│   │   └── soc_core_integration.sv         SoC top-level integration
│   ├── Core/
│   │   └── Cores-VeeR-EL2/                 VeeR EL2 core (upstream submodule)
│   ├── interconnect/
│   │   └── rtl/                            AXI4 crossbar + bridge RTL
│   ├── mbist_controller/                   MBIST Controller IP
│   ├── ecc_monitor/                        ECC Monitor IP
│   ├── watchdog_timer/                     Watchdog Timer IP
│   ├── system_timer/                       System Timer IP
│   ├── UART/                               UART IP
│   └── gpio/                               GPIO IP
├── firmware/                               Bare-metal RV32IMC firmware
│   ├── crt0.s                              Startup (stack, .data, .bss, main)
│   ├── link.ld                             Linker script (ICCM + DCCM)
│   ├── defines.h                           Peripheral register macros
│   └── test/                               Per-peripheral test programs
│       ├── mbist/                          MBIST tests
│       ├── ecc/                            ECC Monitor tests
│       ├── watchdog/                       Watchdog tests
│       ├── uart/                           UART tests
│       ├── gpio/                           GPIO tests
│       └── timer/                          System Timer tests
├── tb/                                     Testbenches
│   ├── common/axil_bfm_master.v            Shared AXI4-Lite BFM
│   ├── mbist_controller/                   MBIST unit TB
│   ├── ecc_monitor/                        ECC Monitor unit TB
│   ├── watchdog_timer/                     Watchdog unit TB
│   ├── system_timer/                       System Timer unit TB
│   ├── uart/                               UART unit TB
│   ├── gpio/                               GPIO unit TB
│   └── top/                                Full-SoC integration TB
│       ├── tb_soc_top.sv / .v              SoC top testbench
│       ├── dccm_behavioral_model.v         DCCM behavioral model (SECDED)
│       ├── iccm_behavioral_model.v         ICCM behavioral model
│       └── uart_monitor.v                  UART TX serial decoder
├── VIPs/                                   UVM Verification IPs
│   ├── uart_vip/uart_uvm_tb/               UART UVM agent + TB
│   ├── gpio_vip/gpio_uvm_tb/               GPIO UVM agent + TB
│   ├── ecc_status_vip/ecc_status_uvm_tb/   ECC Status UVM agent + TB
│   └── wdt_timeout_vip/wdt_timeout_uvm_tb/ WDT Timeout UVM agent + TB
├── doc/                                    Architecture docs + register specs
│   ├── HC_Project_Complete_Documentation_v3.pdf
│   ├── 01_design_decisions_and_ip_specs.md
│   ├── mbist_controller.md
│   ├── ecc_monitor.md
│   ├── watchdog_timer.md
│   └── memory_map_soc - Sheet1.pdf
├── run/                                    Simulation scripts + file lists
└── README.md
```

---

## 8. RTL Modules

### Top Level

| File | Description |
|---|---|
| [`rtl/top/soc_core_integration.sv`](./rtl/top/soc_core_integration.sv) | Wires VeeR EL2 (IFU/LSU/Debug → s00–s02), MBIST DMA master (→ s03), crossbar m00 → DMA Slave Port. Peripheral ports m01–m06 are outputs of this module. IRQ wiring: `extintsrc_req[1]` = MBIST done, `[2]` = WDT pre-timeout. |

### Interconnect

> See [`rtl/interconnect/`](./rtl/interconnect/) — [`README`](./rtl/interconnect/README.md)

| File | Description |
|---|---|
| [`rtl/interconnect/rtl/axi_interconnect_wrap_4x7.v`](./rtl/interconnect/rtl/axi_interconnect_wrap_4_11.v) | 4-master × 7-slave crossbar wrapper. `DATA=64`, `ADDR=32`, `ID=4`. Master addresses: m00=`0xE000_0000`/512 MB, m01–m06=4 KB each at `0x4000_x000`. |
| [`rtl/interconnect/rtl/axi_interconnect.v`](./rtl/interconnect/rtl/axi_interconnect.v) | Parameterized crossbar core. |
| [`rtl/interconnect/rtl/axi4_to_axil_bridge.v`](./rtl/interconnect/rtl/axi4_to_axil_bridge.v) | AXI4 (64-bit) → AXI4-Lite (32-bit) protocol and width bridge. |
| [`rtl/interconnect/rtl/arbiter.v`](./rtl/interconnect/rtl/arbiter.v) | Round-robin arbiter. |
| [`rtl/interconnect/rtl/priority_encoder.v`](./rtl/interconnect/rtl/priority_encoder.v) | Priority encoder utility. |

### MBIST Controller

> See [`rtl/mbist_controller/`](./rtl/mbist_controller/) — [`doc/mbist_controller.md`](./doc/mbist_controller.md)

| File | Description |
|---|---|
| [`rtl/mbist_controller/axil_mbist_ctrl_top.v`](./rtl/mbist_controller/axil_mbist_ctrl_top.v) | AXI4-Lite CSR slave. 9 registers: START, ALGO_SEL, ADDR_START, ADDR_END, BUSY (RO), DONE (W1C), PASS_FAIL (RO), FAULT_ADDR (RO), FAULT_COUNT (RO). |
| [`rtl/mbist_controller/mbist_algo_engine.v`](./rtl/mbist_controller/mbist_algo_engine.v) | Checkerboard and March C- algorithm FSM. Generates write/read sequences across the configured DCCM window. |
| [`rtl/mbist_controller/mbist_dma_master.v`](./rtl/mbist_controller/mbist_dma_master.v) | 64-bit AXI4 DMA master. Executes write and read bursts into DCCM via the core's DMA Slave Port (crossbar s03 → m00). |
| [`rtl/mbist_controller/axil_mbist_defines.vh`](./rtl/mbist_controller/axil_mbist_defines.vh) | Register offsets and bus-width parameters. |

### ECC Monitor

> See [`rtl/ecc_monitor/`](./rtl/ecc_monitor/) — [`doc/ecc_monitor.md`](./doc/ecc_monitor.md)

| File | Description |
|---|---|
| [`rtl/ecc_monitor/axil_ecc_monitor_top.v`](./rtl/ecc_monitor/axil_ecc_monitor_top.v) | Passive ECC shadow counter. 6 registers: ENABLE, SHADOW_COUNT, SHADOW_THRESH, EVENT (W1C), SUSPECT_ADDR (RO), STATUS (RO). Correlates firmware-written ECC events against active MBIST scan window. |
| [`rtl/ecc_monitor/axil_ecc_monitor_defines.vh`](./rtl/ecc_monitor/axil_ecc_monitor_defines.vh) | Register offsets and parameters. |

### Watchdog Timer

> See [`rtl/watchdog_timer/`](./rtl/watchdog_timer/) — [`doc/watchdog_timer.md`](./doc/watchdog_timer.md)

| File | Description |
|---|---|
| [`rtl/watchdog_timer/axil_wdt_top.v`](./rtl/watchdog_timer/axil_wdt_top.v) | AXI4-Lite register interface. 6 registers: ENABLE, LOAD, KICK, COUNT (RO), STATUS (W1C), PRETIMEOUT. |
| [`rtl/watchdog_timer/wdt_core.v`](./rtl/watchdog_timer/wdt_core.v) | Countdown timer, pre-timeout interrupt (`wdg_irq_pretimeout_o`), and system reset strobe (`wdt_reset_n`). |
| [`rtl/watchdog_timer/axil_wdt_defines.vh`](./rtl/watchdog_timer/axil_wdt_defines.vh) | Register offsets and parameters. |

### System Timer

| File | Description |
|---|---|
| [`rtl/system_timer/axil_systimer_top.v`](./rtl/system_timer/axil_systimer_top.v) | `mtime`/`mtimecmp`-style 64-bit free-running timer. 3 registers: TMR_EN, TMR_RELOAD, TMR_COUNT. Interrupt on expiry. |
| [`rtl/system_timer/axil_systimer_defines.vh`](./rtl/system_timer/axil_systimer_defines.vh) | Register offsets and parameters. |

### UART

| File | Description |
|---|---|
| [`rtl/UART/axil_uart_top.v`](./rtl/UART/axil_uart_top.v) | 16550-style UART. AXI4-Lite slave. Baud divisor default: 434 (115 200 bps at 50 MHz). 6 registers: THR/RBR, IER, BDIV, LCR, LSR. |
| [`rtl/UART/uart_transmitter.v`](./rtl/UART/uart_transmitter.v) | TX shift register and baud generator. |
| [`rtl/UART/uart_receiver.v`](./rtl/UART/uart_receiver.v) | RX shift register with 16× oversampling. |
| [`rtl/UART/uart_controller.v`](./rtl/UART/uart_controller.v) | TX/RX control FSM. |
| [`rtl/UART/axi_internal_fifo.v`](./rtl/UART/axi_internal_fifo.v) | 16-entry TX and RX FIFOs. |
| [`rtl/UART/uart_parity_bit_compute.v`](./rtl/UART/uart_parity_bit_compute.v) | Even/odd parity logic. |
| [`rtl/UART/axil_uart_defines.vh`](./rtl/UART/axil_uart_defines.vh) | Register offsets and parameters. |

### GPIO

| File | Description |
|---|---|
| [`rtl/gpio/axil_gpio_top.v`](./rtl/gpio/axil_gpio_top.v) | 8-bit GPIO, fully configurable direction. 3 registers: GPIO_DIR, GPIO_OUT, GPIO_IN. |
| [`rtl/gpio/axil_gpio_defines.vh`](./rtl/gpio/axil_gpio_defines.vh) | Register offsets and parameters. |

### VeeR EL2 Core

> See [`rtl/Core/Cores-VeeR-EL2/`](./rtl/Core/Cores-VeeR-EL2/) — [upstream README](./rtl/Core/Cores-VeeR-EL2/README.md)

The VeeR EL2 is used unmodified from the CHIPS Alliance repository. The integration point is `el2_veer_wrapper.sv`. Key configuration parameters used in this SoC:

| Parameter | Value | Note |
|---|---|---|
| ISA | RV32IMC | No F/D/A extensions |
| `LSU_BUS_TAG` | 4 | Matches crossbar `ID_WIDTH=4` |
| `IFU_BUS_TAG` | 4 | Matches crossbar `ID_WIDTH=4` |
| `DMA_BUS_TAG` | 4 | Matches MBIST DMA master `ID_WIDTH=4` |
| Reset vector | `0xEE00_0000` | Base of ICCM window |
| `PIC_TOTAL_INT` | 31 | IRQ[1]=MBIST done, IRQ[2]=WDT pre-timeout |

---

## 9. Memory Architecture and MBIST

### DCCM Fault Detection Strategy

The VeeR EL2 DCCM has SECDED ECC that corrects single-bit errors inline, before data reaches any downstream consumer. This means:

| Fault Type | MBIST Detection Method |
|---|---|
| Double-bit (uncorrectable) | `RRESP = SLVERR` on DMA read → direct detection |
| Address-decode fault | `RRESP = SLVERR` → direct detection |
| Single-bit (correctable) | Inferred: `mdccmect` rises abnormally during active scan window |

Single-bit fault localization is **window-granular**, not word-exact — the ECC Monitor records the MBIST scan address at the time of an ECC event, narrowing the suspect location to the active scan window.

### MBIST Algorithms

Both algorithms are implemented in [`rtl/mbist_controller/mbist_algo_engine.v`](./rtl/mbist_controller/mbist_algo_engine.v):

**Checkerboard (`ALGO_SEL = 0`)**
Writes alternating `0x5555_5555_5555_5555` / `0xAAAA_AAAA_AAAA_AAAA` patterns across the scan window, then reads back and compares. Detects stuck-at faults.

**March C- (`ALGO_SEL = 1`)**
Six-march-element sequence (↑W0, ↑R0W1, ↑R1W0, ↓R0W1, ↓R1W0, ↑R0). Detects stuck-at, transition, and coupling faults in SRAM arrays.

### Scan Window Configuration

```c
// Firmware example: full safe-region Checkerboard scan
// MB_START / MB_END from test_common.h (safe ceiling excludes live .data/.bss)
REG_WRITE(MBIST_ALGO_SEL,   0x0);           // Checkerboard
REG_WRITE(MBIST_ADDR_START, 0xF0040000);    // DCCM_SADR (el2_param.vh DCCM_REGION=0x0F)
REG_WRITE(MBIST_ADDR_END,   0xF004DFF8);    // MB_END — 8 KB below stack top 0xF0050000
REG_WRITE(MBIST_START,      0x1);           // Launch (self-clearing)
while (REG_READ(MBIST_BUSY));               // Wait for completion
uint32_t result = REG_READ(MBIST_PASS_FAIL);// 0 = PASS, 1 = FAIL
```

---

## 10. VeeR EL2 Core Integration

The integration is done in [`rtl/top/soc_core_integration.sv`](./rtl/top/soc_core_integration.sv). Key wiring decisions:

**AXI4 bus ID widths** — All four `*_BUS_TAG` parameters in the default `veer.config` are 4 bits, matching the crossbar's `ID_WIDTH=4` and the MBIST DMA master's `ID_WIDTH=4`. No ID padding or truncation is required anywhere.

**Reset vector** — `rst_vec = 31'h7700_0000`, which is `0xEE000000 >> 1`. The core starts fetching from the ICCM base address `0xEE00_0000`.

**Interrupt wiring:**

| PIC bit | Signal | Source |
|---|---|---|
| `extintsrc_req[1]` | `mbist_irq_done_o` | MBIST Controller scan complete |
| `extintsrc_req[2]` | `wdg_irq_pretimeout_o` | Watchdog pre-timeout warning |
| `extintsrc_req[3]` | *(reserved)* | UART RX data ready (future) |
| `extintsrc_req[4]` | *(reserved)* | ECC Monitor correctable event (future) |
| `extintsrc_req[5]` | *(reserved)* | GPIO edge detect (future) |

**Known gap — NMI not wired:** Per the design spec, double-bit uncorrectable DCCM ECC errors (`dccm_ecc_double_error`) should be routed to `nmi_int_i` so the core takes a precise non-maskable trap. This path is not yet implemented. The signal is exposed as a module output so the connection can be made in a future integration pass without modifying `soc_core_integration.sv`.

---

## 11. Firmware and Software

> Full documentation: [`firmware/README.md`](./firmware/README.md) — [`firmware/test/README.md`](./firmware/test/README.md)

### Startup and Memory Layout

| Region | Base | Size | Contents |
|---|---|---|---|
| ICCM | `0xEE00_0000` | 64 KB | `.text`, `.rodata` |
| DCCM | `0xF004_0000` | 64 KB | `.data`, `.bss`, stack (top = `0xF005_0000`) |

[`firmware/crt0.s`](./firmware/crt0.s) handles: set stack pointer → copy `.data` from ICCM LMA to DCCM VMA → zero `.bss` → `call main`.

[`firmware/link.ld`](./firmware/link.ld) maps ICCM and DCCM regions and verifies the firmware footprint fits within both windows.

### Test Programs

| Source | Location | Covers |
|---|---|---|
| `test_mbist.c` | [`firmware/test/mbist/`](./firmware/test/mbist/) | CSR readback, busy/done handshake, Checkerboard, March C- |
| `test_ecc.c` | [`firmware/test/ecc/`](./firmware/test/ecc/) | Shadow register, correctable_seen flag, MBIST correlation |
| `test_watchdog.c` | [`firmware/test/watchdog/`](./firmware/test/watchdog/) | Enable, load, kick, timeout, pre-timeout |
| `test_uart_external.c` | [`firmware/test/uart/`](./firmware/test/uart/) | Baud divisor, 8N1 config, TX THRE polling, loopback RX |
| `test_gpio.c` | [`firmware/test/gpio/`](./firmware/test/gpio/) | Direction, output drive, input read |
| `test_timer.c` | [`firmware/test/timer/`](./firmware/test/timer/) | Enable, reload, countdown, wrap-around |

### Common Test Infrastructure

[`firmware/test/test_common.h`](./firmware/test/test_common.h) provides `uart_print()`, `uart_print_hex()`, `report_test()`, `test_summary()`, `mbist_run()`, `mbist_wait()`, and all peripheral base-address / register-offset macros.

### Build (manual, no Makefile committed yet)

```bash
riscv32-unknown-elf-gcc \
  -march=rv32imc -mabi=ilp32 \
  -nostartfiles -nostdlib \
  -T firmware/link.ld \
  firmware/crt0.s firmware/test/mbist/test_mbist.c \
  -o test_mbist.elf

# Generate .vhx for $readmemh in simulation
riscv32-unknown-elf-objcopy -O verilog test_mbist.elf test_mbist.vhx
```

---

## 12. Simulation and Verification

> Full reference: [`run/README.md`](./run/README.md) — [`tb/README.md`](./tb/README.md)

### Unit Simulation (per IP)

```bash
export PRJ_DIR=$(pwd)

# Single IP:
./run/run_ip.sh mbist
./run/run_ip.sh ecc
./run/run_ip.sh watchdog
./run/run_ip.sh timer
./run/run_ip.sh uart
./run/run_ip.sh gpio

# All IPs in sequence:
./run/run_ip.sh all
```

Output is written to `build/<ip_name>_sim/sim.log`. A passing run ends with:

```
  Total Passed: N
  Total Failed: 0
>>> ALL TESTS PASSED SUCCESSFULLY! <<<
```

### Full-SoC Simulation

```bash
export PRJ_DIR=$(pwd)
./run/run_soc_mbist.sh   # Full SoC with MBIST firmware
./run/run_soc_uart.sh    # Full SoC with UART firmware
```

The full-SoC testbench ([`tb/top/tb_soc_top.sv`](./tb/top/tb_soc_top.sv)) loads firmware from a `.vhx` file into the ICCM behavioral model, starts the VeeR EL2 core, and decodes UART TX output via [`tb/top/uart_monitor.v`](./tb/top/uart_monitor.v).

### VIP Simulation

```bash
./run/run_vip.sh uart
./run/run_vip.sh gpio
./run/run_vip.sh ecc
./run/run_vip.sh wdt
```

### Simulation Infrastructure

| File | Purpose |
|---|---|
| [`run/run_ip.sh`](./run/run_ip.sh) | IP unit test launcher (VCS) |
| [`run/run_soc_mbist.sh`](./run/run_soc_mbist.sh) | Full-SoC MBIST simulation |
| [`run/run_soc_uart.sh`](./run/run_soc_uart.sh) | Full-SoC UART simulation |
| [`run/run_vip.sh`](./run/run_vip.sh) | UVM VIP simulation |
| [`run/mbist_ctrl.f`](./run/mbist_ctrl.f) | MBIST VCS file list |
| [`run/ecc_monitor.f`](./run/ecc_monitor.f) | ECC Monitor VCS file list |
| [`run/watchdog_timer.f`](./run/watchdog_timer.f) | Watchdog Timer VCS file list |
| [`run/uart_vip.f`](./run/uart_vip.f) | UART VIP VCS file list |
| [`run/soc_firmware.f`](./run/soc_firmware.f) | Full-SoC simulation file list |
| [`run/ihex2vhx.py`](./run/ihex2vhx.py) | Intel HEX → Verilog HEX converter |

### Verification Environment Diagram

```mermaid
graph LR
    subgraph UnitTB["Unit Testbenches (tb/)"]
        BFM["axil_bfm_master.v\n(shared BFM)"]
        MBIST_TB["tb_axil_mbist_ctrl_top.v"]
        ECC_TB["tb_axil_ecc_monitor_top.v"]
        WDT_TB["tb_axil_wdt_top.v"]
        TMR_TB["tb_axil_systimer_top.v"]
        UART_TB["tb_axil_uart_top.v"]
        GPIO_TB["tb_axil_gpio_top.v"]
    end

    subgraph SoCTB["Full-SoC Testbench (tb/top/)"]
        TOP["tb_soc_top.sv"]
        DCCM_M["dccm_behavioral_model.v"]
        ICCM_M["iccm_behavioral_model.v"]
        UART_M["uart_monitor.v"]
    end

    subgraph VIP["UVM VIPs (VIPs/)"]
        UVIP["uart_vip"]
        GVIP["gpio_vip"]
        EVIP["ecc_status_vip"]
        WVIP["wdt_timeout_vip"]
    end

    BFM --> MBIST_TB & ECC_TB & WDT_TB & TMR_TB & UART_TB & GPIO_TB
    TOP --> DCCM_M & ICCM_M & UART_M
```

---

## 13. UVM Verification IPs

> Full documentation: [`VIPs/README.md`](./VIPs/README.md)

Each VIP is a self-contained UVM environment (agent, driver, monitor, scoreboard, sequencer, sequence library, interface, package, and `tb_top`).

| VIP | Location | Interface Monitored |
|---|---|---|
| UART VIP | [`VIPs/uart_vip/uart_uvm_tb/`](./VIPs/uart_vip/uart_uvm_tb/) | UART serial TX/RX and AXI4-Lite CSR |
| GPIO VIP | [`VIPs/gpio_vip/gpio_uvm_tb/`](./VIPs/gpio_vip/gpio_uvm_tb/) | GPIO pin direction, output, and input |
| ECC Status VIP | [`VIPs/ecc_status_vip/ecc_status_uvm_tb/`](./VIPs/ecc_status_vip/ecc_status_uvm_tb/) | ECC Monitor STATUS register and event interface |
| WDT Timeout VIP | [`VIPs/wdt_timeout_vip/wdt_timeout_uvm_tb/`](./VIPs/wdt_timeout_vip/wdt_timeout_uvm_tb/) | Watchdog timeout and pre-timeout interrupt |

---

## 14. Known Limitations and Future Work

The project is at **RTL architecture + unit simulation stage**. The following items are known open points:

| Item | Status | Detail |
|---|---|---|
| NMI wiring | Not implemented | `nmi_int` is tied `1'b0` in `soc_core_integration.sv`. The intended connection — routing `dccm_ecc_double_error` to `nmi_int_i` so the core takes a precise non-maskable trap on double-bit ECC faults — has not been built. Double-bit faults currently produce `RRESP=SLVERR` (detected by MBIST) but the core takes no NMI. The fix requires no changes to `soc_core_integration.sv`; `dccm_ecc_double_error` can be OR'd into `nmi_int_i` at the SoC top. |
| ECC Monitor — no hardware `mdccmect` input | By design constraint | `mdccmect` is a machine-mode CSR internal to the VeeR EL2 core and is not exposed as a hardware output port on `el2_veer_wrapper`. The ECC Monitor therefore has no direct hardware connection to the counter. All ECC event detection is **software-driven**: firmware reads `mdccmect` via a CSR instruction, compares it against the threshold stored in `ECC_SHADOW_THRESH`, and writes `ECC_EVENT[0]=1` to trigger correlation. `ECC_SHADOW_COUNT` and `ECC_SHADOW_THRESH` are plain storage registers; the IP performs no hardware arithmetic on them. |
| Single-bit fault localization | Window-granular | The ECC Monitor records the MBIST scan address at the time firmware signals an ECC event. Localization is bounded by firmware polling rate and scan window size, not word-exact. |
| ICCM MBIST coverage | Not implemented | The MBIST DMA master targets DCCM only via the DMA Slave Port. ICCM has no MBIST coverage path in this design. |
| MBIST during live CPU traffic | Not validated | Contention between LSU (s01) and MBIST DMA (s03) on the crossbar for the DMA Slave Port (m00) has not been characterized. The crossbar uses round-robin arbitration. |
| Firmware Makefile | Not committed | Build steps are manual; see [Section 11](#11-firmware-and-software). |
| Physical timing closure | Not performed | No synthesis or STA results exist. Timing constraints in `el2_constraints.sdc` are upstream VeeR EL2 only. |

---

## 15. References

- CHIPS Alliance, *RISC-V VeeR EL2 Programmer's Reference Manual*, Rev. 1.4, Dec 2022 — [`rtl/Core/Cores-VeeR-EL2/docs/RISC-V_VeeR_EL2_PRM.pdf`](./rtl/Core/Cores-VeeR-EL2/docs/RISC-V_VeeR_EL2_PRM.pdf)
- ARM Limited, *AMBA AXI and ACE Protocol Specification (AXI3, AXI4, AXI4-Lite)*, ARM IHI 0022E
- RISC-V International, *The RISC-V Instruction Set Manual, Volumes I & II*
- S. Hamdioui et al., "March Tests for All Static Simple RAM Faults: Theory and Practice," IEEE IOLTS, 2002
- A. J. van de Goor, *Testing Semiconductor Memories: Theory and Practice*, Wiley, 1991
- Project full documentation: [`doc/HC_Project_Complete_Documentation_v3.pdf`](./doc/HC_Project_Complete_Documentation_v3.pdf)
- Design decisions & IP specs: [`doc/01_design_decisions_and_ip_specs.md`](./doc/01_design_decisions_and_ip_specs.md)

---

*Repository maintained as an engineering portfolio project. All RTL and firmware is original work. The VeeR EL2 core in `rtl/Core/Cores-VeeR-EL2/` is the upstream CHIPS Alliance open-source release, used unmodified.*
