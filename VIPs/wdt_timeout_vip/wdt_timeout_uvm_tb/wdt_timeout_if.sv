// =============================================================================
// wdt_timeout_if.sv — WDT Timeout VIP Interface
// Monitors the two external WDT output pins of axil_wdt_top.
//   clk                  : System clock (driven by TB)
//   rst_n                : Warm reset / axi_aresetn (driven by TB)
//   por_rstn             : Power-On Reset / cold reset (driven by TB)
//   wdg_timeout_o        : Asserts when WDG_COUNT reaches 0 (→ system reset)
//   wdg_irq_pretimeout_o : Early-warning interrupt (WDG_COUNT <= WDG_PRETIMEOUT)
//
// Tests covered (External-to-SoC):
//   WDT_TIMEOUT_RESET   — load small count, enable, count to 0, wdg_timeout_o asserts
//   WDT_STATUS_STICKY   — timeout_occurred bit survives warm reset (axi_aresetn)
//                         but clears on cold POR reset (por_rstn)
//   wdg_irq_pretimeout_o sideband — pretimeout_irq asserts before wdg_timeout_o
//
// Both signals are outputs FROM the SoC — the VIP monitors them only.
// AXI-Lite register programming (WDG_LOAD, WDG_ENABLE, WDG_KICK etc.) is
// done via BFM tasks in tb_top.
// =============================================================================
interface wdt_timeout_if (input logic clk, input logic rst_n, input logic por_rstn);

  // WDT output pins
  logic wdg_timeout_o;
  logic wdg_irq_pretimeout_o;

  // -------------------------------------------------------
  // Clocking block — monitor samples at posedge
  // -------------------------------------------------------
  clocking monitor_cb @(posedge clk);
    default input #1step;
    input wdg_timeout_o;
    input wdg_irq_pretimeout_o;
  endclocking

  // -------------------------------------------------------
  // Modport
  // -------------------------------------------------------
  modport monitor_mp (
    clocking monitor_cb,
    input clk, input rst_n, input por_rstn,
    input wdg_timeout_o,
    input wdg_irq_pretimeout_o
  );

endinterface : wdt_timeout_if
