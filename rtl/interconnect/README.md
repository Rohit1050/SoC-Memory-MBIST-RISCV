# AXI4 Crossbar Interconnect

**Module:** `axi_interconnect_wrap_4x7`  
**Location:** `rtl/interconnect/rtl/`  
**Configuration:** 4 AXI4 master inputs × 7 AXI4 slave outputs  
**Data width:** 64-bit (AXI4 side), 32-bit (peripheral side via bridge)

---

## Overview

The crossbar is the central interconnect fabric of the SoC. It connects the VeeR EL2 core's three AXI4 master interfaces and the MBIST Controller's DMA master to seven slave targets — the DMA Slave Port (covering ICCM/DCCM) and six peripheral IPs.

The AXI4-to-AXI4-Lite bridge (`axi4_to_axil_bridge.v`) sits downstream of master ports m01–m06, performing the 64→32 bit data-width conversion and protocol simplification needed by the peripheral IPs. From the crossbar's perspective, all seven master ports are plain 64-bit AXI4.

---

## Signal Diagram

```
Slave Inputs (from AXI4 masters feeding the crossbar)
─────────────────────────────────────────────────────
  s00 ← VeeR EL2 IFU          (AXI4, 64-bit, ID=4)
  s01 ← VeeR EL2 LSU          (AXI4, 64-bit, ID=4)
  s02 ← VeeR EL2 Debug (sb)   (AXI4, 64-bit, ID=4)
  s03 ← MBIST DMA Master       (AXI4, 64-bit, ID=4)

Master Outputs (crossbar drives out to targets)
───────────────────────────────────────────────
  m00 → VeeR EL2 DMA Slave Port   0xE000_0000 / 512 MB window
  m01 → UART                       0x4000_0000 / 4 KB
  m02 → System Timer               0x4000_1000 / 4 KB
  m03 → GPIO                       0x4000_2000 / 4 KB
  m04 → MBIST Controller (CSR)     0x4000_3000 / 4 KB
  m05 → ECC Monitor                0x4000_4000 / 4 KB
  m06 → Watchdog Timer             0x4000_5000 / 4 KB

              ┌───────────────────────────────────┐
   s00 (IFU)──►                                   ├──► m00 (DMA Slave Port)
   s01 (LSU)──►   axi_interconnect_wrap_4x7       ├──► m01 (UART)
   s02 (Dbg)──►   DATA=64, ADDR=32, ID=4          ├──► m02 (SysTimer)
   s03 (DMA)──►   Round-robin arbitration         ├──► m03 (GPIO)
                                                   ├──► m04 (MBIST CSR)
                                                   ├──► m05 (ECC Monitor)
                                                   └──► m06 (WDT)
                                                         │
                                                   axi4_to_axil_bridge
                                                   (m01–m06 downstream)
```

---

## Files

| File | Description |
|---|---|
| [`rtl/axi_interconnect_wrap_4x7.v`](./rtl/axi_interconnect_wrap_4_11.v) | Configured wrapper instantiating `axi_interconnect` with 4 slave ports, 7 master ports, address decode table, and all bus-width parameters frozen |
| [`rtl/axi_interconnect.v`](./rtl/axi_interconnect.v) | Parameterized crossbar core. Handles address decode, round-robin arbitration, and channel routing for all AXI4 channels (AW, W, B, AR, R) |
| [`rtl/axi4_to_axil_bridge.v`](./rtl/axi4_to_axil_bridge.v) | Protocol bridge: AXI4 full (64-bit, with burst support) → AXI4-Lite (32-bit, single-beat). Handles data-width conversion, beat alignment, and AxLEN stripping |
| [`rtl/arbiter.v`](./rtl/arbiter.v) | Round-robin arbiter used internally by the crossbar for each master port |
| [`rtl/priority_encoder.v`](./rtl/priority_encoder.v) | Priority encoder utility |
| [`soc_register_map_across_crossbar.png`](./soc_register_map_across_crossbar.png) | Visual register map showing all peripheral address windows across the crossbar |

---

## Parameters (frozen)

| Parameter | Value | Notes |
|---|---|---|
| `DATA_WIDTH` | 64 | AXI4 bus width (matches VeeR EL2 IFU/LSU/Debug and MBIST DMA) |
| `ADDR_WIDTH` | 32 | Full 32-bit address bus on all channels |
| `ID_WIDTH` | 4 | Matches all core `*_BUS_TAG` parameters and MBIST DMA ID width — no padding needed |
| `M_REGIONS` | 1 | Single address region per master port |
| `M00_BASE_ADDR` | `0xE000_0000` | DMA Slave Port window start |
| `M00_ADDR_WIDTH` | 29 | 512 MB window (covers ICCM at `0xEE00_0000` and DCCM at `0xF004_0000`) |
| `M01`–`M06_ADDR_WIDTH` | 12 | 4 KB windows (one per peripheral) |

---

## Address Decode Table

| Master Port | Base Address | Window | Target |
|---|---|---|---|
| m00 | `0xE000_0000` | 512 MB | VeeR EL2 DMA Slave Port |
| m01 | `0x4000_0000` | 4 KB | UART |
| m02 | `0x4000_1000` | 4 KB | System Timer |
| m03 | `0x4000_2000` | 4 KB | GPIO |
| m04 | `0x4000_3000` | 4 KB | MBIST Controller (CSR) |
| m05 | `0x4000_4000` | 4 KB | ECC Monitor |
| m06 | `0x4000_5000` | 4 KB | Watchdog Timer |

---

## AXI4 → AXI4-Lite Bridge

`axi4_to_axil_bridge.v` sits between each of m01–m06 and the corresponding peripheral IP. Its responsibilities:

- Strip `AxLEN`, `AxSIZE`, `AxBURST` (all peripheral transactions are single-beat)
- Convert 64-bit write data to 32-bit (lower or upper word selected by address alignment)
- Zero-extend 32-bit read data to 64-bit for the AXI4 response path
- Propagate `RESP` from the AXI4-Lite slave back as the AXI4 `BRESP`/`RRESP`

---

## Arbitration

The crossbar uses **round-robin arbitration** per master port. When multiple slave inputs (IFU, LSU, Debug, MBIST) target the same master output simultaneously, the arbiter grants access in rotating priority. This prevents any single master from starving the others.

The MBIST DMA master (s03) competes with the VeeR EL2 masters on m00 (DMA Slave Port). Simultaneous CPU load/store (LSU → s01) and MBIST DMA (s03) accesses to DCCM are arbitrated by the crossbar's round-robin scheme. The impact of this contention on MBIST scan time has not been characterized (see [Known Limitations](../../README.md#14-known-limitations-and-future-work)).

---

## Related

| Item | Location |
|---|---|
| SoC top integration | [`rtl/top/soc_core_integration.sv`](../top/soc_core_integration.sv) |
| Main README | [`README.md`](../../README.md) |
| Full architecture doc | [`doc/01_design_decisions_and_ip_specs.md`](../../doc/01_design_decisions_and_ip_specs.md) |
