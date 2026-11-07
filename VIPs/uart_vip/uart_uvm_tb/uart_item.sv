// =============================================================================
// uart_item.sv — UART VIP Sequence Item
// Represents one complete UART byte frame to send on uart_rx_i.
// =============================================================================
`timescale 1ns/1ps

class uart_item extends uvm_sequence_item;

  // ── Frame payload ──────────────────────────────────────────────────────────
  rand bit [7:0] data;          // byte to transmit

  // ── Frame format (match firmware: 8N1 by default) ─────────────────────────
  rand bit       parity_en;     // 0 = no parity (N), 1 = parity enabled
  rand bit       parity_mode;   // 0 = odd,  1 = even  (only used when parity_en=1)
  rand bit       stop_bits;     // 0 = 1 stop bit, 1 = 2 stop bits

  // ── Default constraints: 8N1 ──────────────────────────────────────────────
  constraint c_8n1 {
    parity_en   == 1'b0;
    parity_mode == 1'b0;
    stop_bits   == 1'b0;
  }

  `uvm_object_utils_begin(uart_item)
    `uvm_field_int(data,        UVM_ALL_ON)
    `uvm_field_int(parity_en,   UVM_ALL_ON)
    `uvm_field_int(parity_mode, UVM_ALL_ON)
    `uvm_field_int(stop_bits,   UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "uart_item");
    super.new(name);
  endfunction

  virtual function string convert2string();
    return $sformatf("data=0x%02h parity_en=%0b parity_mode=%0b stop_bits=%0b",
                     data, parity_en, parity_mode, stop_bits);
  endfunction

endclass : uart_item
