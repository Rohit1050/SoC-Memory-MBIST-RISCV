// =============================================================================
// gpio_driver.sv — GPIO VIP Driver
// Drives gpio_in_i with the value from each gpio_item.
// AXI-Lite register writes (GPIO_DIR, GPIO_OUT) are handled by the test/sequence
// via tasks in the tb_top or a separate BFM instance.  The driver's job is
// exclusively to control the *external input pins* (gpio_in_i).
// =============================================================================
class gpio_driver extends uvm_driver #(gpio_item);

  virtual gpio_if vif;

  `uvm_component_utils(gpio_driver)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db #(virtual gpio_if)::get(this, "", "vif", vif))
      `uvm_fatal("GPIO_DRV", "Cannot find gpio_if in config DB")
  endfunction

  task run_phase(uvm_phase phase);
    // Default: all GPIO inputs deasserted
    vif.driver_cb.gpio_in_i <= 8'h00;

    forever begin
      seq_item_port.get_next_item(req);
      drive_gpio_in(req);
      seq_item_port.item_done();
    end
  endtask

  // -------------------------------------------------------
  // drive_gpio_in — apply gpio_in_i value from item
  // Holds the value for 4 clock cycles so the 2-flop synchroniser
  // inside the DUT has time to latch it (GPIO_INPUT_SYNC test).
  // -------------------------------------------------------
  task drive_gpio_in(gpio_item item);
    // Apply stimulus
    vif.driver_cb.gpio_in_i <= item.gpio_in_drive;
    // Hold for at least 4 cycles (2 sync flops + 2 margin)
    repeat(4) @(vif.driver_cb);
    `uvm_info("GPIO_DRV",
      $sformatf("Drove gpio_in_i=0x%02h for test %s", item.gpio_in_drive, item.test_type.name()),
      UVM_HIGH)
  endtask

endclass : gpio_driver
