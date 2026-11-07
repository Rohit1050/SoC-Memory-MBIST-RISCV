// =============================================================================
// gpio_if.sv — GPIO VIP Interface
// Connects to the external GPIO pins of axil_gpio_top.
//   clk        : System clock (driven by TB)
//   rst_n      : Active-low reset  (driven by TB)
//   gpio_out_o : 8-bit output FROM the SoC  (monitored by VIP)
//   gpio_in_i  : 8-bit input  INTO the SoC  (driven by VIP driver)
//
// Tests covered (External-to-SoC):
//   GPIO_DIR_WALKING_ONES  — each DIR bit enables its gpio_out_o bit independently
//   GPIO_DIR_WALKING_ZEROS — each DIR bit disables its gpio_out_o bit independently
//   GPIO_OUT_CHECKERBOARD  — 0xA5 / 0x5A patterns appear correctly on gpio_out_o
//   GPIO_OUTPUT_GATING     — gpio_out_o = DIR & OUT (hardware AND gate)
//   GPIO_INPUT_SYNC        — driven gpio_in_i value appears in GPIO_IN after 2 clock edges
// =============================================================================
interface gpio_if (input logic clk, input logic rst_n);

  // 8-bit GPIO output from the SoC — monitored by the VIP
  logic [7:0] gpio_out_o;

  // 8-bit GPIO input into the SoC — driven by the VIP driver
  logic [7:0] gpio_in_i;

  // -------------------------------------------------------
  // Clocking blocks
  // -------------------------------------------------------

  // Monitor samples gpio_out_o after posedge clock
  clocking monitor_cb @(posedge clk);
    default input #1step;
    input  gpio_out_o;
    input  gpio_in_i;
  endclocking

  // Driver drives gpio_in_i aligned to posedge clock
  clocking driver_cb @(posedge clk);
    default output #1;
    output gpio_in_i;
  endclocking

  // -------------------------------------------------------
  // Modports
  // -------------------------------------------------------
  modport monitor_mp (clocking monitor_cb, input clk, input rst_n,
                      input gpio_out_o, input gpio_in_i);
  modport driver_mp  (clocking driver_cb,  input clk, input rst_n,
                      output gpio_in_i);

endinterface : gpio_if
