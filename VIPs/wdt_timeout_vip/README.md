# Watchdog Timer Timeout VIP

The Watchdog Timer (WDT) timeout verification IP models the watchdog peripheral used by the SoC to detect firmware hangs and trigger a system reset.

## What it verifies
- The WDT `load` register correctly sets the timeout count.
- The `kick` signal resets the countdown when asserted.
- When the countdown reaches zero without a kick, the `interrupt` (or reset) signal is asserted.
- The AXI‑Lite interface correctly reads back the current countdown value and status flags.
- The VIP can inject a forced timeout to verify that the DUT reacts appropriately (e.g., asserts `wdg_irq_pretimeout` or triggers a reset).

## Test hierarchy
- `wdt_timeout_agent.sv` – aggregates driver, monitor, sequencer, and scoreboard.
- `wdt_timeout_driver.sv` – writes to the WDT registers and issues `kick` pulses.
- `wdt_timeout_monitor.sv` – observes the timeout countdown and interrupt output.
- `wdt_timeout_sequence.sv` – defines sequences such as normal operation, missed kicks, and immediate timeout.
- `wdt_timeout_test.sv` – top‑level UVM test that runs the sequences against the DUT.

## Usage
Add the directory to the compile path:
```
+incdir+${PRJ_DIR}/VIPs/wdt_timeout_vip/wdt_timeout_uvm_tb
```
and compile all `.sv` files in that folder. Run the test via the UVM test name `wdt_timeout_test`.
