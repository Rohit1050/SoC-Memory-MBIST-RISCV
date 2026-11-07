# ECC Status VIP

This verification IP models the **ECC status monitor** used by the SoC to observe the VeeR EL2 core's SECDED ECC counters.

## What it verifies
- The `ecc_status_if` interface provides the corrected‑error count (`mdccmect`) and the raw ECC syndrome signals from the core.
- The **driver** can inject synthetic ECC events (single‑bit correction, double‑bit error) into the monitor.
- The **monitor** checks that the DUT correctly updates the `mdccmect` register and that any uncorrectable error triggers the appropriate AXI‑SLVERR response.
- A **scoreboard** compares the injected events with the observed register values to ensure the ECC monitor behaves as defined.

## Test hierarchy
- `ecc_status_agent.sv` – aggregates driver, monitor, and sequencer.
- `ecc_status_driver.sv` – drives the ECC interface signals.
- `ecc_status_monitor.sv` – captures and logs ECC events.
- `ecc_status_sequence.sv` – defines sequences that generate various ECC scenarios.
- `ecc_status_test.sv` – top‑level UVM test that instantiates the environment and runs the sequences.

## Usage
Include the VIP in a testbench by adding `+incdir+${PRJ_DIR}/VIPs/ecc_status_vip/ecc_status_uvm_tb` and compile the files in that directory. The test can be invoked via a UVM test name, e.g., `ecc_status_test`.
