// =============================================================================
// wdt_timeout_item.sv — WDT Timeout VIP Sequence Item
// NOTE: wdt_test_e enum is declared at file scope (VCS requirement — typedef
//       enums inside class bodies cause elaboration errors).
// =============================================================================

// Package-scope enum
typedef enum bit [1:0] {
  WDT_TIMEOUT_RESET_TC,  // WDT_TIMEOUT_RESET: wdg_timeout_o must assert
  WDT_STATUS_STICKY_TC,  // WDT_STATUS_STICKY: sticky bit survives warm reset
  WDT_PRETIMEOUT_IRQ_TC  // wdg_irq_pretimeout_o must assert before timeout
} wdt_test_e;

class wdt_timeout_item extends uvm_sequence_item;

  // -------------------------------------------------------
  // Observed output pins (filled by monitor)
  // -------------------------------------------------------
  bit wdg_timeout_o;
  bit wdg_irq_pretimeout_o;

  // Cycle at which this sample was captured
  int unsigned cycle_stamp;

  // -------------------------------------------------------
  // Test type tag
  // -------------------------------------------------------
  wdt_test_e test_type;

  // -------------------------------------------------------
  // Stimulus parameters (used by test to program WDT registers)
  // -------------------------------------------------------
  rand bit [31:0] wdg_load_val;
  rand bit [31:0] wdg_pretimeout_val;

  constraint c_load_small  { wdg_load_val      inside {[10:50]}; }
  constraint c_pretimeout  { wdg_pretimeout_val inside {[3:8]};
                             wdg_pretimeout_val < wdg_load_val; }

  // -------------------------------------------------------
  // UVM infrastructure
  // -------------------------------------------------------
  `uvm_object_utils_begin(wdt_timeout_item)
    `uvm_field_int  (wdg_timeout_o,        UVM_ALL_ON)
    `uvm_field_int  (wdg_irq_pretimeout_o, UVM_ALL_ON)
    `uvm_field_int  (cycle_stamp,          UVM_ALL_ON)
    `uvm_field_enum (wdt_test_e, test_type, UVM_ALL_ON)
    `uvm_field_int  (wdg_load_val,         UVM_ALL_ON)
    `uvm_field_int  (wdg_pretimeout_val,   UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "wdt_timeout_item");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf(
      "WDT_ITEM [%s] @cyc%0d timeout=%0b pretimeout_irq=%0b load=%0d prethr=%0d",
      test_type.name(), cycle_stamp,
      wdg_timeout_o, wdg_irq_pretimeout_o,
      wdg_load_val, wdg_pretimeout_val
    );
  endfunction

endclass : wdt_timeout_item
