// =============================================================================
// tb_top.sv — UART VIP Standalone Top-Level Testbench
//
// DUT  : axil_uart_top (AXI4-Lite UART slave)
// VIP  : uart_if  — serial pins (driver on uart_rx_i, monitor on uart_tx_o)
//        uart_axil_if — AXI4-Lite bus (test writes THR/LCR/BAUD_DIV, reads LSR)
//
// Two interfaces connect to the DUT:
//   uart_if       — the serial boundary (uart_rx_i driven by UVM driver,
//                   uart_tx_o observed by UVM monitor)
//   uart_axil_if  — the register bus (the UVM test drives AXI writes directly
//                   to configure parity mode and push bytes into THR)
//
// AXI4-Lite register offsets (axil_uart_defines.vh):
//   0x000  THR (W) / RBR (R)
//   0x004  IER
//   0x008  BAUD_DIVISOR
//   0x00C  LCR
//   0x014  LSR
//
// Clock: 100 MHz (10 ns period).
// BAUD_DIV=4 → 5 clocks/bit (matches uart_driver and uart_monitor).
// =============================================================================
`timescale 1ns/1ps

module tb_top;
  import uvm_pkg::*;
  import uart_pkg::*;
  `include "uvm_macros.svh"

  // ── Clock and reset ────────────────────────────────────────────────────────
  logic clk;
  logic rst_n;

  initial clk = 1'b0;
  always  #5 clk = ~clk;   // 100 MHz

  initial begin
    rst_n = 1'b0;
    #40;
    rst_n = 1'b1;
  end

  // ── Interfaces ────────────────────────────────────────────────────────────
  uart_if      vif     (.clk(clk), .rst_n(rst_n));
  uart_axil_if dut_vif (.clk(clk), .rst_n(rst_n));

  // ── DUT ───────────────────────────────────────────────────────────────────
  axil_uart_top u_dut (
    .fixed_clk_i      (clk),
    .axi_aclk_i       (clk),
    .axi_aresetn_i    (rst_n),

    // Write Address — driven by uart_axil_if
    .axi_awid_i       (4'h0),
    .axi_awaddr_i     (dut_vif.awaddr),
    .axi_awvalid_i    (dut_vif.awvalid),
    .axi_awready_o    (dut_vif.awready),

    // Write Data
    .axi_wdata_i      (dut_vif.wdata),
    .axi_wstrb_i      (dut_vif.wstrb),
    .axi_wvalid_i     (dut_vif.wvalid),
    .axi_wready_o     (dut_vif.wready),

    // Write Response
    .axi_bid_o        (),
    .axi_bresp_o      (dut_vif.bresp),
    .axi_bvalid_o     (dut_vif.bvalid),
    .axi_bready_i     (dut_vif.bready),

    // Read Address
    .axi_arid_i       (4'h0),
    .axi_araddr_i     (dut_vif.araddr),
    .axi_arvalid_i    (dut_vif.arvalid),
    .axi_arready_o    (dut_vif.arready),

    // Read Data
    .axi_rid_o        (),
    .axi_rdata_o      (dut_vif.rdata),
    .axi_rresp_o      (dut_vif.rresp),
    .axi_rvalid_o     (dut_vif.rvalid),
    .axi_rready_i     (dut_vif.rready),

    // Serial pins — connected to UVM VIP interface
    .read_interrupt_o (),
    .uart_rx_i        (vif.uart_rx_i),
    .uart_tx_o        (vif.uart_tx_o)
  );

  // ── AXI4-Lite bus defaults (idle until UVM test drives them) ──────────────
  initial begin
    dut_vif.awvalid = 1'b0;  dut_vif.awaddr = '0;
    dut_vif.wvalid  = 1'b0;  dut_vif.wdata  = '0;  dut_vif.wstrb = '0;
    dut_vif.bready  = 1'b0;
    dut_vif.arvalid = 1'b0;  dut_vif.araddr = '0;
    dut_vif.rready  = 1'b0;
  end

  // ── UVM startup ───────────────────────────────────────────────────────────
  initial begin
    uvm_config_db#(virtual uart_if)::set     (null, "*", "vif",     vif);
    uvm_config_db#(virtual uart_axil_if)::set(null, "*", "dut_vif", dut_vif);
    run_test("uart_test");
  end

  // ── Waveform dump ─────────────────────────────────────────────────────────
initial begin
    $fsdbDumpfile("wave.fsdb");
    $fsdbDumpvars(0, tb_top);
end

  // ── Simulation timeout ────────────────────────────────────────────────────
  initial begin
    #150_000_000;
    $display("[TB] Timeout — simulation exceeded 150 ms");
    $finish;
  end

endmodule : tb_top
