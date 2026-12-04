// =============================================================================
// uart_driver.sv — UART VIP Driver
// Drives uart_rx_i with real baud-rate-accurate UART frames.
//
// Timing: firmware sets BAUD_DIV=4. The RTL transmitter counts
//   counter_int >= baud_div_i  (i.e. fires when counter reaches 4)
// so each bit occupies (BAUD_DIV + 1) = 5 clock cycles.
// The driver must hold each bit for exactly CLKS_PER_BIT cycles.
//
// Frame format (configurable, default 8N1):
//   1 start bit (low)
//   8 data bits  (LSB first)
//   0 or 1 parity bit
//   1 or 2 stop bits (high)
// =============================================================================
`timescale 1ns/1ps

class uart_driver extends uvm_driver #(uart_item);
  virtual uart_if vif;

  // Publishes each driven item so the scoreboard can queue expected values
  uvm_analysis_port #(uart_item) ap;

  // RTL transmitter fires when counter_int >= baud_div_i (counts 0..4 = 5 clocks).
  // RTL receiver similarly counts 0..baud_div_i-1 from the half-bit offset,
  // giving the same 5-clock bit period.
  // Both driver and monitor must hold/sample each bit for exactly 5 clocks.
  localparam int BAUD_DIV      = 4;
  localparam int CLKS_PER_BIT  = BAUD_DIV + 1;  // 5 cycles per bit — matches RTL

  `uvm_component_utils(uart_driver)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual uart_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", $sformatf("%s: virtual interface 'vif' not found in config_db",
                                    get_full_name()))
  endfunction

  // ── Helper: hold uart_rx_i at a given level for CLKS_PER_BIT cycles ───────
  task drive_bit(input bit val);
    vif.uart_rx_i <= val;
    repeat (CLKS_PER_BIT) @(posedge vif.clk);
  endtask

  // ── Helper: compute odd/even parity over a byte ────────────────────────────
  function automatic bit calc_parity(input bit [7:0] d, input bit even_mode);
    bit p = ^d;          // XOR all bits → 1 if odd number of 1s
    return even_mode ? p : ~p;  // even parity = p, odd parity = ~p
  endfunction

  // ── Main run loop ──────────────────────────────────────────────────────────
  task run_phase(uvm_phase phase);
    // UART idle state is logic 1
    vif.uart_rx_i <= 1'b1;
    @(posedge vif.rst_n);          // wait until reset is released
    repeat (2) @(posedge vif.clk); // two idle cycles after reset

    forever begin
      seq_item_port.get_next_item(req);

      `uvm_info(get_type_name(),
        $sformatf("Driving UART frame: %s", req.convert2string()), UVM_MEDIUM)

      // ── Start bit (logic 0) ─────────────────────────────────────────────
      drive_bit(1'b0);

      // ── 8 data bits, LSB first ──────────────────────────────────────────
      for (int i = 0; i < 8; i++)
        drive_bit(req.data[i]);

      // ── Optional parity bit ─────────────────────────────────────────────
      if (req.parity_en)
        drive_bit(calc_parity(req.data, req.parity_mode));

      // ── Stop bit(s) (logic 1) ───────────────────────────────────────────
      drive_bit(1'b1);
      if (req.stop_bits)
        drive_bit(1'b1);

      // Return to idle between frames
      vif.uart_rx_i <= 1'b1;

      seq_item_port.item_done();
      ap.write(req);  // notify scoreboard of what was driven
    end
  endtask

endclass : uart_driver
