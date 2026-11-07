// =============================================================================
// ecc_status_scoreboard.sv — ECC Status VIP Scoreboard
//
// Checks five "External to SoC" ECC test cases:
//
//  ECC_DCCM_SINGLE_BIT
//    — dccm_ecc_single_error_o must assert at least once
//    — dccm_ecc_double_error_o must NOT assert (it's a 1-bit error)
//
//  ECC_DCCM_DOUBLE_BIT
//    — dccm_ecc_double_error_o must assert at least once
//    — dccm_ecc_single_error_o may also assert (some implementations pulse both)
//
//  ECC_ICCM_SINGLE_BIT
//    — iccm_ecc_single_error_o must assert at least once
//    — iccm_ecc_double_error_o must NOT assert
//
//  BOOT_NO_SPURIOUS_ECC
//    — NO pin asserts in the first 500 cycles post-reset
//    — handled by WINDOW mode in the monitor; any published item here is an error
//
//  DCCM_MBIST_INDIRECT_SINGLE
//    — dccm_ecc_single_error_o must assert (single-bit, corrected inline)
//    — dccm_ecc_double_error_o must NOT assert
//    — mbist_pass_fail stays 0 (checked separately in test via AXI read)
// =============================================================================
class ecc_status_scoreboard extends uvm_scoreboard;

  uvm_analysis_imp #(ecc_status_item, ecc_status_scoreboard) analysis_export;

  // -------------------------------------------------------
  // Per-test assertion trackers
  // -------------------------------------------------------

  // ECC_DCCM_SINGLE_BIT / DCCM_MBIST_INDIRECT_SINGLE
  int unsigned dccm_single_seen;
  int unsigned dccm_double_unexpected; // double seen when only single expected

  // ECC_DCCM_DOUBLE_BIT
  int unsigned dccm_double_seen;

  // ECC_ICCM_SINGLE_BIT
  int unsigned iccm_single_seen;
  int unsigned iccm_double_unexpected;

  // BOOT_NO_SPURIOUS_ECC
  int unsigned spurious_seen; // any assertion in window mode

  // Global
  int unsigned total_items;
  int unsigned total_errors;

  // Which tests the scoreboard should enforce
  // (set via uvm_config_db from the test)
  bit check_dccm_single   = 0;
  bit check_dccm_double   = 0;
  bit check_iccm_single   = 0;
  bit check_spurious      = 0;
  bit check_mbist_indirect= 0;

  `uvm_component_utils(ecc_status_scoreboard)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    analysis_export = new("analysis_export", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    void'(uvm_config_db #(bit)::get(this, "", "check_dccm_single",    check_dccm_single));
    void'(uvm_config_db #(bit)::get(this, "", "check_dccm_double",    check_dccm_double));
    void'(uvm_config_db #(bit)::get(this, "", "check_iccm_single",    check_iccm_single));
    void'(uvm_config_db #(bit)::get(this, "", "check_spurious",       check_spurious));
    void'(uvm_config_db #(bit)::get(this, "", "check_mbist_indirect", check_mbist_indirect));
  endfunction

  // -------------------------------------------------------
  // write — called per item from monitor
  // -------------------------------------------------------
  function void write(ecc_status_item item);
    total_items++;
    `uvm_info("ECC_SB", $sformatf("Item #%0d: %s", total_items, item.convert2string()), UVM_MEDIUM)

    case (item.test_type)

      // ---- SPURIOUS_CHECK (BOOT_NO_SPURIOUS_ECC) ----
      SPURIOUS_CHECK : begin
        // Monitor already issued `uvm_error in WINDOW mode; we just count here
        spurious_seen++;
        total_errors++;
        `uvm_error("ECC_SB",
          $sformatf("BOOT_NO_SPURIOUS_ECC: unexpected ECC assertion at cycle %0d",
            item.cycle_stamp))
      end

      // ---- DCCM_SINGLE_INJECT (ECC_DCCM_SINGLE_BIT) ----
      DCCM_SINGLE_INJECT : begin
        if (item.dccm_ecc_single_error_o) begin
          dccm_single_seen++;
          `uvm_info("ECC_SB",
            $sformatf("ECC_DCCM_SINGLE_BIT: dccm_ecc_single_error_o asserted at cycle %0d",
              item.cycle_stamp), UVM_LOW)
        end
        if (item.dccm_ecc_double_error_o) begin
          dccm_double_unexpected++;
          total_errors++;
          `uvm_error("ECC_SB",
            "ECC_DCCM_SINGLE_BIT: unexpected dccm_ecc_double_error_o during single-bit test")
        end
      end

      // ---- DCCM_DOUBLE_INJECT (ECC_DCCM_DOUBLE_BIT) ----
      DCCM_DOUBLE_INJECT : begin
        if (item.dccm_ecc_double_error_o) begin
          dccm_double_seen++;
          `uvm_info("ECC_SB",
            $sformatf("ECC_DCCM_DOUBLE_BIT: dccm_ecc_double_error_o asserted at cycle %0d",
              item.cycle_stamp), UVM_LOW)
        end
      end

      // ---- ICCM_SINGLE_INJECT (ECC_ICCM_SINGLE_BIT) ----
      ICCM_SINGLE_INJECT : begin
        if (item.iccm_ecc_single_error_o) begin
          iccm_single_seen++;
          `uvm_info("ECC_SB",
            $sformatf("ECC_ICCM_SINGLE_BIT: iccm_ecc_single_error_o asserted at cycle %0d",
              item.cycle_stamp), UVM_LOW)
        end
        if (item.iccm_ecc_double_error_o) begin
          iccm_double_unexpected++;
          total_errors++;
          `uvm_error("ECC_SB",
            "ECC_ICCM_SINGLE_BIT: unexpected iccm_ecc_double_error_o during single-bit test")
        end
      end

      // ---- MBIST_INDIRECT_SINGLE (DCCM_MBIST_INDIRECT_SINGLE) ----
      MBIST_INDIRECT_SINGLE : begin
        if (item.dccm_ecc_single_error_o) begin
          dccm_single_seen++;
          `uvm_info("ECC_SB",
            $sformatf("DCCM_MBIST_INDIRECT: dccm_ecc_single_error_o asserted at cycle %0d (expected)",
              item.cycle_stamp), UVM_LOW)
        end
        if (item.dccm_ecc_double_error_o) begin
          dccm_double_unexpected++;
          total_errors++;
          `uvm_error("ECC_SB",
            "DCCM_MBIST_INDIRECT: dccm_ecc_double_error_o should NOT assert for a 1-bit fault")
        end
        // Note: mbist_pass_fail==0 is checked in the test via AXI BFM read
      end

      default:
        `uvm_warning("ECC_SB", $sformatf("Unknown test_type — skipping check"))

    endcase
  endfunction

  // -------------------------------------------------------
  // report_phase — enforce "must have seen" conditions
  // -------------------------------------------------------
  function void report_phase(uvm_phase phase);
    `uvm_info("ECC_SB", "=== ECC Status VIP Scoreboard Summary ===", UVM_NONE)
    `uvm_info("ECC_SB", $sformatf("  Total items           : %0d", total_items),          UVM_NONE)
    `uvm_info("ECC_SB", $sformatf("  DCCM single seen      : %0d", dccm_single_seen),     UVM_NONE)
    `uvm_info("ECC_SB", $sformatf("  DCCM double seen      : %0d", dccm_double_seen),     UVM_NONE)
    `uvm_info("ECC_SB", $sformatf("  ICCM single seen      : %0d", iccm_single_seen),     UVM_NONE)
    `uvm_info("ECC_SB", $sformatf("  Spurious ECC          : %0d", spurious_seen),        UVM_NONE)
    `uvm_info("ECC_SB", $sformatf("  Unexpected doubles    : %0d", dccm_double_unexpected + iccm_double_unexpected), UVM_NONE)

    // Must-have assertion checks
    if (check_dccm_single && dccm_single_seen == 0) begin
      total_errors++;
      `uvm_error("ECC_SB", "ECC_DCCM_SINGLE_BIT: dccm_ecc_single_error_o never asserted!")
    end
    if (check_dccm_double && dccm_double_seen == 0) begin
      total_errors++;
      `uvm_error("ECC_SB", "ECC_DCCM_DOUBLE_BIT: dccm_ecc_double_error_o never asserted!")
    end
    if (check_iccm_single && iccm_single_seen == 0) begin
      total_errors++;
      `uvm_error("ECC_SB", "ECC_ICCM_SINGLE_BIT: iccm_ecc_single_error_o never asserted!")
    end
    if (check_mbist_indirect && dccm_single_seen == 0) begin
      total_errors++;
      `uvm_error("ECC_SB", "DCCM_MBIST_INDIRECT: dccm_ecc_single_error_o never asserted!")
    end
    if (check_spurious && spurious_seen > 0) begin
      `uvm_error("ECC_SB",
        $sformatf("BOOT_NO_SPURIOUS_ECC: %0d spurious ECC error(s) in boot window!", spurious_seen))
    end

    if (total_errors == 0)
      `uvm_info("ECC_SB", "*** ECC STATUS EXTERNAL TESTS: ALL PASS ***", UVM_NONE)
    else
      `uvm_error("ECC_SB", $sformatf("*** ECC STATUS EXTERNAL TESTS: %0d ERRORS ***", total_errors))
  endfunction

endclass : ecc_status_scoreboard
