// =============================================================================
// gpio_agent.sv — GPIO VIP Agent
// =============================================================================
class gpio_agent extends uvm_agent;

  gpio_driver     drv;
  gpio_monitor    mon;
  gpio_sequencer  seqr;

  uvm_analysis_port #(gpio_item) ap;

  `uvm_component_utils(gpio_agent)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    drv  = gpio_driver   ::type_id::create("drv",  this);
    mon  = gpio_monitor  ::type_id::create("mon",  this);
    seqr = gpio_sequencer::type_id::create("seqr", this);
    ap   = new("ap", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(seqr.seq_item_export);
    mon.ap.connect(ap);
  endfunction

endclass : gpio_agent
