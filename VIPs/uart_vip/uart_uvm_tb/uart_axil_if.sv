// =============================================================================
// uart_axil_if.sv — AXI4-Lite DUT Interface
// Exposes the AXI4-Lite write/read channels of axil_uart_top to the UVM test
// so the test can write THR, LCR, BAUD_DIV and read LSR without going through
// the serial pin path.
// =============================================================================
`timescale 1ns/1ps

interface uart_axil_if (
  input logic clk,
  input logic rst_n
);
  // Write Address channel
  logic [31:0] awaddr;
  logic        awvalid;
  logic        awready;

  // Write Data channel
  logic [31:0] wdata;
  logic [3:0]  wstrb;
  logic        wvalid;
  logic        wready;

  // Write Response channel
  logic [1:0]  bresp;
  logic        bvalid;
  logic        bready;

  // Read Address channel
  logic [31:0] araddr;
  logic        arvalid;
  logic        arready;

  // Read Data channel
  logic [31:0] rdata;
  logic [1:0]  rresp;
  logic        rvalid;
  logic        rready;

endinterface : uart_axil_if
