# UVM Verification IPs

**Location:** `VIPs/`  
**Methodology:** UVM (IEEE 1800.2)  
**Simulator:** Synopsys VCS (`vcs -full64 -sverilog`)

---

## Overview

Four independently reusable UVM VIPs cover the peripheral interfaces of the SoC. Each VIP is a complete UVM environment: agent, driver, monitor, scoreboard, sequencer, sequence library, interface, package, and a standalone `tb_top.sv`. They can be used independently for IP-level verification or integrated into a system-level UVM environment.

```
VIPs/
├── uart_vip/
│   ├── uart_if.csv                   Interface signal list
│   └── uart_uvm_tb/                  Complete UVM environment
├── gpio_vip/
│   ├── gpio_if.csv
│   └── gpio_uvm_tb/
├── ecc_status_vip/
│   ├── ecc_status_if.csv
│   └── ecc_status_uvm_tb/
└── wdt_timeout_vip/
    ├── wdt_timeout_if.csv
    └── wdt_timeout_uvm_tb/
```

Each `*_uvm_tb/` directory contains:

| File pattern | UVM component |
|---|---|
| `*_if.sv` | SystemVerilog interface (clocking blocks, modports) |
| `*_item.sv` | Sequence item (`uvm_sequence_item`) |
| `*_sequence.sv` | Sequence library (`uvm_sequence`) |
| `*_sequencer.sv` | Sequencer (`uvm_sequencer`) |
| `*_driver.sv` | Driver (`uvm_driver`) |
| `*_monitor.sv` | Monitor (`uvm_monitor`) |
| `*_scoreboard.sv` | Scoreboard (`uvm_scoreboard`) |
| `*_agent.sv` | Agent (`uvm_agent`) — wires driver + monitor + sequencer |
| `*_env.sv` | Environment (`uvm_env`) — wires agent + scoreboard |
| `*_test.sv` | Test (`uvm_test`) — creates env, sets config, selects sequence |
| `*_pkg.sv` | Package — imports all components for compilation order |
| `tb_top.sv` | Standalone simulation top (clock gen, DUT instantiation, UVM start) |

---

## Run Commands

```bash
export PRJ_DIR=$(pwd)

./run/run_vip.sh uart
./run/run_vip.sh gpio
./run/run_vip.sh ecc
./run/run_vip.sh wdt
```

---

## UART VIP

**Location:** [`VIPs/uart_vip/uart_uvm_tb/`](./uart_vip/uart_uvm_tb/)  
**File list:** [`run/uart_vip.f`](../run/uart_vip.f)  
**DUT:** [`rtl/UART/axil_uart_top.v`](../rtl/UART/axil_uart_top.v)

**Interface:** `uart_if.sv` — UART serial lines (`tx`, `rx`) plus `uart_axil_if.sv` for the AXI4-Lite CSR interface.

**Sequences tested (`uart_test.sv`):**

| Sequence | Description |
|---|---|
| Baud divisor config | Write `UART_BDIV` register; verify sampling frequency |
| 8N1 TX | Configure LCR = 8N1; write bytes to THR; poll LSR[5] (THRE) |
| Loopback RX | TX wired to RX in `tb_top.sv`; monitor verifies received byte matches transmitted byte |
| TX FIFO fill | Write 16 consecutive bytes to THR; verify FIFO-full behavior |
| Parity check | Even and odd parity modes; scoreboard verifies parity bit on serial line |

**Scoreboard logic:** `uart_scoreboard.sv` maintains a reference model of the UART state. The monitor captures serial bits from the `tx` line and reconstructs frames; the scoreboard compares reconstructed data against what the driver wrote to THR.

---

## GPIO VIP

**Location:** [`VIPs/gpio_vip/gpio_uvm_tb/`](./gpio_vip/gpio_uvm_tb/)  
**DUT:** [`rtl/gpio/axil_gpio_top.v`](../rtl/gpio/axil_gpio_top.v)

