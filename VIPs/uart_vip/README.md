# UART VIP

The UART verification IP models the AXI‑Lite UART peripheral (`axil_uart_top`) used by the SoC to communicate with the outside world.

## What it verifies
- Correct AXI‑Lite register read/write for configuration (baud rate, control, status). 
- Proper transmission of UART data (`uart_tx_o`) based on writes to the transmit data register.
- Accurate reception of external UART data (`uart_rx_i`) by the monitor component.
- Generation of interrupt flags when a received byte is available or when a transmission completes.
- Timing of UART bits according to the configured baud rate (115200 bps @ 50 MHz gives 434 clocks per bit).

## Test hierarchy
- `uart_agent.sv` – aggregates driver, monitor, sequencer, and scoreboard.
- `uart_driver.sv` – performs AXI‑Lite writes to configure the UART and inject stimulus onto `uart_rx_i`.
- `uart_monitor.sv` – decodes the UART TX pin (`uart_tx_o`) and reports received characters.
- `uart_sequence.sv` (or `uart_az_sequence.sv`) – defines stimulus sequences such as sending a start bit, data byte (`0x41` – “A”), and stop bit.
- `uart_test.sv` – top‑level UVM test that instantiates `uart_env` and runs the sequence.

## Usage
Add the UART VIP directory to the compile path:
```
+incdir+${PRJ_DIR}/VIPs/uart_vip/uart_uvm_tb
```
and compile all `.sv` files under that folder. The test can be started with the UVM test name `uart_test` (or a custom test name).
