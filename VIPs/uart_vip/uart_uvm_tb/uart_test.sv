// =============================================================================
// uart_test.sv — UART VIP Test
// =============================================================================
`timescale 1ns/1ps

class uart_test extends uvm_test;
  uart_env env;
  `uvm_component_utils(uart_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = uart_env::type_id::create("env", this);
  endfunction

  task run_phase(uvm_phase phase);
    uart_az_sequence seq;
    phase.raise_objection(this);

    seq = uart_az_sequence::type_id::create("seq");
    seq.start(env.agent.seqr);

    // Wait long enough for firmware to boot, init UART, and transmit.
    // Reset releases at ~700us; firmware UART init + first print takes
    // several thousand cycles at BAUD_DIV=4 (5 clks/bit).
    // 200ms @ 50MHz = 10_000_000 cycles → matches TB TIMEOUT_CYCLES.
    #200_000_000;

    phase.drop_objection(this);
  endtask

endclass : uart_test
