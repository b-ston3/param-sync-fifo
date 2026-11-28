module sync_fifo #(
    parameter DATA_WIDTH = 8;
    parameter FIFO_DEPTH = 16;
)
(
    input logic clk;
    input logic rst_n;                      //synchroniz active-low reset

    //write interface
    input logic w_en;                       //write enable
    input logic [DATA_WIDTH - 1:0] w_data;  //write data
    output logic full;

    //read interface
    input logic r_en;                       //read enable
    input logic [DATA_WIDTH-1:0] r_data;    //read data
    output logic empty;
)
initial begin
    if (FIFO_DEPTH < 2 || (FIFO_DEPTH & (FIFO_DEPTH - 1)) != 0) begin
        $error("FIFO_DEPTH must be power of two >= 2 (currently: %0d)", FIFO_DEPTH);
    end
end

initial begin
    if (DATA_WIDTH < 2 || (DATA_WIDTH & (DATA_WIDTH - 1)) != 0) begin
        $error("DATA_WIDTH must be power of two >= 2 (currently: %0d)", DATA_WIDTH);
    end
end

localparam int ADDR_WIDTH = $clog2(FIFO_DEPTH);

logic [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];
logic [ADDR_WIDTH:0]   w_ptr;   //write pointer
logic [ADDR_WIDTH:0]   r_ptr;   //read pointer
endmodule