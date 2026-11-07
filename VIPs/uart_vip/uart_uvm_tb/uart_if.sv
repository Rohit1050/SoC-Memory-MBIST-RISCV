// =============================================================================
// uart_if.sv — UART VIP Boundary Interface (from uart_if.csv)
// =============================================================================
`timescale 1ns/1ps

interface uart_if (
  input logic clk,
  input logic rst_n
);

  // External serial boundary signals
  logic uart_rx_i;  // Driven by driver (1 or 0)
  logic uart_tx_o;  // Monitored by monitor

endinterface : uart_if
