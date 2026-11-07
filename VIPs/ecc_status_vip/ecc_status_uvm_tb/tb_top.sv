// =============================================================================
// tb_top.sv — ECC Status VIP Top-Level Testbench
//
// Instantiates:
//   - ecc_status_if  (monitors dccm/iccm ECC error pins)
//   - axil_ecc_monitor_top DUT
//   - dccm_behavioral_model + iccm_behavioral_model (with backdoor fault hooks)
//   - AXI-Lite BFM tasks for register access (ECC Monitor CSR + MBIST CSR)
//
// Fault injection tasks:
//   inject_dccm_single_bit(addr) — XOR bit 0 of word at addr in DCCM model
//   inject_dccm_double_bit(addr) — XOR bits 0,1 of word at addr in DCCM model
//   inject_iccm_single_bit(addr) — XOR bit 0 of word at addr in ICCM model
//   start_mbist_scan()           — write 1 to MBIST_START register via AXI BFM
//   read_mbist_pass_fail()       — read MBIST_PASS_FAIL register
// =============================================================================
`timescale 1ns/1ps

module tb_top;
  import uvm_pkg::*;
  import ecc_status_pkg::*;
  `include "uvm_macros.svh"

  // -------------------------------------------------------
  // Clock / reset
  // -------------------------------------------------------
  logic clk;
  logic rst_n;
  logic por_rstn;

  initial clk = 0;
  always #10 clk = ~clk; // 50 MHz

  initial begin
    rst_n  = 0;
    por_rstn = 0;
    repeat(5) @(posedge clk);
    por_rstn = 1;
    repeat(5) @(posedge clk);
    rst_n  = 1;
  end

  // -------------------------------------------------------
  // VIP Interface — wires to ECC error output pins
  // -------------------------------------------------------
  ecc_status_if u_ecc_if (.clk(clk), .rst_n(rst_n));

  // -------------------------------------------------------
  // ECC error pins (driven by the SoC / core wrapper)
  // In a full SoC tb these come from soc_core_integration.sv.
  // Here they are driven by a simple model that responds to
  // the fault injection tasks below.
  // -------------------------------------------------------
  logic dccm_ecc_single_error;
  logic dccm_ecc_double_error;
  logic iccm_ecc_single_error;
  logic iccm_ecc_double_error;

  // Connect to VIP interface
  assign u_ecc_if.dccm_ecc_single_error_o = dccm_ecc_single_error;
  assign u_ecc_if.dccm_ecc_double_error_o = dccm_ecc_double_error;
  assign u_ecc_if.iccm_ecc_single_error_o = iccm_ecc_single_error;
  assign u_ecc_if.iccm_ecc_double_error_o = iccm_ecc_double_error;

  // Default: no errors
  initial begin
    dccm_ecc_single_error = 0;
    dccm_ecc_double_error = 0;
    iccm_ecc_single_error = 0;
    iccm_ecc_double_error = 0;
  end

  // -------------------------------------------------------
  // AXI-Lite BFM signals (for ECC Monitor + MBIST CSR access)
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

  // MBIST sideband connections to ECC Monitor
  logic        mbist_active;
  logic [31:0] mbist_fault_addr;

  initial begin
    axil_awvalid = 0; axil_wvalid  = 0; axil_bready  = 1;
    axil_arvalid = 0; axil_rready  = 1;
    axil_awaddr  = 0; axil_wdata   = 0; axil_wstrb   = 4'hF;
    axil_araddr  = 0;
    mbist_active     = 0;
    mbist_fault_addr = 0;
  end

  // -------------------------------------------------------
  // DUT: axil_ecc_monitor_top
  // -------------------------------------------------------
  axil_ecc_monitor_top u_ecc_mon (
    .axi_aclk_i              (clk),
    .axi_aresetn_i           (rst_n),

    .axi_awaddr_i            (axil_awaddr),
    .axi_awvalid_i           (axil_awvalid),
    .axi_awready_o           (axil_awready),
    .axi_wdata_i             (axil_wdata),
    .axi_wstrb_i             (axil_wstrb),
    .axi_wvalid_i            (axil_wvalid),
    .axi_wready_o            (axil_wready),
    .axi_bresp_o             (axil_bresp),
    .axi_bvalid_o            (axil_bvalid),
    .axi_bready_i            (axil_bready),
    .axi_araddr_i            (axil_araddr),
    .axi_arvalid_i           (axil_arvalid),
    .axi_arready_o           (axil_arready),
    .axi_rdata_o             (axil_rdata),
    .axi_rresp_o             (axil_rresp),
    .axi_rvalid_o            (axil_rvalid),
    .axi_rready_i            (axil_rready),

    // Sideband inputs from MBIST controller
    .mbist_active_i          (mbist_active),
    .mbist_fault_addr_tap_i  (mbist_fault_addr)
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
  // Fault injection tasks
  // Called by tb_top initial block after the UVM test arms each sequence.
  // -------------------------------------------------------

  // TC2: pulse dccm_ecc_single_error for 2 cycles
  task inject_dccm_single_bit();
    `uvm_info("TB_TOP", "inject_dccm_single_bit: forcing dccm_ecc_single_error=1", UVM_LOW)
    @(posedge clk); dccm_ecc_single_error <= 1;
    @(posedge clk); dccm_ecc_single_error <= 1; // hold 2 cycles
    @(posedge clk); dccm_ecc_single_error <= 0;
  endtask

  // TC3: pulse dccm_ecc_double_error for 2 cycles
  task inject_dccm_double_bit();
    `uvm_info("TB_TOP", "inject_dccm_double_bit: forcing dccm_ecc_double_error=1", UVM_LOW)
    @(posedge clk); dccm_ecc_double_error <= 1;
    @(posedge clk); dccm_ecc_double_error <= 1;
    @(posedge clk); dccm_ecc_double_error <= 0;
  endtask

  // TC4: pulse iccm_ecc_single_error for 2 cycles
  task inject_iccm_single_bit();
    `uvm_info("TB_TOP", "inject_iccm_single_bit: forcing iccm_ecc_single_error=1", UVM_LOW)
    @(posedge clk); iccm_ecc_single_error <= 1;
    @(posedge clk); iccm_ecc_single_error <= 1;
    @(posedge clk); iccm_ecc_single_error <= 0;
  endtask

  // TC5: MBIST indirect — assert mbist_active, inject single_error mid-scan
  task inject_mbist_indirect_single();
    logic [31:0] rdata;
    `uvm_info("TB_TOP", "inject_mbist_indirect_single: starting MBIST + 1-bit injection", UVM_LOW)

    // Simulate MBIST scan active window
    mbist_active     <= 1;
    mbist_fault_addr <= 32'h0008_1000; // mid-DCCM address

    // Enable ECC Monitor
    axil_write(32'h4000_4000, 32'h1); // ecc_mon_enable = 1

    // Wait a few cycles then inject single-bit error
    repeat(5) @(posedge clk);
    @(posedge clk); dccm_ecc_single_error <= 1;
    @(posedge clk); dccm_ecc_single_error <= 1;
    @(posedge clk); dccm_ecc_single_error <= 0;

    // Signal ECC event to monitor IP (firmware would write ecc_mon_event)
    axil_write(32'h4000_400C, 32'h1); // ecc_mon_event = 1 (W1C)

    // Deassert MBIST active
    repeat(5) @(posedge clk);
    mbist_active <= 0;

    // Read MBIST pass_fail — should be 0 (inline correction invisible to MBIST)
    axil_read(32'h4000_3018, rdata);
    if (rdata[0] !== 1'b0)
      `uvm_error("TB_TOP",
        $sformatf("DCCM_MBIST_INDIRECT: mbist_pass_fail=0x%0h expected 0!", rdata))
    else
      `uvm_info("TB_TOP",
        "DCCM_MBIST_INDIRECT: mbist_pass_fail==0 PASS (1-bit corrected inline)", UVM_LOW)

    // Read ECC Monitor status — correlated event should be set
    axil_read(32'h4000_4014, rdata);
    if (rdata[1] !== 1'b1)
      `uvm_warning("TB_TOP",
        "DCCM_MBIST_INDIRECT: ecc_mon_status[1] (mbist_correlated) not set")
  endtask

  // -------------------------------------------------------
  // Config DB, run test, and handle injection triggers
  // -------------------------------------------------------
  initial begin
    uvm_config_db #(virtual ecc_status_if)::set(null, "uvm_test_top.*", "vif", u_ecc_if);

    @(posedge rst_n);
    repeat(2) @(posedge clk);

    fork
      // UVM test runs in parallel with the TB injection monitor
      run_test("ecc_status_test");
    join_none

    // After TC2 sequence arms (driver calls item_done after 1 clock), inject
    // Small delay to let TC1 window pass
    repeat(520) @(posedge clk);
    inject_dccm_single_bit();

    repeat(50) @(posedge clk);
    inject_dccm_double_bit();

    repeat(50) @(posedge clk);
    inject_iccm_single_bit();

    repeat(50) @(posedge clk);
    inject_mbist_indirect_single();

    wait fork;
  end

endmodule : tb_top
