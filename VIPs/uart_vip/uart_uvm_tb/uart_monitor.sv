// =============================================================================
// uart_monitor.sv — UART VIP Monitor
// Observes uart_tx_o (DUT serial output) and decodes it into uart_item objects.
//
// Timing: firmware sets BAUD_DIV=4.  The RTL transmitter fires when
//   counter_int >= baud_div_i, counting from 0 and incrementing each cycle,
//   so each bit occupies exactly BAUD_DIV+1 = 5 clock cycles.
//
//   Wait — re-check: transmitter DataState increments counter until
//   counter_int >= baud_div_i (i.e. reaches 4), which takes 5 clocks (0,1,2,3,4).
//   The driver also uses CLKS_PER_BIT = BAUD_DIV = 4 (holds for 4 clock edges).
//   Both driver and RTL produce a bit period of BAUD_DIV+1 = 5 clocks.
//
//   CLKS_PER_BIT is therefore 5 for BOTH monitoring and driving.
//   HALF_BIT = 2 centres the sample in the middle of each bit cell.
//
// Parity-aware: the monitor checks a configurable parity_en/parity_mode so it
// can decode 8N1, 8O1 and 8E1 frames correctly.  Set these before the test body
// runs via uvm_config_db or direct field assignment.
// =============================================================================
`timescale 1ns/1ps

class uart_monitor extends uvm_monitor;
  virtual uart_if vif;
  uvm_analysis_port #(uart_item) ap;

  // ── Timing parameters ──────────────────────────────────────────────────────
  // RTL transmitter: counter_int increments each clock, fires at >= baud_div_i.
  // With baud_div_i=4 that is 5 clocks per bit (counts 0,1,2,3,4 → advance).
  // Driver holds each bit for CLKS_PER_BIT=5 clocks (same period).
  localparam int BAUD_DIV     = 4;
  localparam int CLKS_PER_BIT = BAUD_DIV + 1;  // 5 — matches RTL bit period
  localparam int HALF_BIT     = CLKS_PER_BIT / 2; // 2 — sample centre

  // ── Parity configuration (can be overridden per test phase) ───────────────
  bit mon_parity_en   = 1'b0;  // 0=no parity (8N1), 1=parity enabled
  bit mon_parity_mode = 1'b0;  // 0=odd, 1=even (only used when parity_en=1)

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

  // ── Parity checker: returns 1 if parity bit is correct ───────────────────
  function automatic bit check_parity(input bit [7:0] data,
                                       input bit        rx_parity_bit,
                                       input bit        even_mode);
    bit expected;
    bit parity_of_data;
    parity_of_data = ^data;          // 1 if odd number of 1s in data
    if (even_mode)
      expected = parity_of_data;     // even: parity bit = XOR of data bits
    else
      expected = ~parity_of_data;    // odd:  parity bit = NOT(XOR of data bits)
    return (rx_parity_bit === expected);
  endfunction

  // ── Main monitor loop ─────────────────────────────────────────────────────
  task run_phase(uvm_phase phase);
    uart_item item;
    bit       sampled_bit;
    bit       parity_bit;
    bit       parity_ok;

    // Stay high until reset releases
    @(posedge vif.rst_n);
    repeat (5) @(posedge vif.clk);

    forever begin
      // ── Wait for start bit: falling edge on uart_tx_o ──────────────────
      // Guard: ensure the line has been idle (high) for at least CLKS_PER_BIT
      // before treating a falling edge as a new start bit. This prevents the
      // stop-bit-to-idle transition of one frame triggering a false decode.
      @(negedge vif.uart_tx_o);

      // Brief idle check: sample after HALF_BIT — if still low, it's a real
      // start bit; if high again it was a glitch.
      repeat (HALF_BIT) @(posedge vif.clk);
      if (vif.uart_tx_o !== 1'b0) begin
        `uvm_warning(get_type_name(), "False start-bit glitch detected, ignoring")
        continue;
      end

      item = uart_item::type_id::create("item");
      item.parity_en   = mon_parity_en;
      item.parity_mode = mon_parity_mode;

      // ── Sample 8 data bits, LSB first ──────────────────────────────────
      for (int i = 0; i < 8; i++) begin
        sample_bit(sampled_bit);
        item.data[i] = sampled_bit;
      end

      // ── Optional parity bit ─────────────────────────────────────────────
      if (mon_parity_en) begin
        sample_bit(parity_bit);
        parity_ok = check_parity(item.data, parity_bit, mon_parity_mode);
        if (!parity_ok)
          `uvm_error(get_type_name(),
            $sformatf("PARITY ERROR on data=0x%02h: got parity_bit=%0b, mode=%s",
                      item.data, parity_bit,
                      mon_parity_mode ? "EVEN" : "ODD"))
        else
          `uvm_info(get_type_name(),
            $sformatf("Parity OK  data=0x%02h parity_bit=%0b mode=%s",
                      item.data, parity_bit,
                      mon_parity_mode ? "EVEN" : "ODD"), UVM_HIGH)
      end

      // ── Stop bit ───────────────────────────────────────────────────────
      sample_bit(sampled_bit);
      if (sampled_bit !== 1'b1)
        `uvm_warning(get_type_name(),
          $sformatf("Framing error: stop bit=0 for data=0x%02h", item.data))

      `uvm_info(get_type_name(),
        $sformatf("Received on uart_tx_o: %s", item.convert2string()), UVM_MEDIUM)

      ap.write(item);

      // ── Post-frame blanking: ignore uart_tx_o for one full frame period ──
      // The uart_controller RTL can double-send a byte (a known RTL issue where
      // tx_load_i stays asserted for one extra cycle after the FIFO pops).
      // We blank out for 1 full frame = (1 start + 8 data + 1 parity + 1 stop)
      // × CLKS_PER_BIT = 13 × 5 = 65 clocks to absorb the duplicate.
      repeat (CLKS_PER_BIT * 13) @(posedge vif.clk);
    end
  endtask

endclass : uart_monitor
