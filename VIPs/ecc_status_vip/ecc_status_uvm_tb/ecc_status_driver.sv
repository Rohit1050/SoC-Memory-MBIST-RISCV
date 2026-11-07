// =============================================================================
// ecc_status_driver.sv — ECC Status VIP Driver
//
// The four ECC status pins (dccm_ecc_single_error_o etc.) are all OUTPUTS from
// the SoC — the VIP cannot drive them.  Fault injection is done via memory
// model backdoor tasks (force/release on DCCM/ICCM internal nodes) directly
// from the test/tb_top.
//
// The driver's role here is to carry fault-injection "commands" from sequences
// to the test layer by setting fields on the item and returning.  Actual memory
// forcing is done in tb_top via the inject_fault() task which is triggered
// by the test after item_done() is called.
//
// This keeps the UVM sequence/driver handshake intact while delegating the
// RTL-level forcing to the tb_top module where hierarchical references are
// visible.
// =============================================================================
class ecc_status_driver extends uvm_driver #(ecc_status_item);

  virtual ecc_status_if vif;

  `uvm_component_utils(ecc_status_driver)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db #(virtual ecc_status_if)::get(this, "", "vif", vif))
      `uvm_fatal("ECC_DRV", "Cannot find ecc_status_if in config DB")
  endfunction

  // -------------------------------------------------------
  // run_phase — pass items through; fault injection is TB-side
  // -------------------------------------------------------
  task run_phase(uvm_phase phase);
    forever begin
      seq_item_port.get_next_item(req);
      // Wait one clock to allow tb_top to act on req.test_type
      // (tb_top polls a shared mailbox or waits for a trigger event)
      @(posedge vif.clk);
      seq_item_port.item_done();
      `uvm_info("ECC_DRV",
        $sformatf("Item dispatched: type=%s", req.test_type.name()), UVM_HIGH)
    end
  endtask

endclass : ecc_status_driver
