// =============================================================================
// uart_agent.sv — UART VIP Agent
// =============================================================================
`timescale 1ns/1ps

class uart_agent extends uvm_agent;
  uart_driver    drv;
  uart_monitor   mon;
  uart_sequencer seqr;

  // Analysis port that re-publishes each frame the driver sends
  // (so the scoreboard can queue expected values)
  uvm_analysis_port #(uart_item) drv_ap;

  `uvm_component_utils(uart_agent)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    drv  = uart_driver::type_id::create("drv",  this);
    mon  = uart_monitor::type_id::create("mon",  this);
    seqr = uart_sequencer::type_id::create("seqr", this);
    drv_ap = new("drv_ap", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    drv.seq_item_port.connect(seqr.seq_item_export);
    // Forward driver items out through the agent's analysis port
    drv.ap.connect(drv_ap);
  endfunction

endclass : uart_agent
