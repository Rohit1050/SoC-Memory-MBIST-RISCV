// =============================================================================
// ecc_status_monitor.sv — ECC Status VIP Monitor
//
// Two monitoring modes, selected by test via uvm_config_db:
//
//  1. CONTINUOUS mode (default)
//     Samples all four ECC pins every clock cycle and publishes an item
//     whenever any pin is asserted.  Used for:
//       ECC_DCCM_SINGLE_BIT, ECC_DCCM_DOUBLE_BIT, ECC_ICCM_SINGLE_BIT,
//       DCCM_MBIST_INDIRECT_SINGLE
//
//  2. WINDOW mode
//     Watches for N cycles from reset release and verifies NO pin asserts.
//     Used for:
//       BOOT_NO_SPURIOUS_ECC (500-cycle guard window)
//
// The test sets:
//   "monitor_mode"    — string: "CONTINUOUS" | "WINDOW"
//   "window_cycles"   — int: cycles to watch (WINDOW mode only)
//   "expected_type"   — ecc_test_e tag to stamp on items
// =============================================================================
class ecc_status_monitor extends uvm_monitor;

  virtual ecc_status_if vif;

  uvm_analysis_port #(ecc_status_item) ap;

  // Configuration
  string monitor_mode   = "CONTINUOUS";
  int    window_cycles  = 500;
  ecc_test_e expected_type = SPURIOUS_CHECK;

  // Cycle counter (reset on each window start)
  int unsigned cycle_count;

  `uvm_component_utils_begin(ecc_status_monitor)
    `uvm_field_string(monitor_mode,  UVM_ALL_ON)
    `uvm_field_int   (window_cycles, UVM_ALL_ON)
  `uvm_component_utils_end

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db #(virtual ecc_status_if)::get(this, "", "vif", vif))
      `uvm_fatal("ECC_MON", "Cannot find ecc_status_if in config DB")
    void'(uvm_config_db #(string)::get(this, "", "monitor_mode",  monitor_mode));
    void'(uvm_config_db #(int)   ::get(this, "", "window_cycles", window_cycles));
  endfunction

  // -------------------------------------------------------
  // run_phase
  // -------------------------------------------------------
  task run_phase(uvm_phase phase);
    if (monitor_mode == "WINDOW")
      run_window_mode();
    else
      run_continuous_mode();
  endtask

  // -------------------------------------------------------
  // CONTINUOUS mode — publish item on any assertion
  // -------------------------------------------------------
  task run_continuous_mode();
    ecc_status_item item;
    cycle_count = 0;

    forever begin
      @(vif.monitor_cb);
      cycle_count++;

      // Publish whenever any pin is high
      if (  vif.monitor_cb.dccm_ecc_single_error_o
          | vif.monitor_cb.dccm_ecc_double_error_o
          | vif.monitor_cb.iccm_ecc_single_error_o
          | vif.monitor_cb.iccm_ecc_double_error_o) begin
        item = ecc_status_item::type_id::create("mon_item");
        sample_item(item);
        `uvm_info("ECC_MON", item.convert2string(), UVM_MEDIUM)
        ap.write(item);
      end
    end
  endtask

  // -------------------------------------------------------
  // WINDOW mode — watch N cycles, flag any assertion as error
  // -------------------------------------------------------
  task run_window_mode();
    ecc_status_item item;
    cycle_count = 0;

    repeat(window_cycles) begin
      @(vif.monitor_cb);
      cycle_count++;

      if (  vif.monitor_cb.dccm_ecc_single_error_o
          | vif.monitor_cb.dccm_ecc_double_error_o
          | vif.monitor_cb.iccm_ecc_single_error_o
          | vif.monitor_cb.iccm_ecc_double_error_o) begin
        // Any assertion in this window is a spurious error
        item = ecc_status_item::type_id::create("spurious_item");
        sample_item(item);
        item.test_type = SPURIOUS_CHECK;
        `uvm_error("ECC_MON",
          $sformatf("SPURIOUS ECC at cycle %0d: %s", cycle_count, item.convert2string()))
        ap.write(item);
      end
    end

    `uvm_info("ECC_MON",
      $sformatf("BOOT_NO_SPURIOUS_ECC: %0d-cycle window clean (no ECC errors)", window_cycles),
      UVM_LOW)
  endtask

  // -------------------------------------------------------
  // sample_item — fill all fields from interface
  // -------------------------------------------------------
  function void sample_item(ecc_status_item item);
    item.dccm_ecc_single_error_o = vif.monitor_cb.dccm_ecc_single_error_o;
    item.dccm_ecc_double_error_o = vif.monitor_cb.dccm_ecc_double_error_o;
    item.iccm_ecc_single_error_o = vif.monitor_cb.iccm_ecc_single_error_o;
    item.iccm_ecc_double_error_o = vif.monitor_cb.iccm_ecc_double_error_o;
    item.test_type               = expected_type;
    item.cycle_stamp             = cycle_count;
  endfunction

endclass : ecc_status_monitor
