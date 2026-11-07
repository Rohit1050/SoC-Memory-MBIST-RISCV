// =============================================================================
// ecc_status_if.sv — ECC Status VIP Interface
// Monitors the four external ECC status pins driven by the VeeR EL2 core.
//   clk                      : System clock (driven by TB)
//   rst_n                    : Active-low reset (driven by TB)
//   dccm_ecc_single_error_o  : DCCM single-bit correctable error flag
//   dccm_ecc_double_error_o  : DCCM double-bit uncorrectable error flag
//   iccm_ecc_single_error_o  : ICCM single-bit correctable error flag
//   iccm_ecc_double_error_o  : ICCM double-bit uncorrectable error flag
//
// Tests covered (External-to-SoC):
//   ECC_DCCM_SINGLE_BIT        — dccm_ecc_single_error_o asserts after 1-bit injection
//   ECC_DCCM_DOUBLE_BIT        — dccm_ecc_double_error_o asserts after 2-bit injection
//   ECC_ICCM_SINGLE_BIT        — iccm_ecc_single_error_o asserts after 1-bit injection
//   BOOT_NO_SPURIOUS_ECC       — all 4 pins silent for first 500 cycles post-reset
//   DCCM_MBIST_INDIRECT_SINGLE — single_error asserts but pass_fail stays 0
//
// All four pins are outputs FROM the SoC (DUT drives them; VIP observes them).
// No driver is needed — the ECC faults are injected via memory model backdoor
// tasks (force / release on internal memory nodes) from the test.
// =============================================================================
interface ecc_status_if (input logic clk, input logic rst_n);

  // ECC status outputs from the SoC
  logic dccm_ecc_single_error_o;
  logic dccm_ecc_double_error_o;
  logic iccm_ecc_single_error_o;
  logic iccm_ecc_double_error_o;

  // -------------------------------------------------------
  // Clocking block — monitor samples at posedge
  // -------------------------------------------------------
  clocking monitor_cb @(posedge clk);
    default input #1step;
    input dccm_ecc_single_error_o;
    input dccm_ecc_double_error_o;
    input iccm_ecc_single_error_o;
    input iccm_ecc_double_error_o;
  endclocking

  // -------------------------------------------------------
  // Modport
  // -------------------------------------------------------
  modport monitor_mp (
    clocking monitor_cb,
    input clk, input rst_n,
    input dccm_ecc_single_error_o,
    input dccm_ecc_double_error_o,
    input iccm_ecc_single_error_o,
    input iccm_ecc_double_error_o
  );

endinterface : ecc_status_if
