// =============================================================================
// uart_env.sv — UART VIP Environment
// =============================================================================
`timescale 1ns/1ps

class uart_env extends uvm_env;
  uart_agent      agent;
  uart_scoreboard sb;
  `uvm_component_utils(uart_env)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    agent = uart_agent::type_id::create("agent", this);
    sb    = uart_scoreboard::type_id::create("sb",    this);
  endfunction

  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    // Driver items → scoreboard expected queue
    agent.drv_ap.connect(sb.drv_export);
    // Monitor items (decoded from uart_tx_o) → scoreboard actual
    agent.mon.ap.connect(sb.mon_export);
  endfunction

endclass : uart_env
