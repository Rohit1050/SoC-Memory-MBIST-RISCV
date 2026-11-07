// =============================================================================
// ecc_status_sequencer.sv — ECC Status VIP Sequencer
// Standard sequencer parameterised on ecc_status_item.
// =============================================================================
class ecc_status_sequencer extends uvm_sequencer #(ecc_status_item);
  `uvm_component_utils(ecc_status_sequencer)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

endclass : ecc_status_sequencer
