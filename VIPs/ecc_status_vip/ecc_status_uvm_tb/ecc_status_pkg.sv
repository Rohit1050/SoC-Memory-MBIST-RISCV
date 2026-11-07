// =============================================================================
// ecc_status_pkg.sv — ECC Status VIP Package
// =============================================================================
package ecc_status_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "ecc_status_item.sv"
  `include "ecc_status_sequencer.sv"
  `include "ecc_status_driver.sv"
  `include "ecc_status_monitor.sv"
  `include "ecc_status_agent.sv"
  `include "ecc_status_scoreboard.sv"
  `include "ecc_status_env.sv"
  `include "ecc_status_sequence.sv"
  `include "ecc_status_test.sv"
endpackage : ecc_status_pkg
