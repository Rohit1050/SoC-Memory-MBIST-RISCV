// =============================================================================
// wdt_timeout_monitor.sv — WDT Timeout VIP Monitor
//
// Watches wdg_timeout_o and wdg_irq_pretimeout_o every clock cycle.
// Publishes a wdt_timeout_item each time either pin rises to 1.
//
// Inter-test reset: the test sets do_reset=1; the monitor clears counters
// at the next posedge then clears do_reset.  This avoids race conditions
// that arise from a function being called by the test while run_phase is
// actively running in another thread.
// =============================================================================
class wdt_timeout_monitor extends uvm_monitor;

  virtual wdt_timeout_if vif;

  uvm_analysis_port #(wdt_timeout_item) ap;

  // Set by test before arming each monitoring phase
  wdt_test_e expected_type = WDT_TIMEOUT_RESET_TC;

  // Flag: test sets this to 1 to request a counter reset between TCs
  bit do_reset = 0;

  // State tracking (written only by run_phase thread after do_reset check)
  int unsigned cycle_count;
  bit          pretimeout_seen;
  int unsigned pretimeout_cycle;
  bit          timeout_seen;
  int unsigned timeout_cycle;

  `uvm_component_utils(wdt_timeout_monitor)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db #(virtual wdt_timeout_if)::get(this, "", "vif", vif))
      `uvm_fatal("WDT_MON", "Cannot find wdt_timeout_if in config DB")
  endfunction

  // -------------------------------------------------------
  // run_phase — sample both pins every clock
  // -------------------------------------------------------
  task run_phase(uvm_phase phase);
    wdt_timeout_item item;
    cycle_count      = 0;
    pretimeout_seen  = 0;
    timeout_seen     = 0;

    forever begin
      @(vif.monitor_cb);
      cycle_count++;

      // Handle reset request from test (written between TCs)
      if (do_reset) begin
        cycle_count     = 0;
        pretimeout_seen = 0;
        timeout_seen    = 0;
        do_reset        = 0;
      end

      // Capture pretimeout rising edge
      if (vif.monitor_cb.wdg_irq_pretimeout_o && !pretimeout_seen) begin
        pretimeout_seen  = 1;
        pretimeout_cycle = cycle_count;
        item = wdt_timeout_item::type_id::create("pretimeout_item");
        item.wdg_timeout_o        = vif.monitor_cb.wdg_timeout_o;
        item.wdg_irq_pretimeout_o = 1;
        item.cycle_stamp          = cycle_count;
        item.test_type            = WDT_PRETIMEOUT_IRQ_TC;
        `uvm_info("WDT_MON",
          $sformatf("wdg_irq_pretimeout_o asserted at cycle %0d", cycle_count), UVM_LOW)
        ap.write(item);
      end

      // Capture timeout rising edge
      if (vif.monitor_cb.wdg_timeout_o && !timeout_seen) begin
        timeout_seen  = 1;
        timeout_cycle = cycle_count;
        item = wdt_timeout_item::type_id::create("timeout_item");
        item.wdg_timeout_o        = 1;
        item.wdg_irq_pretimeout_o = vif.monitor_cb.wdg_irq_pretimeout_o;
        item.cycle_stamp          = cycle_count;
        item.test_type            = expected_type;
        `uvm_info("WDT_MON",
          $sformatf("wdg_timeout_o asserted at cycle %0d", cycle_count), UVM_LOW)
        ap.write(item);
      end
    end
  endtask

endclass : wdt_timeout_monitor
