// =============================================================================
// wdt_timeout_driver.sv — WDT Timeout VIP Driver
//
// wdg_timeout_o and wdg_irq_pretimeout_o are both outputs FROM the SoC —
// the VIP cannot drive them directly.  Register stimulus (WDG_LOAD, WDG_ENABLE,
// WDG_KICK, WDG_PRETIMEOUT, WDG_STATUS) is done via AXI-Lite BFM tasks in
// tb_top.
//
// The driver's role is identical to the ECC driver: it receives items from the
// sequencer, waits one clock (giving tb_top time to react), then calls item_done.
// The test coordinates the AXI writes with the item flow via a shared event.
// =============================================================================
class wdt_timeout_driver extends uvm_driver #(wdt_timeout_item);

  virtual wdt_timeout_if vif;

  `uvm_component_utils(wdt_timeout_driver)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db #(virtual wdt_timeout_if)::get(this, "", "vif", vif))
      `uvm_fatal("WDT_DRV", "Cannot find wdt_timeout_if in config DB")
  endfunction

  task run_phase(uvm_phase phase);
    forever begin
      seq_item_port.get_next_item(req);
      // Wait one clock; tb_top reacts to req.test_type concurrently
      @(posedge vif.clk);
      seq_item_port.item_done();
      `uvm_info("WDT_DRV",
        $sformatf("Item dispatched: %s", req.test_type.name()), UVM_HIGH)
    end
  endtask

endclass : wdt_timeout_driver
