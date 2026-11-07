// =============================================================================
// tb_top.sv — WDT Timeout VIP Top-Level Testbench
//
// Instantiates axil_wdt_top DUT and the WDT Timeout VIP.
// Clock: 50 MHz (20 ns).
//
// Two reset domains (as per watchdog_timer.md):
//   axi_aresetn_i (rst_n)  — warm reset, driven by external reset logic
//   por_rstn_i    (por_rstn) — cold POR reset, from power-up
//
// AXI-Lite BFM tasks handle register programming.
// The initial block coordinates the TC1 / TC2 stimulus flow in sync with
// the UVM test running in parallel via run_test().
// =============================================================================
`timescale 1ns/1ps

module tb_top;
  import uvm_pkg::*;
  import wdt_timeout_pkg::*;
  `include "uvm_macros.svh"

  // -------------------------------------------------------
  // Clock and reset generation
  // -------------------------------------------------------
  logic clk;
  logic rst_n;     // axi_aresetn — warm reset
  logic por_rstn;  // por_rstn    — cold POR reset

  initial clk = 0;
  always #10 clk = ~clk; // 50 MHz

  initial begin
    rst_n   = 0;
    por_rstn = 0;
    repeat(5) @(posedge clk);
    por_rstn = 1;      // POR deasserts first
    repeat(5) @(posedge clk);
    rst_n   = 1;       // then warm reset deasserts
  end

  // -------------------------------------------------------
  // VIP Interface
  // -------------------------------------------------------
  wdt_timeout_if u_wdt_if (.clk(clk), .rst_n(rst_n), .por_rstn(por_rstn));

  // -------------------------------------------------------
  // AXI-Lite BFM signals
  // -------------------------------------------------------
  logic [31:0] axil_awaddr, axil_wdata, axil_araddr, axil_rdata;
  logic [3:0]  axil_wstrb;
  logic        axil_awvalid, axil_awready;
  logic        axil_wvalid,  axil_wready;
  logic [1:0]  axil_bresp;
  logic        axil_bvalid,  axil_bready;
  logic        axil_arvalid, axil_arready;
  logic [1:0]  axil_rresp;
  logic        axil_rvalid,  axil_rready;

  initial begin
    axil_awvalid = 0; axil_wvalid  = 0; axil_bready  = 1;
    axil_arvalid = 0; axil_rready  = 1;
    axil_awaddr  = 0; axil_wdata   = 0; axil_wstrb   = 4'hF;
    axil_araddr  = 0;
  end

  // -------------------------------------------------------
  // DUT: axil_wdt_top
  // -------------------------------------------------------
  axil_wdt_top u_dut (
    .axi_aclk_i          (clk),
    .axi_aresetn_i       (rst_n),
    .por_rstn_i          (por_rstn),

    .axi_awaddr_i        (axil_awaddr),
    .axi_awvalid_i       (axil_awvalid),
    .axi_awready_o       (axil_awready),

    .axi_wdata_i         (axil_wdata),
    .axi_wstrb_i         (axil_wstrb),
    .axi_wvalid_i        (axil_wvalid),
    .axi_wready_o        (axil_wready),

    .axi_bresp_o         (axil_bresp),
    .axi_bvalid_o        (axil_bvalid),
    .axi_bready_i        (axil_bready),

    .axi_araddr_i        (axil_araddr),
    .axi_arvalid_i       (axil_arvalid),
    .axi_arready_o       (axil_arready),

    .axi_rdata_o         (axil_rdata),
    .axi_rresp_o         (axil_rresp),
    .axi_rvalid_o        (axil_rvalid),
    .axi_rready_i        (axil_rready),

    // External output pins — wired to VIP interface
    .wdg_timeout_o          (u_wdt_if.wdg_timeout_o),
    .wdg_irq_pretimeout_o   (u_wdt_if.wdg_irq_pretimeout_o)
  );

  // -------------------------------------------------------
  // AXI-Lite BFM tasks
  // -------------------------------------------------------
  task automatic axil_write(input logic [31:0] addr, input logic [31:0] data);
    @(posedge clk);
    axil_awaddr  <= addr;  axil_awvalid <= 1;
    axil_wdata   <= data;  axil_wvalid  <= 1; axil_wstrb <= 4'hF;
    @(posedge clk iff (axil_awready && axil_wready));
    @(posedge clk); axil_awvalid <= 0; axil_wvalid <= 0;
    @(posedge clk iff axil_bvalid);
  endtask

  task automatic axil_read(input logic [31:0] addr, output logic [31:0] data);
    @(posedge clk);
    axil_araddr  <= addr; axil_arvalid <= 1;
    @(posedge clk iff axil_arready);
    @(posedge clk); axil_arvalid <= 0;
    @(posedge clk iff axil_rvalid);
    data = axil_rdata;
  endtask

  // -------------------------------------------------------
  // TC1 stimulus: WDT_TIMEOUT_RESET
  // Programs load=30, pretimeout=5, enables WDT, does NOT kick.
  // -------------------------------------------------------
  task run_tc1_stimulus();
    `uvm_info("TB_TOP", "TC1: Programming WDT — load=30 pretimeout=5 enable=1", UVM_LOW)
    axil_write(32'h4000_5004, 32'd30); // WDG_LOAD = 30
    axil_write(32'h4000_5014, 32'd5);  // WDG_PRETIMEOUT = 5
    axil_write(32'h4000_5000, 32'h1);  // WDG_ENABLE = 1
    // No kick — let it count down to 0
    `uvm_info("TB_TOP", "TC1: WDT enabled — waiting for timeout (~30 cycles)...", UVM_LOW)
    // Wait for wdg_timeout_o
    @(posedge u_wdt_if.wdg_timeout_o);
    `uvm_info("TB_TOP", "TC1: wdg_timeout_o received — TC1 complete", UVM_LOW)
  endtask

  // -------------------------------------------------------
  // TC2 stimulus: WDT_STATUS_STICKY
  // After TC1 timeout has fired, cycle axi_aresetn then por_rstn.
  // Read WDG_STATUS after each reset and check the sticky bit.
  // -------------------------------------------------------
  task run_tc2_stimulus();
    logic [31:0] status;

    // ---- Warm reset (axi_aresetn) ----
    `uvm_info("TB_TOP", "TC2: Asserting warm reset (axi_aresetn)", UVM_LOW)
    rst_n <= 0;
    repeat(5) @(posedge clk);
    rst_n <= 1;
    repeat(5) @(posedge clk);

    // Read WDG_STATUS — timeout_occurred should still be 1
    axil_read(32'h4000_5010, status);
    if (status[0] !== 1'b1) begin
      `uvm_error("TB_TOP",
        $sformatf("TC2 FAIL: WDG_STATUS[0] = %0b after warm reset (expected 1)", status[0]))
    end else begin
      `uvm_info("TB_TOP",
        "TC2 PASS: WDG_STATUS[0] = 1 survived warm reset (axi_aresetn)", UVM_NONE)
    end

    // ---- Cold POR reset (por_rstn) ----
    `uvm_info("TB_TOP", "TC2: Asserting POR (por_rstn)", UVM_LOW)
    por_rstn <= 0;
    rst_n    <= 0;
    repeat(5) @(posedge clk);
    por_rstn <= 1;
    repeat(3) @(posedge clk);
    rst_n    <= 1;
    repeat(5) @(posedge clk);

    // Read WDG_STATUS — timeout_occurred should now be 0
    axil_read(32'h4000_5010, status);
    if (status[0] !== 1'b0) begin
      `uvm_error("TB_TOP",
        $sformatf("TC2 FAIL: WDG_STATUS[0] = %0b after POR (expected 0)", status[0]))
    end else begin
      `uvm_info("TB_TOP",
        "TC2 PASS: WDG_STATUS[0] = 0 cleared by POR (por_rstn)", UVM_NONE)
    end

    `uvm_info("TB_TOP", "TC2: WDT_STATUS_STICKY complete", UVM_LOW)
  endtask

  // -------------------------------------------------------
  // Config DB, fork UVM test + stimulus
  // -------------------------------------------------------
  initial begin
    uvm_config_db #(virtual wdt_timeout_if)::set(null, "uvm_test_top.*", "vif", u_wdt_if);

    @(posedge rst_n);
    repeat(2) @(posedge clk);

    fork
      run_test("wdt_timeout_test");
    join_none

    // Wait one clock for sequences to arm, then drive TC1 stimulus
    repeat(3) @(posedge clk);
    run_tc1_stimulus();

    // Brief gap before TC2
    repeat(5) @(posedge clk);
    run_tc2_stimulus();

    wait fork;
  end

endmodule : tb_top
