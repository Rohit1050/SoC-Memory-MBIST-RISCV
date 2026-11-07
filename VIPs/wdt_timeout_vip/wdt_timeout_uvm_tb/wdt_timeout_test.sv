// =============================================================================
// wdt_timeout_test.sv — WDT Timeout VIP Test
//
// Runs three External-to-SoC WDT test cases:
//
//   TC1: WDT_TIMEOUT_RESET   — load=30, pretimeout=5, enable (no kick)
//                               → wdg_irq_pretimeout_o fires, then wdg_timeout_o fires
//
//   TC2: WDT_STATUS_STICKY   — TC1 side effect: timeout_occurred bit set
//                               → assert axi_aresetn: bit still 1
//                               → assert por_rstn: bit clears to 0
//
//   TC3: wdg_irq_pretimeout_o sideband
//                               — verified as part of TC1 (pretimeout must precede timeout)
//
// WDT register addresses (base 0x4000_5000):
//   WDG_ENABLE     : 0x4000_5000
//   WDG_LOAD       : 0x4000_5004
//   WDG_KICK       : 0x4000_5008
//   WDG_STATUS     : 0x4000_5010
//   WDG_PRETIMEOUT : 0x4000_5014
// =============================================================================
class wdt_timeout_test extends uvm_test;

  wdt_timeout_env env;

  `uvm_component_utils(wdt_timeout_test)

  // WDT register addresses
  localparam bit [31:0] WDG_ENABLE     = 32'h4000_5000;
  localparam bit [31:0] WDG_LOAD       = 32'h4000_5004;
  localparam bit [31:0] WDG_KICK       = 32'h4000_5008;
  localparam bit [31:0] WDG_STATUS     = 32'h4000_5010;
  localparam bit [31:0] WDG_PRETIMEOUT = 32'h4000_5014;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = wdt_timeout_env::type_id::create("env", this);
  endfunction

  // -------------------------------------------------------
  // run_phase
  // -------------------------------------------------------
  task run_phase(uvm_phase phase);
    wdt_timeout_reset_seq  timeout_seq;
    wdt_status_sticky_seq  sticky_seq;

    phase.raise_objection(this);

    // ---- TC1: WDT_TIMEOUT_RESET (also covers pretimeout sideband) ----
    `uvm_info("WDT_TEST", "TC1: WDT_TIMEOUT_RESET + pretimeout sideband", UVM_NONE)
    env.agent.mon.expected_type = WDT_TIMEOUT_RESET_TC;
    env.agent.mon.do_reset      = 1; // monitor clears counters at next posedge

    timeout_seq = wdt_timeout_reset_seq::type_id::create("timeout_seq");
    timeout_seq.start(env.agent.seqr);
    // tb_top programs WDG_LOAD=30, WDG_PRETIMEOUT=5, WDG_ENABLE=1
    // Wait for wdg_timeout_o to assert (max load+5 cycles)
    repeat(60) @(posedge env.agent.drv.vif.clk);

    if (!env.agent.mon.timeout_seen)
      `uvm_error("WDT_TEST", "TC1: wdg_timeout_o did not assert within 60 cycles!")
    if (!env.agent.mon.pretimeout_seen)
      `uvm_error("WDT_TEST", "TC1: wdg_irq_pretimeout_o did not assert!")
    else
      `uvm_info("WDT_TEST",
        $sformatf("TC1: pretimeout @cyc%0d, timeout @cyc%0d — gap=%0d",
          env.agent.mon.pretimeout_cycle,
          env.agent.mon.timeout_cycle,
          env.agent.mon.timeout_cycle - env.agent.mon.pretimeout_cycle), UVM_NONE)

    // ---- TC2: WDT_STATUS_STICKY ----
    // Prerequisite: wdg_timeout_o already fired in TC1 → timeout_occurred = 1
    `uvm_info("WDT_TEST", "TC2: WDT_STATUS_STICKY", UVM_NONE)
    env.agent.mon.expected_type = WDT_STATUS_STICKY_TC;

    sticky_seq = wdt_status_sticky_seq::type_id::create("sticky_seq");
    sticky_seq.start(env.agent.seqr);
    // tb_top handles:
    //   1. Assert axi_aresetn (warm reset, deassert after 5 cycles)
    //   2. Wait for reset to release then read WDG_STATUS via AXI
    //   3. Verify WDG_STATUS[0] == 1 (survived warm reset)
    //   4. Assert por_rstn (cold reset, deassert after 5 cycles)
    //   5. Read WDG_STATUS → verify bit0 == 0
    // Wait for tb_top to complete the reset dance (≈ 30 cycles)
    repeat(50) @(posedge env.agent.drv.vif.clk);

    `uvm_info("WDT_TEST", "All WDT external tests complete", UVM_NONE)
    phase.drop_objection(this);
  endtask

endclass : wdt_timeout_test
