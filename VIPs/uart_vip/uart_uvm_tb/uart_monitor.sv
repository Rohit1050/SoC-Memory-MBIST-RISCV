// =============================================================================
// uart_monitor.sv — UART VIP Monitor
// Observes uart_tx_o (DUT serial output) and decodes it into uart_item objects.
//
// Timing matches the driver: BAUD_DIV=4 → CLKS_PER_BIT=5.
// Sampling strategy: detect falling edge (start bit), wait HALF_BIT to centre,
// then sample each subsequent bit at CLKS_PER_BIT intervals.
// =============================================================================
`timescale 1ns/1ps

class uart_monitor extends uvm_monitor;
  virtual uart_if vif;
  uvm_analysis_port #(uart_item) ap;

  localparam int BAUD_DIV     = 4;
  localparam int CLKS_PER_BIT = BAUD_DIV + 1;   // 5
  localparam int HALF_BIT     = CLKS_PER_BIT / 2; // 2

  `uvm_component_utils(uart_monitor)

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

  // ── Helper: wait CLKS_PER_BIT cycles then sample uart_tx_o ───────────────
  task sample_bit(output bit val);
    repeat (CLKS_PER_BIT) @(posedge vif.clk);
    val = vif.uart_tx_o;
  endtask

  // ── Main monitor loop ─────────────────────────────────────────────────────
  task run_phase(uvm_phase phase);
    uart_item item;
    bit       sampled_bit;

    forever begin
      // ── Wait for start bit: falling edge on uart_tx_o ──────────────────
      @(negedge vif.uart_tx_o);

      // ── Align to centre of start bit ───────────────────────────────────
      repeat (HALF_BIT) @(posedge vif.clk);

      // ── Verify this is a genuine start bit (still low) ─────────────────
      if (vif.uart_tx_o !== 1'b0) begin
        `uvm_warning(get_type_name(), "False start-bit glitch detected, ignoring")
        continue;
      end

      item = uart_item::type_id::create("item");

      // ── Sample 8 data bits, LSB first ──────────────────────────────────
      for (int i = 0; i < 8; i++) begin
        sample_bit(sampled_bit);
        item.data[i] = sampled_bit;
      end

      // ── Stop bit ───────────────────────────────────────────────────────
      sample_bit(sampled_bit);
      if (sampled_bit !== 1'b1)
        `uvm_warning(get_type_name(),
          $sformatf("Framing error: stop bit=0 for data=0x%02h", item.data))

      `uvm_info(get_type_name(),
        $sformatf("Received on uart_tx_o: %s", item.convert2string()), UVM_MEDIUM)

      ap.write(item);
    end
  endtask

endclass : uart_monitor
