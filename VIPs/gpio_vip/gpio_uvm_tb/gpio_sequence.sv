// =============================================================================
// gpio_sequence.sv — GPIO VIP Sequences
// One sequence per "External to SoC" GPIO test case.
//
//  gpio_walking_ones_seq   — GPIO_DIR_WALKING_ONES
//  gpio_walking_zeros_seq  — GPIO_DIR_WALKING_ZEROS
//  gpio_checkerboard_seq   — GPIO_OUT_CHECKERBOARD
//  gpio_output_gating_seq  — GPIO_OUTPUT_GATING
//  gpio_input_sync_seq     — GPIO_INPUT_SYNC
//
// Each sequence builds gpio_item objects for the driver (gpio_in_i stimulus)
// and sets cfg_* fields on the monitor so it knows what DIR/OUT values were
// written via the AXI BFM (handled in tb_top / test).
//
// Convention: the test task writes GPIO_DIR / GPIO_OUT via AXI BFM,
//             then raises monitor.trigger_capture, then calls the sequence.
// =============================================================================

// ---------------------------------------------------------------------------
// GPIO_DIR_WALKING_ONES
// For each bit i (0-7): set DIR[i]=1, OUT[i]=1; expect gpio_out_o[i]=1.
// All other bits DIR=0 so they should be 0 regardless.
// ---------------------------------------------------------------------------
class gpio_walking_ones_seq extends uvm_sequence #(gpio_item);
  `uvm_object_utils(gpio_walking_ones_seq)

  function new(string name = "gpio_walking_ones_seq");
    super.new(name);
  endfunction

  task body();
    gpio_item item;
    for (int i = 0; i < 8; i++) begin
      item = gpio_item::type_id::create($sformatf("walk1_bit%0d", i));
      item.test_type     = DIR_WALKING_ONES;
      item.axil_dir      = 8'h01 << i;   // one hot
      item.axil_out      = 8'hFF;         // all output bits set
      item.gpio_in_drive = 8'h00;         // not used in this test
      item.gpio_out_exp  = item.axil_dir & item.axil_out; // = 1 << i

      start_item(item);
      finish_item(item);
      `uvm_info("GPIO_WALK1_SEQ",
        $sformatf("Bit %0d: DIR=0x%02h OUT=0xFF EXP_OUT=0x%02h", i, item.axil_dir, item.gpio_out_exp),
        UVM_MEDIUM)
    end
    `uvm_info("GPIO_WALK1_SEQ", "GPIO_DIR_WALKING_ONES complete", UVM_LOW)
  endtask

endclass : gpio_walking_ones_seq

// ---------------------------------------------------------------------------
// GPIO_DIR_WALKING_ZEROS
// Full DIR=0xFF; then walk a zero through each bit; expect the corresponding
// gpio_out_o bit to go low.
// ---------------------------------------------------------------------------
class gpio_walking_zeros_seq extends uvm_sequence #(gpio_item);
  `uvm_object_utils(gpio_walking_zeros_seq)

  function new(string name = "gpio_walking_zeros_seq");
    super.new(name);
  endfunction

  task body();
    gpio_item item;
    for (int i = 0; i < 8; i++) begin
      item = gpio_item::type_id::create($sformatf("walk0_bit%0d", i));
      item.test_type     = DIR_WALKING_ZEROS;
      item.axil_dir      = 8'hFF & ~(8'h01 << i); // explicit 8-bit mask
      item.axil_out      = 8'hFF;
      item.gpio_in_drive = 8'h00;
      item.gpio_out_exp  = item.axil_dir & item.axil_out; // bit i = 0

      start_item(item);
      finish_item(item);
      `uvm_info("GPIO_WALK0_SEQ",
        $sformatf("Bit %0d: DIR=0x%02h OUT=0xFF EXP_OUT=0x%02h", i, item.axil_dir, item.gpio_out_exp),
        UVM_MEDIUM)
    end
    `uvm_info("GPIO_WALK0_SEQ", "GPIO_DIR_WALKING_ZEROS complete", UVM_LOW)
  endtask

endclass : gpio_walking_zeros_seq

