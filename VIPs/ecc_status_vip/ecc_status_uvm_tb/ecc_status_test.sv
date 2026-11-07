// =============================================================================
// ecc_status_test.sv — ECC Status VIP Test
//
// Runs five External-to-SoC ECC test cases in order:
//
//  TC1: BOOT_NO_SPURIOUS_ECC       — monitor 500 cycles after reset, no errors
//  TC2: ECC_DCCM_SINGLE_BIT        — inject 1-bit DCCM fault, single_error asserts
//  TC3: ECC_DCCM_DOUBLE_BIT        — inject 2-bit DCCM fault, double_error asserts
//  TC4: ECC_ICCM_SINGLE_BIT        — inject 1-bit ICCM fault, iccm_single asserts
//  TC5: DCCM_MBIST_INDIRECT_SINGLE — 1-bit during MBIST; single asserts, pass_fail==0
//
// Fault injection for TC2-TC5 uses tb_top backdoor tasks:
//   inject_dccm_single_bit(addr) — flip one bit in DCCM behavioral model
//   inject_dccm_double_bit(addr) — flip two bits in DCCM behavioral model
//   inject_iccm_single_bit(addr) — flip one bit in ICCM behavioral model
//   start_mbist_scan()           — write MBIST_START via AXI BFM
//   read_mbist_pass_fail()       — read MBIST_PASS_FAIL register
//
// These are declared as imports (DPI or direct hierarchical calls from tb_top).
// =============================================================================
class ecc_status_test extends uvm_test;

  ecc_status_env env;

  `uvm_component_utils(ecc_status_test)

  // MBIST register constants (base 0x4000_3000)
  localparam bit [31:0] MBIST_START_ADDR     = 32'h4000_3000;
  localparam bit [31:0] MBIST_PASS_FAIL_ADDR = 32'h4000_3018;
  // DCCM / ICCM fault injection addresses (safe mid-range addresses)
  localparam bit [31:0] DCCM_FAULT_ADDR      = 32'h0008_1000;
  localparam bit [31:0] ICCM_FAULT_ADDR      = 32'h0004_1000;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = ecc_status_env::type_id::create("env", this);
  endfunction

  // -------------------------------------------------------
  // run_phase
  // -------------------------------------------------------
  task run_phase(uvm_phase phase);
    ecc_spurious_check_seq      spurious_seq;
    ecc_dccm_single_inject_seq  dccm_s_seq;
    ecc_dccm_double_inject_seq  dccm_d_seq;
    ecc_iccm_single_inject_seq  iccm_s_seq;
    ecc_mbist_indirect_seq      mbist_seq;

    phase.raise_objection(this);

    // ---- TC1: BOOT_NO_SPURIOUS_ECC ----
    // Switch monitor to WINDOW mode; it will watch 500 cycles autonomously.
    `uvm_info("ECC_TEST", "TC1: BOOT_NO_SPURIOUS_ECC — arming 500-cycle window", UVM_NONE)
    spurious_seq = ecc_spurious_check_seq::type_id::create("spurious_seq");
    spurious_seq.start(env.agent.seqr);
    // Wait for the monitor window to complete (500 clocks)
    repeat(510) @(posedge env.agent.drv.vif.clk);

    // ---- TC2: ECC_DCCM_SINGLE_BIT ----
    `uvm_info("ECC_TEST", "TC2: ECC_DCCM_SINGLE_BIT — injecting 1-bit DCCM fault", UVM_NONE)
    // Switch monitor back to continuous
    uvm_config_db #(string)::set(this, "*", "monitor_mode", "CONTINUOUS");
    env.agent.mon.monitor_mode  = "CONTINUOUS";
    env.agent.mon.expected_type = DCCM_SINGLE_INJECT;

    dccm_s_seq = ecc_dccm_single_inject_seq::type_id::create("dccm_s_seq");
    dccm_s_seq.start(env.agent.seqr);
    // tb_top will force a 1-bit flip in dccm_behavioral_model at DCCM_FAULT_ADDR
    // and then trigger a CPU read of that address to activate ECC correction.
    // We wait for the error flag to propagate (max 20 cycles)
    repeat(20) @(posedge env.agent.drv.vif.clk);
    if (!env.agent.drv.vif.dccm_ecc_single_error_o)
      `uvm_warning("ECC_TEST", "TC2: dccm_ecc_single_error_o not yet asserted after 20 cycles")

    // ---- TC3: ECC_DCCM_DOUBLE_BIT ----
    `uvm_info("ECC_TEST", "TC3: ECC_DCCM_DOUBLE_BIT — injecting 2-bit DCCM fault", UVM_NONE)
    env.agent.mon.expected_type = DCCM_DOUBLE_INJECT;

    dccm_d_seq = ecc_dccm_double_inject_seq::type_id::create("dccm_d_seq");
    dccm_d_seq.start(env.agent.seqr);
    repeat(20) @(posedge env.agent.drv.vif.clk);
    if (!env.agent.drv.vif.dccm_ecc_double_error_o)
      `uvm_warning("ECC_TEST", "TC3: dccm_ecc_double_error_o not yet asserted after 20 cycles")

    // ---- TC4: ECC_ICCM_SINGLE_BIT ----
    `uvm_info("ECC_TEST", "TC4: ECC_ICCM_SINGLE_BIT — injecting 1-bit ICCM fault", UVM_NONE)
    env.agent.mon.expected_type = ICCM_SINGLE_INJECT;

    iccm_s_seq = ecc_iccm_single_inject_seq::type_id::create("iccm_s_seq");
    iccm_s_seq.start(env.agent.seqr);
    repeat(20) @(posedge env.agent.drv.vif.clk);
    if (!env.agent.drv.vif.iccm_ecc_single_error_o)
      `uvm_warning("ECC_TEST", "TC4: iccm_ecc_single_error_o not yet asserted after 20 cycles")

    // ---- TC5: DCCM_MBIST_INDIRECT_SINGLE ----
    `uvm_info("ECC_TEST", "TC5: DCCM_MBIST_INDIRECT_SINGLE", UVM_NONE)
    env.agent.mon.expected_type = MBIST_INDIRECT_SINGLE;

    mbist_seq = ecc_mbist_indirect_seq::type_id::create("mbist_seq");
    mbist_seq.start(env.agent.seqr);
    // tb_top: kick off MBIST scan, inject 1-bit mid-scan, wait for done,
    // then verify pass_fail==0 (MBIST cannot see inline-corrected bit)
    // Allow enough time for a small MBIST window (e.g. 128-byte = 16 words * ~50 AXI cycles)
    repeat(2000) @(posedge env.agent.drv.vif.clk);

    `uvm_info("ECC_TEST", "All ECC status external tests complete", UVM_NONE)
    phase.drop_objection(this);
  endtask

endclass : ecc_status_test
