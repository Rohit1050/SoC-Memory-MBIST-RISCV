// =============================================================================
// wdt_timeout_agent.sv — WDT Timeout VIP Agent
// =============================================================================
class wdt_timeout_agent extends uvm_agent;

  wdt_timeout_driver     drv;
  wdt_timeout_monitor    mon;
  wdt_timeout_sequencer  seqr;

  uvm_analysis_port #(wdt_timeout_item) ap;

  `uvm_component_utils(wdt_timeout_agent)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    drv  = wdt_timeout_driver   ::type_id::create("drv",  this);
    mon  = wdt_timeout_monitor  ::type_id::create("mon",  this);
    seqr = wdt_timeout_sequencer::type_id::create("seqr", this);
    ap   = new("ap", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(seqr.seq_item_export);
    mon.ap.connect(ap);
  endfunction

endclass : wdt_timeout_agent
