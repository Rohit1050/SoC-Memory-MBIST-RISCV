/* -----------------------------------------------------------------------------
 * Project        : RISC-V SoC / MBIST  —  AXI4 to AXI4-Lite Protocol Bridge
 * File           : axi4_to_axil_bridge.v
 * Module         : axi4_to_axil_bridge
 * Description    : Downconverts 64-bit full AXI4 transactions from the crossbar
 *                  master ports (m01-m06) to 32-bit AXI4-Lite peripheral slave
 *                  ports (UART, Timers, GPIO, MBIST CSR, ECC Monitor, WDT).
 *
 * Parameters     :
 *   AXI4_DATA_WIDTH = 64
 *   AXIL_DATA_WIDTH = 32
 *   ADDR_WIDTH      = 32
 *   ID_WIDTH        = 4
 *
 * AXI4-Lite protocol requirement (ARM IHI0022):
 *   Once a master asserts VALID it must hold VALID and all payload signals
 *   stable until the corresponding READY is seen.  The original pure-wire
 *   implementation violated this — the crossbar could de-assert s_axi_awvalid/
 *   arvalid/wvalid after one cycle (on seeing s_axi_awready etc.), before
 *   the peripheral had asserted its ready, dropping the transaction and
 *   causing the CPU to hang waiting for a read/write response.
 *
 * Fix: register each channel in a skid buffer.  Accept the AXI4 transaction
 *   in one cycle (assert s_axi_*ready immediately), latch payload into a
 *   holding register, then drive the AXI4-Lite channel from the register
 *   and hold valid until the peripheral asserts its ready.
 *
 * Revision History
 *  Rev | Description
 *  1.0 | Original pure-wire pass-through (broken handshake)
 *  2.0 | Registered skid-buffer fix for all five channels
 *  2.1 | Fix AW/W lane-selection race: W payload now buffered raw (64-bit) and
 *        lane selected only after both AW and W holding registers are valid.
 *        Eliminates stale aw_upper_r hazard on back-to-back upper-half writes.
 * -----------------------------------------------------------------------------*/
`timescale 1ns/1ps

`default_nettype none

