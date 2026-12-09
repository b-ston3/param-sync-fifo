// SPDX-License-Identifier: MIT
`timescale 1ns / 1ps

module sync_fifo #(
    parameter int DATA_WIDTH = 8,
    parameter int FIFO_DEPTH = 16
) (
    input logic clk,
    input logic rst_n, // Synchronous active-low reset

    // Write interface
    input  logic                    w_en,    // Write enable
    input  logic [DATA_WIDTH - 1:0] w_data,  // Write data
    output logic                    full,

    // Read interface
    input logic r_en,  // Read enable
    output logic [DATA_WIDTH-1:0] r_data,  // Holds value until next accepted read (unreset)
    output logic empty
);
  if (FIFO_DEPTH < 2 || (FIFO_DEPTH & (FIFO_DEPTH - 1)) != 0) begin : gen_depth_check
    $error("FIFO_DEPTH must be power of two >= 2 (currently: %0d)", FIFO_DEPTH);
  end

  if (DATA_WIDTH < 1) begin : gen_width_check
    $error("DATA_WIDTH must be >= 1 (currently: %0d)", DATA_WIDTH);
  end

  localparam int AddrWidth = $clog2(FIFO_DEPTH);

  logic [DATA_WIDTH-1:0] mem[FIFO_DEPTH];
  logic [AddrWidth:0] w_ptr;  //write pointer
  logic [AddrWidth:0] r_ptr;  //read pointer

  always_ff @(posedge clk) begin : write_operation
    if (!rst_n) begin
      w_ptr <= '0;
    end else begin
      if (w_en && !full) begin
        mem[w_ptr[AddrWidth-1:0]] <= w_data;
        w_ptr                     <= w_ptr + 1'b1;
      end
    end
  end

  always_ff @(posedge clk) begin : read_operation
    if (!rst_n) begin
      r_ptr <= '0;
    end else begin
      if (r_en && !empty) begin
        r_data <= mem[r_ptr[AddrWidth-1:0]];
        r_ptr  <= r_ptr + 1'b1;
      end
    end
  end

  assign empty = (w_ptr == r_ptr);
  assign full  = ((w_ptr[AddrWidth] != r_ptr[AddrWidth]) &&
                  (w_ptr[AddrWidth-1:0] == r_ptr[AddrWidth-1:0]));

`ifdef VERILATOR
  assert property (@(posedge clk) disable iff (!rst_n) !(full && empty))
  else $error("SVA: full and empty asserted simultaneously");

  assert property (@(posedge clk) disable iff (!rst_n) (full && !r_en) |=> $stable(w_ptr))
  else $error("SVA: write pointer changed while full without a read");

  assert property (@(posedge clk) disable iff (!rst_n) (empty && !w_en) |=> $stable(r_ptr))
  else $error("SVA: read pointer changed while empty without a write");
`endif
endmodule
