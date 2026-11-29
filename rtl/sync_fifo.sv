`timescale 1ns / 1ps

module sync_fifo #(
    parameter DATA_WIDTH = 8,
    parameter FIFO_DEPTH = 16
) (
    input logic clk,
    input logic rst_n, //synchroniz active-low reset

    //write interface
    input  logic                    w_en,    //write enable
    input  logic [DATA_WIDTH - 1:0] w_data,  //write data
    output logic                    full,

    //read interface
    input  logic                  r_en,    //read enable
    input  logic [DATA_WIDTH-1:0] r_data,  //read data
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
endmodule
