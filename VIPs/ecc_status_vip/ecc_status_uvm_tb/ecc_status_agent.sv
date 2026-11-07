// =============================================================================
// ecc_status_agent.sv — ECC Status VIP Agent
// =============================================================================
class ecc_status_agent extends uvm_agent;

  ecc_status_driver     drv;
  ecc_status_monitor    mon;
  ecc_status_sequencer  seqr;

  uvm_analysis_port #(ecc_status_item) ap;

  `uvm_component_utils(ecc_status_agent)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    drv  = ecc_status_driver   ::type_id::create("drv",  this);
    mon  = ecc_status_monitor  ::type_id::create("mon",  this);
    seqr = ecc_status_sequencer::type_id::create("seqr", this);
    ap   = new("ap", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(seqr.seq_item_export);
    mon.ap.connect(ap);
  endfunction

endclass : ecc_status_agent
