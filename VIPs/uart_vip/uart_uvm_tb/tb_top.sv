// =============================================================================
// tb_top.sv — UART VIP Top-Level Module
// =============================================================================
`timescale 1ns/1ps

module tb_top;
  import uvm_pkg::*;
  import uart_pkg::*;
  `include "uvm_macros.svh"

  logic clk;
  logic rst_n;

  // Clock Generation (100 MHz)
  initial begin
    clk = 0;
    forever #5 clk = ~clk;
  end

  // Reset Generation
  initial begin
    rst_n = 0;
    #20 rst_n = 1;
  end

  // Interface instantiation
  uart_if vif(clk, rst_n);

  // DUT: Connected ONLY via external boundary pins
  axil_uart_top u_dut (
    .fixed_clk_i     (clk),
    .axi_aclk_i      (clk),
    .axi_aresetn_i   (rst_n),
    .axi_awid_i      (4'b0),
    .axi_awaddr_i    (32'b0),
    .axi_awvalid_i   (1'b0),
    .axi_awready_o   (),
    .axi_wdata_i     (32'b0),
    .axi_wstrb_i     (4'b0),
    .axi_wvalid_i    (1'b0),
    .axi_wready_o    (),
    .axi_bid_o       (),
    .axi_bresp_o     (),
    .axi_bvalid_o    (),
    .axi_bready_i    (1'b0),
    .axi_arid_i      (4'b0),
    .axi_araddr_i    (32'b0),
    .axi_arvalid_i   (1'b0),
    .axi_arready_o   (),
    .axi_rid_o       (),
    .axi_rdata_o     (),
    .axi_rresp_o     (),
    .axi_rvalid_o    (),
    .axi_rready_i    (1'b0),
    .read_interrupt_o(),
    .uart_rx_i       (vif.uart_rx_i),
    .uart_tx_o       (vif.uart_tx_o)
  );

  initial begin
    uvm_config_db#(virtual uart_if)::set(null, "*", "vif", vif);
    run_test("uart_test");
  end

  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb_top);
  end

  initial begin
    #50_000;
    $finish;
  end

endmodule : tb_top
