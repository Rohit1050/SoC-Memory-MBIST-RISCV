// =============================================================================
// gpio_scoreboard.sv — GPIO VIP Scoreboard
// Checks five "External to SoC" GPIO behaviours:
//
//  GPIO_DIR_WALKING_ONES  — gpio_out_o[i] high when DIR[i]=1, OUT[i]=1
//  GPIO_DIR_WALKING_ZEROS — gpio_out_o[i] low when DIR[i]=0 regardless of OUT
//  GPIO_OUT_CHECKERBOARD  — gpio_out_o = 0xA5 / 0x5A when DIR=0xFF
//  GPIO_OUTPUT_GATING     — gpio_out_o = DIR & OUT (e.g. DIR=0x0F OUT=0xFF → 0x0F)
//  GPIO_INPUT_SYNC        — gpio_in_obs matches gpio_in_drive after 2+ clock edges
// =============================================================================
class gpio_scoreboard extends uvm_scoreboard;

  uvm_analysis_imp #(gpio_item, gpio_scoreboard) analysis_export;

  int unsigned pass_cnt;
  int unsigned fail_cnt;
  int unsigned total;

  `uvm_component_utils(gpio_scoreboard)

  function new(string name, uvm_component parent);
    super.new(name, parent);
    analysis_export = new("analysis_export", this);
    pass_cnt = 0;
    fail_cnt = 0;
    total    = 0;
  endfunction

  // -------------------------------------------------------
  // write — called for each gpio_item from the monitor
  // -------------------------------------------------------
  function void write(gpio_item item);
    total++;
    `uvm_info("GPIO_SB", $sformatf("Checking #%0d: %s", total, item.convert2string()), UVM_MEDIUM)

    case (item.test_type)

      // --------------------------------------------------
      DIR_WALKING_ONES : begin
        // With DIR bit set and OUT bit set, gpio_out_o bit must be 1.
        // gpio_out_exp = DIR & OUT; for walking-ones DIR has exactly one bit.
        check_output_gating(item);
      end

      // --------------------------------------------------
      DIR_WALKING_ZEROS : begin
        // With DIR bit cleared, corresponding gpio_out_o bit must be 0.
        check_output_gating(item);
      end

      // --------------------------------------------------
      OUT_CHECKERBOARD : begin
        // DIR=0xFF; OUT alternates 0xA5 / 0x5A; gpio_out_o must match OUT.
        if (item.gpio_out_obs === item.gpio_out_exp) begin
          pass_cnt++;
          `uvm_info("GPIO_SB",
            $sformatf("CHECKERBOARD OK: OUT=0x%02h gpio_out_o=0x%02h",
              item.axil_out, item.gpio_out_obs), UVM_MEDIUM)
        end else begin
          fail_cnt++;
          `uvm_error("GPIO_SB",
            $sformatf("CHECKERBOARD FAIL: OUT=0x%02h exp=0x%02h got=0x%02h",
              item.axil_out, item.gpio_out_exp, item.gpio_out_obs))
        end
      end

      // --------------------------------------------------
      OUTPUT_GATING : begin
        // gpio_out_o must equal DIR & OUT exactly.
        check_output_gating(item);
      end

      // --------------------------------------------------
      INPUT_SYNC : begin
        // gpio_in_obs (read back via AXI from GPIO_IN register) must equal
        // the driven gpio_in_drive value.
        if (item.gpio_in_obs === item.gpio_in_drive) begin
          pass_cnt++;
          `uvm_info("GPIO_SB",
            $sformatf("INPUT_SYNC OK: driven=0x%02h readback=0x%02h",
              item.gpio_in_drive, item.gpio_in_obs), UVM_MEDIUM)
        end else begin
          fail_cnt++;
          `uvm_error("GPIO_SB",
            $sformatf("INPUT_SYNC FAIL: driven=0x%02h readback=0x%02h (sync not complete?)",
              item.gpio_in_drive, item.gpio_in_obs))
        end
      end

      default:
        `uvm_warning("GPIO_SB", $sformatf("Unknown test_type %s — skipping", item.test_type.name()))

    endcase
  endfunction

  // -------------------------------------------------------
  // check_output_gating — common check: gpio_out_o == DIR & OUT
  // -------------------------------------------------------
  function void check_output_gating(gpio_item item);
    if (item.gpio_out_obs === item.gpio_out_exp) begin
      pass_cnt++;
      `uvm_info("GPIO_SB",
        $sformatf("OUTPUT_GATE OK  [%s] DIR=0x%02h OUT=0x%02h EXP=0x%02h OBS=0x%02h",
          item.test_type.name(), item.axil_dir, item.axil_out,
          item.gpio_out_exp, item.gpio_out_obs),
        UVM_MEDIUM)
    end else begin
      fail_cnt++;
      `uvm_error("GPIO_SB",
        $sformatf("OUTPUT_GATE FAIL [%s] DIR=0x%02h OUT=0x%02h EXP=0x%02h GOT=0x%02h",
          item.test_type.name(), item.axil_dir, item.axil_out,
          item.gpio_out_exp, item.gpio_out_obs))
    end
  endfunction

  // -------------------------------------------------------
  // report_phase
  // -------------------------------------------------------
  function void report_phase(uvm_phase phase);
    `uvm_info("GPIO_SB", "=== GPIO VIP Scoreboard Summary ===", UVM_NONE)
    `uvm_info("GPIO_SB", $sformatf("  Total checks : %0d", total),    UVM_NONE)
    `uvm_info("GPIO_SB", $sformatf("  PASS         : %0d", pass_cnt), UVM_NONE)
    `uvm_info("GPIO_SB", $sformatf("  FAIL         : %0d", fail_cnt), UVM_NONE)
    if (fail_cnt == 0)
      `uvm_info("GPIO_SB", "*** GPIO EXTERNAL TESTS: ALL PASS ***", UVM_NONE)
    else
      `uvm_error("GPIO_SB", $sformatf("*** GPIO EXTERNAL TESTS: %0d FAILURES ***", fail_cnt))
  endfunction

endclass : gpio_scoreboard