// ---------------------------------------------------------------------------
// GPIO_OUT_CHECKERBOARD
// DIR=0xFF; GPIO_OUT = 0xA5 then 0x5A; gpio_out_o must match in both cases.
// ---------------------------------------------------------------------------
class gpio_checkerboard_seq extends uvm_sequence #(gpio_item);
  `uvm_object_utils(gpio_checkerboard_seq)

  function new(string name = "gpio_checkerboard_seq");
    super.new(name);
  endfunction

  task body();
    gpio_item item;
    bit [7:0] patterns [2] = '{8'hA5, 8'h5A};

    foreach (patterns[i]) begin
      item = gpio_item::type_id::create($sformatf("checker_0x%02h", patterns[i]));
      item.test_type     = OUT_CHECKERBOARD;
      item.axil_dir      = 8'hFF;        // all outputs enabled
      item.axil_out      = patterns[i];
      item.gpio_in_drive = 8'h00;
      item.gpio_out_exp  = 8'hFF & patterns[i]; // = patterns[i]

      start_item(item);
      finish_item(item);
      `uvm_info("GPIO_CB_SEQ",
        $sformatf("Checkerboard DIR=0xFF OUT=0x%02h EXP=0x%02h", item.axil_out, item.gpio_out_exp),
        UVM_MEDIUM)
    end
    `uvm_info("GPIO_CB_SEQ", "GPIO_OUT_CHECKERBOARD complete", UVM_LOW)
  endtask

endclass : gpio_checkerboard_seq

// ---------------------------------------------------------------------------
// GPIO_OUTPUT_GATING
// DIR=0x0F, OUT=0xFF; expected gpio_out_o = 0x0F (upper nibble gated off).
// Then DIR=0xF0, OUT=0xFF; expected gpio_out_o = 0xF0.
// ---------------------------------------------------------------------------
class gpio_output_gating_seq extends uvm_sequence #(gpio_item);
  `uvm_object_utils(gpio_output_gating_seq)

  function new(string name = "gpio_output_gating_seq");
    super.new(name);
  endfunction

  task body();
    gpio_item item;

    // Step 1: lower nibble outputs only
    item = gpio_item::type_id::create("gate_lower");
    item.test_type     = OUTPUT_GATING;
    item.axil_dir      = 8'h0F;
    item.axil_out      = 8'hFF;
    item.gpio_in_drive = 8'h00;
    item.gpio_out_exp  = 8'h0F;
    start_item(item);
    finish_item(item);

    // Step 2: upper nibble outputs only
    item = gpio_item::type_id::create("gate_upper");
    item.test_type     = OUTPUT_GATING;
    item.axil_dir      = 8'hF0;
    item.axil_out      = 8'hFF;
    item.gpio_in_drive = 8'h00;
    item.gpio_out_exp  = 8'hF0;
    start_item(item);
    finish_item(item);

    // Step 3: arbitrary pattern — DIR=0xAA, OUT=0x55 → EXP=0x00
    item = gpio_item::type_id::create("gate_mixed");
    item.test_type     = OUTPUT_GATING;
    item.axil_dir      = 8'hAA; // 1010_1010
    item.axil_out      = 8'h55; // 0101_0101
    item.gpio_in_drive = 8'h00;
    item.gpio_out_exp  = 8'h00; // AND = 0
    start_item(item);
    finish_item(item);

    `uvm_info("GPIO_GATE_SEQ", "GPIO_OUTPUT_GATING complete", UVM_LOW)
  endtask

endclass : gpio_output_gating_seq

// ---------------------------------------------------------------------------
// GPIO_INPUT_SYNC
// Drive gpio_in_i with a value, wait 2+ clock edges, then check GPIO_IN register.
// The driver holds the value; the test reads back via AXI and populates gpio_in_obs.
// ---------------------------------------------------------------------------
class gpio_input_sync_seq extends uvm_sequence #(gpio_item);
  `uvm_object_utils(gpio_input_sync_seq)

  function new(string name = "gpio_input_sync_seq");
    super.new(name);
  endfunction

  task body();
    gpio_item item;
    bit [7:0] drive_values [4] = '{8'hA5, 8'h5A, 8'hFF, 8'h00};

    foreach (drive_values[i]) begin
      item = gpio_item::type_id::create($sformatf("insync_0x%02h", drive_values[i]));
      item.test_type     = INPUT_SYNC;
      item.axil_dir      = 8'h00;        // all pins as inputs
      item.axil_out      = 8'h00;
      item.gpio_in_drive = drive_values[i];
      item.gpio_out_exp  = 8'h00;        // no output (all inputs)

      start_item(item);
      finish_item(item);
      // After item_done the driver has held gpio_in_i for 4 cycles.
      // The test reads GPIO_IN register and fills gpio_in_obs before
      // raising trigger_capture (done in the test task).
      `uvm_info("GPIO_ISYNC_SEQ",
        $sformatf("Driving gpio_in_i=0x%02h", item.gpio_in_drive), UVM_MEDIUM)
    end
    `uvm_info("GPIO_ISYNC_SEQ", "GPIO_INPUT_SYNC complete", UVM_LOW)
  endtask

endclass : gpio_input_sync_seq
