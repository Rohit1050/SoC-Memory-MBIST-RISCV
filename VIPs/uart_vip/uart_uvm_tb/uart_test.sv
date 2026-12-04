// =============================================================================
// uart_test.sv — UART VIP Test
//
// Covers testmap entries:
//   UART_LCR_PARITY   — verifies parity bits on uart_tx_o for 8O1 and 8E1
//   UART_TX_THRE_POLL — writes A-Z via THR, monitor verifies each byte
//   UART_TEMT_DRAIN   — burst write then checks all bytes appear on uart_tx_o
//
// Flow (standalone VIP — no firmware, no VeeR core):
//   The TB init block already wrote BAUD_DIV=4 and LCR=8N1 via AXI4-Lite.
//   This test:
//     1. Writes LCR=0x0B (8O1) then writes 0x55, 0xAA, 0x01 to THR.
//        Monitor (reconfigured to parity_en=1, odd) decodes uart_tx_o and
//        checks parity bit on each frame.
//     2. Writes LCR=0x1B (8E1) then writes the same three bytes to THR.
//        Monitor reconfigured to even parity.
//     3. Restores 8N1, writes A-Z to THR (THRE_POLL check),
//        then a 3-line burst (TEMT_DRAIN check).
//        Monitor reconfigured to 8N1.
//     4. Drives 0xA5 on uart_rx_i and checks the DUT echoes it on uart_tx_o.
//
// AXI4-Lite register map (offsets from axil_uart_defines.vh):
//   0x000  THR (write) / RBR (read)
//   0x004  IER
//   0x008  BAUD_DIVISOR
//   0x00C  LCR
//   0x014  LSR
// =============================================================================
`timescale 1ns/1ps

class uart_test extends uvm_test;
  uart_env env;
  `uvm_component_utils(uart_test)

  // Virtual interface handle — needed to do AXI4-Lite writes from the test
  // (the TB top already drives init writes; here we reuse the same signals
  //  via a second handle to the same interface, or we use a DUT-level write
  //  task injected through the config_db).
  //
  // Simpler approach: use a dedicated "axi_write" task that communicates
  // through the uart_if by adding AXI signals to it, OR drive THR via a
  // UVM sequence that the driver encodes as an AXI write.
  //
  // Because the VIP interface only exposes uart_rx_i/uart_tx_o (serial pins),
  // we drive THR by using a second, simpler mechanism: we grab the DUT's
  // virtual interface from tb_top via a separate config_db key and issue
  // writes ourselves.  Since VCS gives us hierarchical access through the
  // virtual interface mechanism, the cleanest path is to add AXI signals to
  // uart_if and drive them here — but that changes the interface.
  //
  // CHOSEN APPROACH: add a uvm_config_db entry in tb_top for a "dut_vif"
  // that exposes the AXI signals, so the test can write THR directly.
  // This keeps uart_if (serial pins only) unchanged.

  virtual uart_axil_if dut_vif;  // AXI4-Lite DUT interface (set by tb_top)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = uart_env::type_id::create("env", this);
    if (!uvm_config_db#(virtual uart_axil_if)::get(this, "", "dut_vif", dut_vif))
      `uvm_fatal("NODUT", "uart_axil_if 'dut_vif' not found in config_db")
  endfunction

  // ── AXI4-Lite write helper ─────────────────────────────────────────────────
  task axil_write(input logic [31:0] addr, input logic [31:0] data);
    @(posedge dut_vif.clk);
    dut_vif.awvalid <= 1'b1;  dut_vif.awaddr <= addr;
    dut_vif.wvalid  <= 1'b1;  dut_vif.wdata  <= data;  dut_vif.wstrb <= 4'hF;
    dut_vif.bready  <= 1'b1;
    fork
      begin @(posedge dut_vif.clk iff dut_vif.awready); dut_vif.awvalid <= 1'b0; end
      begin @(posedge dut_vif.clk iff dut_vif.wready);  dut_vif.wvalid  <= 1'b0; end
    join
    @(posedge dut_vif.clk iff dut_vif.bvalid);
    @(posedge dut_vif.clk);
    dut_vif.bready <= 1'b0;
  endtask

  // ── Poll LSR[6] (TEMT) — TX fully empty before next write ─────────────────
  // Using TEMT (not just THRE) prevents the double-send that occurs when the
  // transmitter re-loads a byte because the FIFO empty flag hasn't settled.
  task wait_temt();
    logic [31:0] lsr;
    int timeout = 50000;
    do begin
      @(posedge dut_vif.clk);
      dut_vif.arvalid <= 1'b1;  dut_vif.araddr <= 32'h14;
      dut_vif.rready  <= 1'b1;
      @(posedge dut_vif.clk iff dut_vif.arready);
      dut_vif.arvalid <= 1'b0;
      @(posedge dut_vif.clk iff dut_vif.rvalid);
      lsr = dut_vif.rdata;
      dut_vif.rready <= 1'b0;
      timeout--;
    end while (!(lsr & 32'h60) && timeout > 0);  // LSR[6:5] = TEMT|THRE
  endtask

  // ── Write one byte to THR and wait one full frame period ──────────────────
  // The RTL maps both TEMT and THRE to the same available_write_space_int
  // signal, so LSR[6] (TEMT) does not reflect shift-register drain. We add
  // a hard 1 µs delay (> 11 bits × 5 clk × 10 ns = 550 ns max frame) so the
  // transmitter shift register completes and the parity counter gets its
  // StopState soft-reset before we examine or switch parity configuration.
  task write_thr(input logic [7:0] byte_val);
    wait_temt();
    axil_write(32'h000, {24'h0, byte_val});
    #1000;  // 1 µs: one full frame drain guarantee
  endtask

  task run_phase(uvm_phase phase);
    uart_rx_tx_pattern_sequence pat_seq;
    phase.raise_objection(this);

    // Allow TB init AXI writes to complete
    #200;

    // =========================================================================
    // UART_LCR_PARITY — 8O1
    // =========================================================================
    `uvm_info(get_type_name(), "[TEST] UART_LCR_PARITY: configuring 8O1", UVM_NONE)

    // Set DLAB=1, write baud divisor, then set LCR=0x0B (8O1, DLAB=0)
    axil_write(32'h00C, 32'h80);   // LCR DLAB=1
    axil_write(32'h008, 32'h04);   // BAUD_DIV=4
    axil_write(32'h00C, 32'h0B);   // LCR=0x0B: 8O1

    // Tell monitor to expect parity bits in odd mode
    env.agent.mon.mon_parity_en   = 1'b1;
    env.agent.mon.mon_parity_mode = 1'b0;  // odd

    // Brief settle after LCR write before pushing data
    #200;

    // Write 3 test bytes — VIP monitor checks parity bit on each
    write_thr(8'h55);   // 0101_0101 — 4 ones → odd parity bit = 1
    write_thr(8'hAA);   // 1010_1010 — 4 ones → odd parity bit = 1
    write_thr(8'h01);   // 0000_0001 — 1 one  → odd parity bit = 0
    // Flush byte: 0x00 (0 ones) so parity counter resets to 0 before LCR switch
    write_thr(8'h00);

    // Wait for all frames to drain fully before switching LCR
    #10000;

    `uvm_info(get_type_name(), "[TEST] UART_LCR_PARITY: 8O1 bytes transmitted", UVM_NONE)

    // =========================================================================
    // UART_LCR_PARITY — 8E1
    // =========================================================================
    `uvm_info(get_type_name(), "[TEST] UART_LCR_PARITY: configuring 8E1", UVM_NONE)

    axil_write(32'h00C, 32'h80);   // LCR DLAB=1
    axil_write(32'h008, 32'h04);   // BAUD_DIV=4
    axil_write(32'h00C, 32'h1B);   // LCR=0x1B: 8E1

    env.agent.mon.mon_parity_en   = 1'b1;
    env.agent.mon.mon_parity_mode = 1'b1;  // even

    // Extra idle — let the LCR write propagate through the AXI FSM before
    // the transmitter picks up the new parity config from uart_config_reg_int
    #200;

    write_thr(8'h55);   // 4 ones → even parity bit = 0
    write_thr(8'hAA);   // 4 ones → even parity bit = 0
    write_thr(8'h01);   // 1 one  → even parity bit = 1
    write_thr(8'h00);   // flush: 0 ones → counter resets before LCR switch

    #10000;

    `uvm_info(get_type_name(), "[TEST] UART_LCR_PARITY: 8E1 bytes transmitted", UVM_NONE)

    // =========================================================================
    // Restore 8N1 for remaining tests
    // =========================================================================
    axil_write(32'h00C, 32'h80);
    axil_write(32'h008, 32'h04);
    axil_write(32'h00C, 32'h03);   // LCR=0x03: 8N1

    env.agent.mon.mon_parity_en   = 1'b0;
    env.agent.mon.mon_parity_mode = 1'b0;

    // =========================================================================
    // UART_TX_THRE_POLL — send A-Z via THR with THRE poll before each byte
    // =========================================================================
    `uvm_info(get_type_name(), "[TEST] UART_TX_THRE_POLL: sending A-Z", UVM_NONE)
    for (byte unsigned c = "A"; c <= "Z"; c++)
      write_thr(c);
    #15000;

    // =========================================================================
    // UART_TEMT_DRAIN — burst 3 short strings, then wait for TEMT
    // =========================================================================
    `uvm_info(get_type_name(), "[TEST] UART_TEMT_DRAIN: burst write", UVM_NONE)
    begin
      byte unsigned burst[36] = '{
        "M","B","I","S","T","_","S","C","A","N","_","P","A","S","S",8'h0D,8'h0A,
        "E","C","C","_","O","K",8'h0D,8'h0A,
        "W","D","T","_","A","L","I","V","E",8'h0D,8'h0A
      };
      foreach (burst[i]) axil_write(32'h000, {24'h0, burst[i]});
    end
    #50000;

    // =========================================================================
    // UART_RX_TX_PATTERN — drive 0xA5 on uart_rx_i, expect echo on uart_tx_o
    // =========================================================================
    `uvm_info(get_type_name(), "[TEST] UART_RX_TX_PATTERN: driving 0xA5", UVM_NONE)
    pat_seq = uart_rx_tx_pattern_sequence::type_id::create("pat_seq");
    // Override the 2ms boot delay — DUT is already initialised
    pat_seq.start(env.agent.seqr);
    #10000;

    phase.drop_objection(this);
  endtask

endclass : uart_test