**Interface:** `gpio_if.sv` — 8-bit `gpio_in[7:0]`, `gpio_out[7:0]`, `gpio_dir[7:0]` plus AXI4-Lite.

**Sequences tested (`gpio_test.sv`):**

| Sequence | Description |
|---|---|
| Direction control | Write all-output / all-input / mixed patterns to `GPIO_DIR` |
| Output drive | Write patterns to `GPIO_OUT`; monitor samples `gpio_out` pins and checks match |
| Input read | Driver forces `gpio_in` pins; sequence reads `GPIO_IN` register and verifies |
| Bit-level control | Individual bit set/clear sequences |

**Scoreboard logic:** `gpio_scoreboard.sv` tracks the expected output value given the current direction and output register, and compares against the observed `gpio_out` pin state.

---

## ECC Status VIP

**Location:** [`VIPs/ecc_status_vip/ecc_status_uvm_tb/`](./ecc_status_vip/ecc_status_uvm_tb/)  
**DUT:** [`rtl/ecc_monitor/axil_ecc_monitor_top.v`](../rtl/ecc_monitor/axil_ecc_monitor_top.v)

**Interface:** `ecc_status_if.sv` — ECC Monitor AXI4-Lite interface plus the sideband signals (`mbist_busy_i`, `mbist_scan_addr_i`, `ecc_event_i`).

**Sequences tested (`ecc_status_test.sv`):**

| Sequence | Description |
|---|---|
| Enable/disable | Toggle `ECC_ENABLE`; verify events are ignored when disabled |
| Shadow register R/W | Write `ECC_SHADOW_COUNT` and `ECC_SHADOW_THRESH`; read back |
| Correctable-seen flag | Assert `ecc_event_i` while enabled; verify `ECC_STATUS[0]` sets |
| MBIST-correlated event | Assert `ecc_event_i` while `mbist_busy_i = 1`; verify `ECC_STATUS[1]` sets and `ECC_SUSPECT_ADDR` latches scan address |
| W1C on EVENT register | Write 1 to `ECC_EVENT`; verify it reads back 0 |

**Scoreboard logic:** `ecc_status_scoreboard.sv` maintains a reference model of the monitor's state machine, predicting `ECC_STATUS` and `ECC_SUSPECT_ADDR` values based on the stimulus sequence.

---

## WDT Timeout VIP

**Location:** [`VIPs/wdt_timeout_vip/wdt_timeout_uvm_tb/`](./wdt_timeout_vip/wdt_timeout_uvm_tb/)  
**DUT:** [`rtl/watchdog_timer/axil_wdt_top.v`](../rtl/watchdog_timer/axil_wdt_top.v) + [`wdt_core.v`](../rtl/watchdog_timer/wdt_core.v)

**Interface:** `wdt_timeout_if.sv` — WDT AXI4-Lite interface plus `wdt_reset_n` and `wdg_irq_pretimeout_o` sideband signals.

**Sequences tested (`wdt_timeout_test.sv`):**

| Sequence | Description |
|---|---|
| Enable + countdown | Write `WDG_LOAD` and `WDG_ENABLE`; monitor samples `WDG_COUNT` |
| Kick (service) | Write `WDG_KICK` before timeout; verify counter reloads and `wdt_reset_n` stays deasserted |
| Timeout | Let counter expire; verify `WDG_STATUS[0]` sets and `wdt_reset_n` asserts |
| Pre-timeout interrupt | Configure `WDG_PRETIMEOUT`; verify `wdg_irq_pretimeout_o` asserts before reset |
| Status W1C | Write 1 to `WDG_STATUS`; verify it clears |

**Scoreboard logic:** `wdt_timeout_scoreboard.sv` models the countdown timer and predicts the exact cycle at which the pre-timeout interrupt and system reset should occur, comparing against the observed sideband signals.

---

## Related

| Item | Location |
|---|---|
| RTL IP sources | [`rtl/`](../rtl/) |
| Unit testbenches | [`tb/`](../tb/) |
| Simulation run scripts | [`run/README.md`](../run/README.md) |
| Main README | [`README.md`](../README.md) |
