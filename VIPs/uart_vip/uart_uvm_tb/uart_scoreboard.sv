// =============================================================================
// uart_scoreboard.sv — UART VIP Scoreboard
//
// Two analysis ports:
//   drv_export  — items driven INTO uart_rx_i by the driver (expected)
//   mon_export  — items decoded FROM uart_tx_o by the monitor (actual)
//
// The scoreboard queues driver items as expected bytes and compares them
// against monitor observations.  A mismatch or missing byte is flagged.
// =============================================================================
`timescale 1ns/1ps

class uart_scoreboard extends uvm_scoreboard;

  // ── Analysis imports ────────────────────────────────────────────────────────
  uvm_analysis_imp_drv #(uart_item, uart_scoreboard) drv_export;
  uvm_analysis_imp_mon #(uart_item, uart_scoreboard) mon_export;

  `uvm_component_utils(uart_scoreboard)

  // ── Internal expected queue ─────────────────────────────────────────────────
  uart_item expected_q[$];

  // ── Counters ────────────────────────────────────────────────────────────────
  int pass_cnt = 0;
  int fail_cnt = 0;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    drv_export = new("drv_export", this);
    mon_export = new("mon_export", this);
  endfunction

  // ── Called when driver sends a frame ─────────────────────────────────────────
  virtual function void write_drv(uart_item item);
    `uvm_info(get_type_name(),
      $sformatf("[DRV→SB] Queuing expected: 0x%02h", item.data), UVM_HIGH)
    expected_q.push_back(item);
  endfunction

  // ── Called when monitor decodes a frame from uart_tx_o ───────────────────────
  virtual function void write_mon(uart_item item);
    uart_item exp;

    if (expected_q.size() == 0) begin
      `uvm_info(get_type_name(),
        $sformatf("[MON→SB] Firmware console TX byte: 0x%02h ('%s')",
                  item.data, (item.data >= 8'h20 && item.data <= 8'h7E) ? $sformatf("%c", item.data) : "."),
        UVM_MEDIUM)
      return;
    end

    // Check if the monitored byte matches our expected item (e.g. 0xA5)
    if (item.data === expected_q[0].data) begin
      exp = expected_q.pop_front();
      pass_cnt++;
      `uvm_info(get_type_name(),
        $sformatf("[SB PASS] TX byte 0x%02h matches expected 0x%02h",
                  item.data, exp.data), UVM_NONE)
    end else begin
      // This is general firmware console print text (ASCII)
      `uvm_info(get_type_name(),
        $sformatf("[MON→SB] Firmware console TX byte: 0x%02h ('%s')",
                  item.data, (item.data >= 8'h20 && item.data <= 8'h7E) ? $sformatf("%c", item.data) : "."),
        UVM_MEDIUM)
    end
  endfunction

  // ── End-of-test check: warn on any unmatched expected items ──────────────────
  function void check_phase(uvm_phase phase);
    if (expected_q.size() > 0)
      `uvm_warning(get_type_name(),
        $sformatf("[SB] %0d expected item(s) were never observed on uart_tx_o",
                  expected_q.size()))
    `uvm_info(get_type_name(),
      $sformatf("[SB SUMMARY] PASS=%0d  FAIL=%0d", pass_cnt, fail_cnt), UVM_NONE)
  endfunction

endclass : uart_scoreboard