module axi4_to_axil_bridge #
(
  parameter AXI4_DATA_WIDTH = 64,
  parameter AXIL_DATA_WIDTH = 32,
  parameter ADDR_WIDTH      = 32,
  parameter ID_WIDTH        = 4
)
(
  input  wire                          clk,
  input  wire                          rst_n,

  // ── AXI4 64-bit Slave (from crossbar master port) ──────────────────────────
  input  wire [ID_WIDTH-1:0]           s_axi_awid,
  input  wire [ADDR_WIDTH-1:0]         s_axi_awaddr,
  input  wire [7:0]                    s_axi_awlen,
  input  wire [2:0]                    s_axi_awsize,
  input  wire [1:0]                    s_axi_awburst,
  input  wire                          s_axi_awlock,
  input  wire [3:0]                    s_axi_awcache,
  input  wire [2:0]                    s_axi_awprot,
  input  wire [3:0]                    s_axi_awqos,
  input  wire [3:0]                    s_axi_awregion,
  input  wire                          s_axi_awvalid,
  output wire                          s_axi_awready,

  input  wire [AXI4_DATA_WIDTH-1:0]    s_axi_wdata,
  input  wire [AXI4_DATA_WIDTH/8-1:0]  s_axi_wstrb,
  input  wire                          s_axi_wlast,
  input  wire                          s_axi_wvalid,
  output wire                          s_axi_wready,

  output wire [ID_WIDTH-1:0]           s_axi_bid,
  output wire [1:0]                    s_axi_bresp,
  output wire                          s_axi_bvalid,
  input  wire                          s_axi_bready,

  input  wire [ID_WIDTH-1:0]           s_axi_arid,
  input  wire [ADDR_WIDTH-1:0]         s_axi_araddr,
  input  wire [7:0]                    s_axi_arlen,
  input  wire [2:0]                    s_axi_arsize,
  input  wire [1:0]                    s_axi_arburst,
  input  wire                          s_axi_arlock,
  input  wire [3:0]                    s_axi_arcache,
  input  wire [2:0]                    s_axi_arprot,
  input  wire [3:0]                    s_axi_arqos,
  input  wire [3:0]                    s_axi_arregion,
  input  wire                          s_axi_arvalid,
  output wire                          s_axi_arready,

  output wire [ID_WIDTH-1:0]           s_axi_rid,
  output wire [AXI4_DATA_WIDTH-1:0]    s_axi_rdata,
  output wire [1:0]                    s_axi_rresp,
  output wire                          s_axi_rlast,
  output wire                          s_axi_rvalid,
  input  wire                          s_axi_rready,

  // ── AXI4-Lite 32-bit Master (to peripheral slave) ─────────────────────────
  output wire [ID_WIDTH-1:0]           m_axil_awid,
  output wire [ADDR_WIDTH-1:0]         m_axil_awaddr,
  output wire [2:0]                    m_axil_awprot,
  output wire                          m_axil_awvalid,
  input  wire                          m_axil_awready,

  output wire [AXIL_DATA_WIDTH-1:0]    m_axil_wdata,
  output wire [AXIL_DATA_WIDTH/8-1:0]  m_axil_wstrb,
  output wire                          m_axil_wvalid,
  input  wire                          m_axil_wready,

  input  wire [ID_WIDTH-1:0]           m_axil_bid,
  input  wire [1:0]                    m_axil_bresp,
  input  wire                          m_axil_bvalid,
  output wire                          m_axil_bready,

  output wire [ID_WIDTH-1:0]           m_axil_arid,
  output wire [ADDR_WIDTH-1:0]         m_axil_araddr,
  output wire [2:0]                    m_axil_arprot,
  output wire                          m_axil_arvalid,
  input  wire                          m_axil_arready,

  input  wire [ID_WIDTH-1:0]           m_axil_rid,
  input  wire [AXIL_DATA_WIDTH-1:0]    m_axil_rdata,
  input  wire [1:0]                    m_axil_rresp,
  input  wire                          m_axil_rvalid,
  output wire                          m_axil_rready
);

  // =========================================================================
  // Write Address Channel (AW)
  // Accept immediately from crossbar; hold in register until peripheral ready.
  // =========================================================================
  reg                    aw_valid_r;
  reg [ID_WIDTH-1:0]     aw_id_r;
  reg [ADDR_WIDTH-1:0]   aw_addr_r;
  reg [2:0]              aw_prot_r;
  reg                    aw_upper_r;   // addr[2]: selects upper/lower 32-bit lane

  // Accept when register is empty (not pending) or peripheral accepts this cycle
  assign s_axi_awready = !aw_valid_r || m_axil_awready;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      aw_valid_r <= 1'b0;
      aw_id_r    <= {ID_WIDTH{1'b0}};
      aw_addr_r  <= {ADDR_WIDTH{1'b0}};
      aw_prot_r  <= 3'b0;
      aw_upper_r <= 1'b0;
    end else begin
      if (s_axi_awvalid && s_axi_awready) begin
        // Latch new transaction
        aw_valid_r <= 1'b1;
        aw_id_r    <= s_axi_awid;
        aw_addr_r  <= s_axi_awaddr;
        aw_prot_r  <= s_axi_awprot;
        aw_upper_r <= s_axi_awaddr[2];
      end else if (m_axil_awready && aw_valid_r) begin
        // Peripheral accepted — clear register
        aw_valid_r <= 1'b0;
      end
    end
  end

  assign m_axil_awvalid = aw_valid_r;
  assign m_axil_awid    = aw_id_r;
  assign m_axil_awaddr  = aw_addr_r;
  assign m_axil_awprot  = aw_prot_r;

  // =========================================================================
  // Write Data Channel (W)
  //
  // Fix: AW/W lane-selection ordering hazard.
  //
  // The old code selected the 32-bit data lane (upper/lower half of the 64-bit
  // bus) using aw_upper_r at the moment W was accepted.  When AW and W arrive
  // in the same clock cycle both skid-buffer accepts fire simultaneously, so
  // aw_upper_r still holds its previous value — the new AW address bit has not
  // yet been written to the flop.  This caused the wrong 32-bit half to be
  // forwarded to the peripheral for upper-word writes on back-to-back
  // transactions.
  //
  // Fix: latch the full 64-bit W payload raw (w_raw_data_r / w_raw_strb_r)
  // independently of the AW channel.  Apply the lane selection only in the
  // cycle that BOTH aw_valid_r and w_valid_r are asserted together (i.e., after
  // both channels have been accepted and their holding registers are valid).
  // This decouples the two skid buffers completely and eliminates the ordering
  // dependency.
  // =========================================================================
  reg                           w_valid_r;
  reg [AXI4_DATA_WIDTH-1:0]     w_raw_data_r;   // full 64-bit payload
  reg [AXI4_DATA_WIDTH/8-1:0]   w_raw_strb_r;   // full 8-bit strobe

  // Output holding registers (lane-selected 32-bit values, written once paired)
  reg                           w_paired_valid_r;
  reg [AXIL_DATA_WIDTH-1:0]     w_data_r;
  reg [AXIL_DATA_WIDTH/8-1:0]   w_strb_r;

  assign s_axi_wready = !w_valid_r || (w_valid_r && aw_valid_r && !w_paired_valid_r);

  // Wire indicating both holding registers contain unpaired valid entries
  wire w_pair_ready = aw_valid_r && w_valid_r && !w_paired_valid_r;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      w_valid_r        <= 1'b0;
      w_raw_data_r     <= {AXI4_DATA_WIDTH{1'b0}};
      w_raw_strb_r     <= {(AXI4_DATA_WIDTH/8){1'b0}};
      w_paired_valid_r <= 1'b0;
      w_data_r         <= {AXIL_DATA_WIDTH{1'b0}};
      w_strb_r         <= {(AXIL_DATA_WIDTH/8){1'b0}};
    end else begin
      // --- Accept raw W payload into holding register ---
      if (s_axi_wvalid && s_axi_wready) begin
        w_valid_r    <= 1'b1;
        w_raw_data_r <= s_axi_wdata;
        w_raw_strb_r <= s_axi_wstrb;
      end

      // --- Pair: once both AW and W holding regs are valid, select lane ---
      // aw_upper_r is guaranteed stable here because aw_valid_r is asserted,
      // meaning the AW accept already fired in a prior (or same) cycle and
      // the flop has settled.
      if (w_pair_ready) begin
        w_paired_valid_r <= 1'b1;
        w_valid_r        <= 1'b0;  // consume raw W slot
        w_data_r <= aw_upper_r ? w_raw_data_r[63:32] : w_raw_data_r[31:0];
        w_strb_r <= aw_upper_r ? w_raw_strb_r[7:4]   : w_raw_strb_r[3:0];
      end

      // --- Clear paired slot once peripheral accepts ---
      if (m_axil_wready && w_paired_valid_r) begin
        w_paired_valid_r <= 1'b0;
      end
    end
  end

  assign m_axil_wvalid = w_paired_valid_r;
  assign m_axil_wdata  = w_data_r;
  assign m_axil_wstrb  = w_strb_r;

  // =========================================================================
  // Write Response Channel (B)
  // Pass-through is safe: bvalid comes from peripheral, bready from crossbar.
  // No valid-before-ready inversion risk here.
  // =========================================================================
  assign s_axi_bid    = m_axil_bid;
  assign s_axi_bresp  = m_axil_bresp;
  assign s_axi_bvalid = m_axil_bvalid;
  assign m_axil_bready = s_axi_bready;

  // =========================================================================
  // Read Address Channel (AR)
  // Same skid-buffer pattern as AW.
  // =========================================================================
  reg                   ar_valid_r;
  reg [ID_WIDTH-1:0]    ar_id_r;
  reg [ADDR_WIDTH-1:0]  ar_addr_r;
  reg [2:0]             ar_prot_r;

  assign s_axi_arready = !ar_valid_r || m_axil_arready;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ar_valid_r <= 1'b0;
      ar_id_r    <= {ID_WIDTH{1'b0}};
      ar_addr_r  <= {ADDR_WIDTH{1'b0}};
      ar_prot_r  <= 3'b0;
    end else begin
      if (s_axi_arvalid && s_axi_arready) begin
        ar_valid_r <= 1'b1;
        ar_id_r    <= s_axi_arid;
        ar_addr_r  <= s_axi_araddr;
        ar_prot_r  <= s_axi_arprot;
      end else if (m_axil_arready && ar_valid_r) begin
        ar_valid_r <= 1'b0;
      end
    end
  end

  assign m_axil_arvalid = ar_valid_r;
  assign m_axil_arid    = ar_id_r;
  assign m_axil_araddr  = ar_addr_r;
  assign m_axil_arprot  = ar_prot_r;

  // =========================================================================
  // Read Data Channel (R)
  // Peripheral drives rvalid; crossbar drives rready.
  // Pass-through is safe — same direction as B channel.
  // Replicate 32-bit data across both 32-bit halves of the 64-bit bus.
  // =========================================================================
  assign s_axi_rid    = m_axil_rid;
  assign s_axi_rdata  = {m_axil_rdata, m_axil_rdata};
  assign s_axi_rresp  = m_axil_rresp;
  assign s_axi_rlast  = 1'b1;
  assign s_axi_rvalid = m_axil_rvalid;
  assign m_axil_rready = s_axi_rready;

endmodule

`default_nettype wire
