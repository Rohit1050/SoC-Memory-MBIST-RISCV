// =============================================================================
// gpio_monitor.sv — GPIO VIP Monitor
// Samples gpio_out_o after each posedge clock and publishes gpio_item objects.
// Also tracks gpio_in_i for GPIO_INPUT_SYNC verification.
//
// The monitor does NOT sample on every cycle — it waits for a "capture trigger"
// via the trigger_capture event, which is raised by the sequence/test after
// programming GPIO_DIR and GPIO_OUT registers.
// =============================================================================
class gpio_monitor extends uvm_monitor;

  virtual gpio_if vif;

  uvm_analysis_port #(gpio_item) ap;

  // Trigger — test raises this after writing GPIO_DIR/OUT via AXI BFM
  event trigger_capture;

  // Current config expected by the monitor (set by test)
  bit [7:0] cfg_dir;
  bit [7:0] cfg_out;
  bit [7:0] cfg_in_drive;
  gpio_test_e cfg_test_type;

  `uvm_component_utils(gpio_monitor)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db #(virtual gpio_if)::get(this, "", "vif", vif))
      `uvm_fatal("GPIO_MON", "Cannot find gpio_if in config DB")
  endfunction

  // -------------------------------------------------------
  // run_phase — wait for triggers and sample
  // -------------------------------------------------------
  task run_phase(uvm_phase phase);
    forever begin
      // Wait until the test/sequence triggers a capture
      @(trigger_capture);
      // Allow DUT combinational logic to settle (1 clock after trigger)
      @(vif.monitor_cb);
      capture_sample();
    end
  endtask

  // -------------------------------------------------------
  // capture_sample — read gpio_out_o and publish
  // -------------------------------------------------------
  task capture_sample();
    gpio_item item;
    item = gpio_item::type_id::create("mon_item");

    item.axil_dir      = cfg_dir;
    item.axil_out      = cfg_out;
    item.gpio_in_drive = cfg_in_drive;
    item.test_type     = cfg_test_type;
    item.gpio_out_exp  = cfg_dir & cfg_out; // hardware gate: DIR & OUT
    item.gpio_out_obs  = vif.monitor_cb.gpio_out_o;
    // gpio_in_obs is filled in by the test after AXI read of GPIO_IN register
    item.gpio_in_obs   = 8'hFF; // placeholder; scoreboard checks gpio_out

    `uvm_info("GPIO_MON", item.convert2string(), UVM_MEDIUM)
    ap.write(item);
  endtask

endclass : gpio_monitor
