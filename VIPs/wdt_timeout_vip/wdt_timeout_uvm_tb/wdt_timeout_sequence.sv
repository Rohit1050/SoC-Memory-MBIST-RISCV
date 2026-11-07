// =============================================================================
// wdt_timeout_sequence.sv — WDT Timeout VIP Sequences
//
//  wdt_timeout_reset_seq  — WDT_TIMEOUT_RESET
//    Load small WDG_LOAD, set PRETIMEOUT threshold, enable WDT,
//    wait for wdg_timeout_o assertion (no kick issued).
//    Checks: wdg_irq_pretimeout_o fires before wdg_timeout_o.
//
//  wdt_status_sticky_seq  — WDT_STATUS_STICKY
//    Let timeout fire once (sets timeout_occurred).
//    Assert warm reset (axi_aresetn); check WDG_STATUS[0] still 1.
//    Assert cold POR (por_rstn);      check WDG_STATUS[0] now 0.
//    All register reads/writes are handled by tb_top BFM and reported
//    back via uvm_config_db flags that the scoreboard reads in report_phase.
// =============================================================================

// ---------------------------------------------------------------------------
// WDT_TIMEOUT_RESET
// ---------------------------------------------------------------------------
class wdt_timeout_reset_seq extends uvm_sequence #(wdt_timeout_item);
  `uvm_object_utils(wdt_timeout_reset_seq)

  function new(string name = "wdt_timeout_reset_seq");
    super.new(name);
  endfunction

  task body();
    wdt_timeout_item item;

    uvm_config_db #(bit)::set(null, "uvm_test_top.*", "check_timeout_reset",  1);
    uvm_config_db #(bit)::set(null, "uvm_test_top.*", "check_pretimeout_irq", 1);

    item = wdt_timeout_item::type_id::create("timeout_reset_item");
    item.test_type         = WDT_TIMEOUT_RESET_TC;
    item.wdg_load_val      = 30; // 30 cycles — fast timeout for simulation
    item.wdg_pretimeout_val= 5;  // early warning 5 cycles before expiry

    start_item(item);
    finish_item(item);
    // tb_top reacts: writes WDG_LOAD=30, WDG_PRETIMEOUT=5, WDG_ENABLE=1
    // then waits; monitor fires when wdg_timeout_o goes high
    `uvm_info("WDT_TIMEOUT_SEQ",
      $sformatf("WDT_TIMEOUT_RESET: load=%0d pretimeout=%0d (no kick — expecting timeout)",
        item.wdg_load_val, item.wdg_pretimeout_val), UVM_LOW)
  endtask

endclass : wdt_timeout_reset_seq

// ---------------------------------------------------------------------------
// WDT_STATUS_STICKY
// ---------------------------------------------------------------------------
class wdt_status_sticky_seq extends uvm_sequence #(wdt_timeout_item);
  `uvm_object_utils(wdt_status_sticky_seq)

  function new(string name = "wdt_status_sticky_seq");
    super.new(name);
  endfunction

  task body();
    wdt_timeout_item item;

    uvm_config_db #(bit)::set(null, "uvm_test_top.*", "check_status_sticky", 1);

    item = wdt_timeout_item::type_id::create("sticky_item");
    item.test_type         = WDT_STATUS_STICKY_TC;
    item.wdg_load_val      = 20; // fast timeout for simulation
    item.wdg_pretimeout_val= 3;

    start_item(item);
    finish_item(item);
    // tb_top sequence:
    //   1. WDG_LOAD=20, WDG_ENABLE=1 → count reaches 0 → wdg_timeout_o fires
    //   2. Assert axi_aresetn (warm reset)
    //   3. Read WDG_STATUS → expect bit0 == 1 (survived warm reset)
    //   4. Assert por_rstn (cold POR)
    //   5. Read WDG_STATUS → expect bit0 == 0 (cleared by POR)
    `uvm_info("WDT_STICKY_SEQ",
      "WDT_STATUS_STICKY: timeout fire → warm reset → POR sequence armed", UVM_LOW)
  endtask

endclass : wdt_status_sticky_seq
