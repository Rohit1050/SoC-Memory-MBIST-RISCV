// =============================================================================
// wdt_timeout_scoreboard.sv — WDT Timeout VIP Scoreboard
//
// Checks three "External to SoC" WDT behaviours:
//
//  WDT_TIMEOUT_RESET
//    — wdg_timeout_o must assert after WDG_COUNT reaches 0
//    — wdg_irq_pretimeout_o must assert BEFORE wdg_timeout_o
//      (pretimeout_cycle < timeout_cycle)
//
//  WDT_STATUS_STICKY
//    — After warm reset (axi_aresetn): timeout_occurred (WDG_STATUS[0]) reads 1
//    — After cold POR  (por_rstn):     timeout_occurred reads 0
//    — Verified by test via AXI reads; scoreboard records the wdg_timeout_o
//      event that caused the sticky bit to set.
//
//  WDT_PRETIMEOUT_IRQ (sideband)
//    — wdg_irq_pretimeout_o asserts when WDG_COUNT <= WDG_PRETIMEOUT
//    — wdg_timeout_o has NOT yet asserted at the cycle pretimeout_irq fires
// =============================================================================
class wdt_timeout_scoreboard extends uvm_scoreboard;

  uvm_analysis_imp #(wdt_timeout_item, wdt_timeout_scoreboard) analysis_export;

  // -------------------------------------------------------
  // Tracking state
  // -------------------------------------------------------
  bit          timeout_seen;
  int unsigned timeout_cycle;

  bit          pretimeout_seen;
  int unsigned pretimeout_cycle;

  // Enable flags (set by test via config_db)
  bit check_timeout_reset   = 0;
  bit check_status_sticky   = 0;
  bit check_pretimeout_irq  = 0;

  int unsigned total_errors;
  int unsigned total_items;

  `uvm_component_utils(wdt_timeout_scoreboard)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    analysis_export = new("analysis_export", this);
    timeout_seen    = 0;
    pretimeout_seen = 0;
    total_errors    = 0;
    total_items     = 0;
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    void'(uvm_config_db #(bit)::get(this, "", "check_timeout_reset",  check_timeout_reset));
    void'(uvm_config_db #(bit)::get(this, "", "check_status_sticky",  check_status_sticky));
    void'(uvm_config_db #(bit)::get(this, "", "check_pretimeout_irq", check_pretimeout_irq));
  endfunction

  // -------------------------------------------------------
  // write — one item per pin event from the monitor
  // -------------------------------------------------------
  function void write(wdt_timeout_item item);
    total_items++;
    `uvm_info("WDT_SB", $sformatf("Item #%0d: %s", total_items, item.convert2string()), UVM_MEDIUM)

    case (item.test_type)

      // ---- WDT_TIMEOUT_RESET ----
      WDT_TIMEOUT_RESET_TC : begin
        if (item.wdg_timeout_o) begin
          timeout_seen  = 1;
          timeout_cycle = item.cycle_stamp;
          `uvm_info("WDT_SB",
            $sformatf("WDT_TIMEOUT_RESET: wdg_timeout_o asserted at cycle %0d", timeout_cycle),
            UVM_LOW)
        end
      end

      // ---- WDT_STATUS_STICKY ----
      WDT_STATUS_STICKY_TC : begin
        // The sticky bit check itself is AXI-register based (done in test).
        // The scoreboard just records that wdg_timeout_o fired (prerequisite).
        if (item.wdg_timeout_o) begin
          timeout_seen  = 1;
          timeout_cycle = item.cycle_stamp;
          `uvm_info("WDT_SB",
            $sformatf("WDT_STATUS_STICKY: wdg_timeout_o fired at cycle %0d (sticky bit should latch)",
              timeout_cycle), UVM_LOW)
        end
      end

      // ---- WDT_PRETIMEOUT_IRQ (sideband) ----
      WDT_PRETIMEOUT_IRQ_TC : begin
        if (item.wdg_irq_pretimeout_o && !item.wdg_timeout_o) begin
          pretimeout_seen  = 1;
          pretimeout_cycle = item.cycle_stamp;
          `uvm_info("WDT_SB",
            $sformatf("PRETIMEOUT_IRQ: wdg_irq_pretimeout_o at cycle %0d (timeout not yet fired)",
              pretimeout_cycle), UVM_LOW)
        end else if (item.wdg_irq_pretimeout_o && item.wdg_timeout_o) begin
          // Both asserted in same cycle — pretimeout should have come earlier
          total_errors++;
          `uvm_error("WDT_SB",
            "PRETIMEOUT_IRQ: wdg_irq_pretimeout_o and wdg_timeout_o both asserted simultaneously!")
        end
      end

      default:
        `uvm_warning("WDT_SB", $sformatf("Unknown test_type — skipping check"))

    endcase
  endfunction

  // -------------------------------------------------------
  // report_phase
  // -------------------------------------------------------
  function void report_phase(uvm_phase phase);
    `uvm_info("WDT_SB", "=== WDT Timeout VIP Scoreboard Summary ===", UVM_NONE)
    `uvm_info("WDT_SB", $sformatf("  Total items           : %0d", total_items),       UVM_NONE)
    `uvm_info("WDT_SB", $sformatf("  wdg_timeout_o seen    : %0b @cyc%0d",
                                    timeout_seen, timeout_cycle),                        UVM_NONE)
    `uvm_info("WDT_SB", $sformatf("  pretimeout_irq seen   : %0b @cyc%0d",
                                    pretimeout_seen, pretimeout_cycle),                  UVM_NONE)

    // WDT_TIMEOUT_RESET — wdg_timeout_o must have fired
    if (check_timeout_reset && !timeout_seen) begin
      total_errors++;
      `uvm_error("WDT_SB", "WDT_TIMEOUT_RESET: wdg_timeout_o never asserted!")
    end

    // WDT_STATUS_STICKY — timeout must have fired (sticky bit set as side effect)
    if (check_status_sticky && !timeout_seen) begin
      total_errors++;
      `uvm_error("WDT_SB",
        "WDT_STATUS_STICKY: wdg_timeout_o never fired — sticky bit cannot be tested!")
    end

    // PRETIMEOUT ordering — pretimeout MUST come before timeout
    if (check_pretimeout_irq) begin
      if (!pretimeout_seen) begin
        total_errors++;
        `uvm_error("WDT_SB", "PRETIMEOUT_IRQ: wdg_irq_pretimeout_o never asserted!")
      end
      if (pretimeout_seen && timeout_seen && pretimeout_cycle >= timeout_cycle) begin
        total_errors++;
        `uvm_error("WDT_SB",
          $sformatf("PRETIMEOUT_IRQ: ordering FAIL — pretimeout cyc=%0d >= timeout cyc=%0d",
            pretimeout_cycle, timeout_cycle))
      end
      if (pretimeout_seen && timeout_seen && pretimeout_cycle < timeout_cycle)
        `uvm_info("WDT_SB",
          $sformatf("PRETIMEOUT_IRQ: ordering OK — pretimeout @%0d < timeout @%0d",
            pretimeout_cycle, timeout_cycle), UVM_NONE)
    end

    if (total_errors == 0)
      `uvm_info("WDT_SB", "*** WDT EXTERNAL TESTS: ALL PASS ***", UVM_NONE)
    else
      `uvm_error("WDT_SB", $sformatf("*** WDT EXTERNAL TESTS: %0d ERRORS ***", total_errors))
  endfunction

endclass : wdt_timeout_scoreboard
