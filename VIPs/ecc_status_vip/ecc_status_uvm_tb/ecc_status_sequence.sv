// =============================================================================
// ecc_status_sequence.sv — ECC Status VIP Sequences
//
// Five sequences, one per External-to-SoC test case.
// Each sequence creates one ecc_status_item with the appropriate test_type tag.
// The actual fault injection (force/release on memory internal nodes) is done
// in tb_top triggered by the test watching for item_done().
//
//  ecc_spurious_check_seq       — BOOT_NO_SPURIOUS_ECC (monitor watches 500 cycles)
//  ecc_dccm_single_inject_seq   — ECC_DCCM_SINGLE_BIT
//  ecc_dccm_double_inject_seq   — ECC_DCCM_DOUBLE_BIT
//  ecc_iccm_single_inject_seq   — ECC_ICCM_SINGLE_BIT
//  ecc_mbist_indirect_seq       — DCCM_MBIST_INDIRECT_SINGLE
// =============================================================================

// ---------------------------------------------------------------------------
// BOOT_NO_SPURIOUS_ECC — no fault injection; monitor runs in WINDOW mode
// ---------------------------------------------------------------------------
class ecc_spurious_check_seq extends uvm_sequence #(ecc_status_item);
  `uvm_object_utils(ecc_spurious_check_seq)

  function new(string name = "ecc_spurious_check_seq");
    super.new(name);
  endfunction

  task body();
    ecc_status_item item;
    // Configure monitor for WINDOW mode
    uvm_config_db #(string)::set(null, "uvm_test_top.*", "monitor_mode",  "WINDOW");
    uvm_config_db #(int)   ::set(null, "uvm_test_top.*", "window_cycles", 500);
    uvm_config_db #(bit)   ::set(null, "uvm_test_top.*", "check_spurious", 1);

    // Send a single item to mark the start of the window
    item = ecc_status_item::type_id::create("spurious_start");
    item.test_type = SPURIOUS_CHECK;
    start_item(item);
    finish_item(item);

    `uvm_info("ECC_SPUR_SEQ",
      "BOOT_NO_SPURIOUS_ECC: 500-cycle window armed — monitor watching for spurious errors",
      UVM_LOW)
  endtask

endclass : ecc_spurious_check_seq

// ---------------------------------------------------------------------------
// ECC_DCCM_SINGLE_BIT — inject 1-bit DCCM fault; expect single_error to assert
// ---------------------------------------------------------------------------
class ecc_dccm_single_inject_seq extends uvm_sequence #(ecc_status_item);
  `uvm_object_utils(ecc_dccm_single_inject_seq)

  function new(string name = "ecc_dccm_single_inject_seq");
    super.new(name);
  endfunction

  task body();
    ecc_status_item item;
    uvm_config_db #(string)::set(null, "uvm_test_top.*", "monitor_mode",       "CONTINUOUS");
    uvm_config_db #(bit)   ::set(null, "uvm_test_top.*", "check_dccm_single",  1);

    item = ecc_status_item::type_id::create("dccm_s_item");
    item.test_type = DCCM_SINGLE_INJECT;
    start_item(item);
    finish_item(item);
    // tb_top now forces a 1-bit flip in the DCCM model and triggers a read
    `uvm_info("ECC_DCCM_S_SEQ", "ECC_DCCM_SINGLE_BIT: fault injection triggered", UVM_LOW)
  endtask

endclass : ecc_dccm_single_inject_seq

// ---------------------------------------------------------------------------
// ECC_DCCM_DOUBLE_BIT — inject 2-bit DCCM fault; expect double_error to assert
// ---------------------------------------------------------------------------
class ecc_dccm_double_inject_seq extends uvm_sequence #(ecc_status_item);
  `uvm_object_utils(ecc_dccm_double_inject_seq)

  function new(string name = "ecc_dccm_double_inject_seq");
    super.new(name);
  endfunction

  task body();
    ecc_status_item item;
    uvm_config_db #(string)::set(null, "uvm_test_top.*", "monitor_mode",       "CONTINUOUS");
    uvm_config_db #(bit)   ::set(null, "uvm_test_top.*", "check_dccm_double",  1);

    item = ecc_status_item::type_id::create("dccm_d_item");
    item.test_type = DCCM_DOUBLE_INJECT;
    start_item(item);
    finish_item(item);
    `uvm_info("ECC_DCCM_D_SEQ", "ECC_DCCM_DOUBLE_BIT: 2-bit fault injection triggered", UVM_LOW)
  endtask

endclass : ecc_dccm_double_inject_seq

// ---------------------------------------------------------------------------
// ECC_ICCM_SINGLE_BIT — inject 1-bit ICCM fault; expect iccm_single_error
// ---------------------------------------------------------------------------
class ecc_iccm_single_inject_seq extends uvm_sequence #(ecc_status_item);
  `uvm_object_utils(ecc_iccm_single_inject_seq)

  function new(string name = "ecc_iccm_single_inject_seq");
    super.new(name);
  endfunction

  task body();
    ecc_status_item item;
    uvm_config_db #(string)::set(null, "uvm_test_top.*", "monitor_mode",       "CONTINUOUS");
    uvm_config_db #(bit)   ::set(null, "uvm_test_top.*", "check_iccm_single",  1);

    item = ecc_status_item::type_id::create("iccm_s_item");
    item.test_type = ICCM_SINGLE_INJECT;
    start_item(item);
    finish_item(item);
    `uvm_info("ECC_ICCM_S_SEQ", "ECC_ICCM_SINGLE_BIT: ICCM fault injection triggered", UVM_LOW)
  endtask

endclass : ecc_iccm_single_inject_seq

// ---------------------------------------------------------------------------
// DCCM_MBIST_INDIRECT_SINGLE
// Single-bit fault during MBIST scan:
//   - dccm_ecc_single_error_o must assert (corrected inline)
//   - dccm_ecc_double_error_o must NOT assert
//   - mbist_pass_fail must stay 0 (MBIST can't see corrected bit — checked in test)
// ---------------------------------------------------------------------------
class ecc_mbist_indirect_seq extends uvm_sequence #(ecc_status_item);
  `uvm_object_utils(ecc_mbist_indirect_seq)

  function new(string name = "ecc_mbist_indirect_seq");
    super.new(name);
  endfunction

  task body();
    ecc_status_item item;
    uvm_config_db #(string)::set(null, "uvm_test_top.*", "monitor_mode",        "CONTINUOUS");
    uvm_config_db #(bit)   ::set(null, "uvm_test_top.*", "check_mbist_indirect", 1);

    item = ecc_status_item::type_id::create("mbist_indirect_item");
    item.test_type = MBIST_INDIRECT_SINGLE;
    start_item(item);
    finish_item(item);
    // tb_top: start MBIST, then inject 1-bit during the scan, then check pass_fail==0
    `uvm_info("ECC_MBIST_SEQ",
      "DCCM_MBIST_INDIRECT_SINGLE: MBIST scan + 1-bit fault injection triggered", UVM_LOW)
  endtask

endclass : ecc_mbist_indirect_seq
