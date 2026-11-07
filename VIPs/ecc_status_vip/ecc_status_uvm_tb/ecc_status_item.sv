// =============================================================================
// ecc_status_item.sv — ECC Status VIP Sequence Item
// NOTE: ecc_test_e enum is declared at file scope so all VIP classes can
//       reference it without a class-scope qualifier (VCS requirement).
// =============================================================================

// Package-scope enum — must be outside class body
typedef enum bit [2:0] {
  SPURIOUS_CHECK,       // BOOT_NO_SPURIOUS_ECC  — no errors expected
  DCCM_SINGLE_INJECT,   // ECC_DCCM_SINGLE_BIT   — single_error must assert
  DCCM_DOUBLE_INJECT,   // ECC_DCCM_DOUBLE_BIT   — double_error must assert
  ICCM_SINGLE_INJECT,   // ECC_ICCM_SINGLE_BIT   — iccm single_error must assert
  MBIST_INDIRECT_SINGLE // DCCM_MBIST_INDIRECT   — single but pass_fail==0
} ecc_test_e;

class ecc_status_item extends uvm_sequence_item;

  // -------------------------------------------------------
  // Observed ECC status signals (captured by monitor)
  // -------------------------------------------------------
  bit dccm_ecc_single_error_o;
  bit dccm_ecc_double_error_o;
  bit iccm_ecc_single_error_o;
  bit iccm_ecc_double_error_o;

  // -------------------------------------------------------
  // Fault injection context (set by test/sequence)
  // -------------------------------------------------------
  ecc_test_e test_type;

  // Cycle number at which this snapshot was captured
  int unsigned cycle_stamp;

  // -------------------------------------------------------
  // UVM infrastructure
  // -------------------------------------------------------
  `uvm_object_utils_begin(ecc_status_item)
    `uvm_field_int  (dccm_ecc_single_error_o, UVM_ALL_ON)
    `uvm_field_int  (dccm_ecc_double_error_o, UVM_ALL_ON)
    `uvm_field_int  (iccm_ecc_single_error_o, UVM_ALL_ON)
    `uvm_field_int  (iccm_ecc_double_error_o, UVM_ALL_ON)
    `uvm_field_enum (ecc_test_e, test_type,   UVM_ALL_ON)
    `uvm_field_int  (cycle_stamp,             UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "ecc_status_item");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf(
      "ECC_ITEM [%s] @cyc%0d DCCM_S=%0b DCCM_D=%0b ICCM_S=%0b ICCM_D=%0b",
      test_type.name(), cycle_stamp,
      dccm_ecc_single_error_o, dccm_ecc_double_error_o,
      iccm_ecc_single_error_o, iccm_ecc_double_error_o
    );
  endfunction

endclass : ecc_status_item
