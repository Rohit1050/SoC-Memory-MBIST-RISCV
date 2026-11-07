# GPIO VIP

The GPIO verification IP models the General‑Purpose Input/Output peripheral used by the SoC to expose LEDs and simple I/O pins.

## What it verifies
- Correct mapping of the AXI‑Lite GPIO registers (data, direction, interrupt enable).
- Proper read‑back of written values.
- Generation of interrupt flags when configured pins toggle.
- Interaction with the DUT's `gpio_out` and `gpio_in` signals.

## Test hierarchy
- `gpio_agent.sv` – collects driver, monitor, and sequencer.
- `gpio_driver.sv` – writes to and reads from the AXI‑Lite GPIO registers.
- `gpio_monitor.sv` – observes the actual `gpio_out` pins and verifies they follow the register writes.
- `gpio_sequence.sv` – defines sequences such as toggle, set/clear, and interrupt generation.
- `gpio_test.sv` – top‑level UVM test that runs the sequences against the DUT.

## Usage
Add the directory to the compile path:
```
+incdir+${PRJ_DIR}/VIPs/gpio_vip/gpio_uvm_tb
```
and compile all `.sv` files in that folder. Run the test via `gpio_test`.
