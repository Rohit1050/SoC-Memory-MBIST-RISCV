// =============================================================================
// wdt_timeout_sequencer.sv — WDT Timeout VIP Sequencer
// =============================================================================
class wdt_timeout_sequencer extends uvm_sequencer #(wdt_timeout_item);
  `uvm_component_utils(wdt_timeout_sequencer)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

endclass : wdt_timeout_sequencer
