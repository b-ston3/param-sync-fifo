`timescale 1ns / 1ps

module sync_fifo #(
    parameter DATA_WIDTH = 8,
    parameter FIFO_DEPTH = 16
) (
    input logic clk,
    input logic rst_n, // Synchronous active-low reset

    //write interface
    input  logic                    w_en,    //write enable
    input  logic [DATA_WIDTH - 1:0] w_data,  //write data
    output logic                    full,

    //read interface
    input  logic                  r_en,    //read enable
    output logic [DATA_WIDTH-1:0] r_data,  // Holds unless read accepted; not reset, valid after a read
    output logic                  empty
);
  if (FIFO_DEPTH < 2 || (FIFO_DEPTH & (FIFO_DEPTH - 1)) != 0) begin : gen_depth_check
    $error("FIFO_DEPTH must be power of two >= 2 (currently: %0d)", FIFO_DEPTH);
  end

  if (DATA_WIDTH < 1) begin : gen_width_check
    $error("DATA_WIDTH must be >= 1 (currently: %0d)", DATA_WIDTH);
  end

  localparam int ADDR_WIDTH = $clog2(FIFO_DEPTH);

  logic [DATA_WIDTH-1:0] mem[0:FIFO_DEPTH-1];
  logic [ADDR_WIDTH:0] w_ptr;  //write pointer
  logic [ADDR_WIDTH:0] r_ptr;  //read pointer

  always_ff @(posedge clk) begin : write_operation
    if (!rst_n) begin
      w_ptr <= 0;
    end else begin
      if (w_en && !full) begin
        mem[w_ptr[ADDR_WIDTH-1:0]] <= w_data;
        w_ptr <= w_ptr + 1;
      end
    end
  end

  always_ff @(posedge clk) begin : read_operation
    if (!rst_n) begin
      r_ptr <= 0;
    end else begin
      if (r_en && !empty) begin
        r_data <= mem[r_ptr[ADDR_WIDTH-1:0]];
        r_ptr  <= r_ptr + 1;
      end
    end
  end

  assign empty = (w_ptr == r_ptr);
  assign full = ((w_ptr[ADDR_WIDTH] != r_ptr[ADDR_WIDTH]) &&
                (w_ptr[ADDR_WIDTH - 1:0] == r_ptr[ADDR_WIDTH - 1:0]));
endmodule
