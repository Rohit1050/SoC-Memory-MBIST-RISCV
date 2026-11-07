// =============================================================================
// uart_pkg.sv — UART VIP Package
// =============================================================================
package uart_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  // Declare two analysis-imp suffixes for the scoreboard's dual ports
  `uvm_analysis_imp_decl(_drv)
  `uvm_analysis_imp_decl(_mon)

  `include "uart_item.sv"
  `include "uart_sequencer.sv"
  `include "uart_driver.sv"
  `include "uart_monitor.sv"
  `include "uart_agent.sv"
  `include "uart_scoreboard.sv"
  `include "uart_env.sv"
  `include "uart_sequence.sv"
  `include "uart_test.sv"
endpackage : uart_pkg
