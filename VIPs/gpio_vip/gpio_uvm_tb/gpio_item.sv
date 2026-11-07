// =============================================================================
// gpio_item.sv — GPIO VIP Sequence Item
// NOTE: gpio_test_e enum is declared at package scope (in gpio_pkg.sv).
//       It is referenced here as gpio_test_e.
// =============================================================================

// Package-scope enum — declared here as a standalone type so it is visible
// to gpio_item, gpio_monitor, gpio_scoreboard, gpio_sequence, and gpio_test
// without being nested inside a class (which causes VCS elaboration errors).
typedef enum bit [2:0] {
  DIR_WALKING_ONES,
  DIR_WALKING_ZEROS,
  OUT_CHECKERBOARD,
  OUTPUT_GATING,
  INPUT_SYNC
} gpio_test_e;

class gpio_item extends uvm_sequence_item;

  // -------------------------------------------------------
  // Stimulus / Expected fields
  // -------------------------------------------------------
  rand bit [7:0] axil_dir;       // written to GPIO_DIR register
  rand bit [7:0] axil_out;       // written to GPIO_OUT register
  rand bit [7:0] gpio_in_drive;  // driven on gpio_in_i external pins

  // Expected output: DIR & OUT (hardware gate)
  bit [7:0] gpio_out_exp;

  // -------------------------------------------------------
  // Observation fields (set by monitor)
  // -------------------------------------------------------
  bit [7:0] gpio_out_obs;  // sampled gpio_out_o
  bit [7:0] gpio_in_obs;   // read back from GPIO_IN register

  // -------------------------------------------------------
  // Transaction type tag
  // -------------------------------------------------------
  rand gpio_test_e test_type;

  // -------------------------------------------------------
  // UVM infrastructure
  // -------------------------------------------------------
  `uvm_object_utils_begin(gpio_item)
    `uvm_field_int  (axil_dir,      UVM_ALL_ON)
    `uvm_field_int  (axil_out,      UVM_ALL_ON)
    `uvm_field_int  (gpio_in_drive, UVM_ALL_ON)
    `uvm_field_int  (gpio_out_exp,  UVM_ALL_ON)
    `uvm_field_int  (gpio_out_obs,  UVM_ALL_ON)
    `uvm_field_int  (gpio_in_obs,   UVM_ALL_ON)
    `uvm_field_enum (gpio_test_e, test_type, UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "gpio_item");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf(
      "GPIO_ITEM [%s] DIR=0x%02h OUT=0x%02h IN_DRV=0x%02h OUT_EXP=0x%02h OUT_OBS=0x%02h IN_OBS=0x%02h",
      test_type.name(), axil_dir, axil_out, gpio_in_drive,
      gpio_out_exp, gpio_out_obs, gpio_in_obs
    );
  endfunction

endclass : gpio_item
