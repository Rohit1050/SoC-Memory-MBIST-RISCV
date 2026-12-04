// =============================================================================
// uart_sequence.sv — UART VIP Sequences
// Sends real byte values into uart_rx_i to exercise the DUT's RX path.
// =============================================================================
`timescale 1ns/1ps

// ── Base sequence: sends a configurable byte array ───────────────────────────
class uart_base_sequence extends uvm_sequence #(uart_item);
  `uvm_object_utils(uart_base_sequence)

  // Bytes to transmit — override in derived sequences
  byte unsigned payload[$];

  function new(string name = "uart_base_sequence");
    super.new(name);
    // Default: send 'H','e','l','l','o' as a quick smoke test
    payload = {8'h48, 8'h65, 8'h6C, 8'h6C, 8'h6F};
  endfunction

  task body();
    uart_item item;
    foreach (payload[i]) begin
      item = uart_item::type_id::create($sformatf("item_%0d", i));
      start_item(item);
      // 8N1 — matches firmware default after UART_LCR = 0x03
      item.data        = payload[i];
      item.parity_en   = 1'b0;
      item.parity_mode = 1'b0;
      item.stop_bits   = 1'b0;
      finish_item(item);
      `uvm_info(get_type_name(),
        $sformatf("Sent byte [%0d]: 0x%02h ('%s')", i, payload[i],
                  (payload[i] >= 8'h20 && payload[i] <= 8'h7E) ?
                    $sformatf("%c", payload[i]) : "."),
        UVM_MEDIUM)
    end
  endtask

endclass : uart_base_sequence

// ── A-Z sequence: mirrors the firmware's UART_TX_THRE_POLL test ──────────────
class uart_az_sequence extends uart_base_sequence;
  `uvm_object_utils(uart_az_sequence)

  function new(string name = "uart_az_sequence");
    super.new(name);
    payload.delete();
    for (byte unsigned c = "A"; c <= "Z"; c++)
      payload.push_back(c);
  endfunction

endclass : uart_az_sequence

// ── Parity test sequence: matches firmware UART_LCR_PARITY bytes ─────────────
class uart_parity_sequence extends uvm_sequence #(uart_item);
  `uvm_object_utils(uart_parity_sequence)

  function new(string name = "uart_parity_sequence");
    super.new(name);
  endfunction

  task body();
    uart_item item;
    // Odd parity (parity_mode=0): matches firmware 8O1 (LCR=0x0B)
    begin
      automatic bit [7:0] odd_bytes[3] = '{8'h55, 8'hAA, 8'h01};
      foreach (odd_bytes[i]) begin
        item = uart_item::type_id::create($sformatf("odd_%0d", i));
        start_item(item);
        item.data        = odd_bytes[i];
        item.parity_en   = 1'b1;
        item.parity_mode = 1'b0;  // odd
        item.stop_bits   = 1'b0;
        finish_item(item);
      end
    end
    // Even parity (parity_mode=1): matches firmware 8E1 (LCR=0x1B)
    begin
      automatic bit [7:0] even_bytes[3] = '{8'h55, 8'hAA, 8'h01};
      foreach (even_bytes[i]) begin
        item = uart_item::type_id::create($sformatf("even_%0d", i));
        start_item(item);
        item.data        = even_bytes[i];
        item.parity_en   = 1'b1;
        item.parity_mode = 1'b1;  // even
        item.stop_bits   = 1'b0;
        finish_item(item);
      end
    end
  endtask

endclass : uart_parity_sequence

// ── Pattern sequence: sends data 0xA5 to the DUT RX pin (8N1) ─────────────────
class uart_rx_tx_pattern_sequence extends uvm_sequence #(uart_item);
  `uvm_object_utils(uart_rx_tx_pattern_sequence)

  function new(string name = "uart_rx_tx_pattern_sequence");
    super.new(name);
  endfunction

  task body();
    uart_item item;
    // No boot delay needed in standalone VIP — DUT is already initialised.
    // (The 2 ms delay in the base sequence is only needed for full-SoC runs.)

    item = uart_item::type_id::create("item_a5");
    start_item(item);
    item.data        = 8'hA5; // Pattern data 0xA5 (1010_0101)
    item.parity_en   = 1'b0;  // 8N1
    item.parity_mode = 1'b0;
    item.stop_bits   = 1'b0;
    finish_item(item);
    `uvm_info(get_type_name(),
      $sformatf("[SEQ] Successfully drove pattern byte 0xA5 into DUT via uart_rx_i"), UVM_NONE)
  endtask
endclass : uart_rx_tx_pattern_sequence

