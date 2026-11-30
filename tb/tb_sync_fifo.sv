`timescale 1ns / 1ps

module tb_sync_fifo #(
    parameter int DATA_WIDTH = 8,
    parameter int FIFO_DEPTH = 16
);

  localparam int ADDR_WIDTH = $clog2(FIFO_DEPTH);

  logic                  clk = 1'b0;
  logic                  rst_n = 1'b0;
  logic                  w_en = 1'b0;
  logic [DATA_WIDTH-1:0] w_data = '0;
  logic                  full;
  logic                  r_en = 1'b0;
  logic [DATA_WIDTH-1:0] r_data;
  logic                  empty;

  always #5 clk = ~clk;

  sync_fifo #(
      .DATA_WIDTH(DATA_WIDTH),
      .FIFO_DEPTH(FIFO_DEPTH)
  ) dut (
      .clk   (clk),
      .rst_n (rst_n),
      .w_en  (w_en),
      .w_data(w_data),
      .full  (full),
      .r_en  (r_en),
      .r_data(r_data),
      .empty (empty)
  );

  function automatic logic [DATA_WIDTH-1:0] test_data(input int index);
    test_data = DATA_WIDTH'(index);
  endfunction

  task automatic check_flags(input logic expected_empty, input logic expected_full,
                             input string test_name);
    if (empty !== expected_empty || full !== expected_full) begin
      $fatal(1, "FAIL [%s]: expected empty=%0b full=%0b, got empty=%0b full=%0b", test_name,
             expected_empty, expected_full, empty, full);
    end
  endtask

  task automatic reset_fifo;
    @(negedge clk);
    rst_n  = 1'b0;
    w_en   = 1'b0;
    r_en   = 1'b0;
    w_data = '0;
    repeat (2) @(posedge clk);
    #1;
    check_flags(1'b1, 1'b0, "reset");
    if (dut.w_ptr !== '0 || dut.r_ptr !== '0) begin
      $fatal(1, "FAIL [reset]: pointers did not both reset to zero");
    end
    @(negedge clk);
    rst_n = 1'b1;
  endtask

  task automatic write_byte(input logic [DATA_WIDTH-1:0] data);
    @(negedge clk);
    w_data = data;
    w_en   = 1'b1;
    r_en   = 1'b0;
    @(posedge clk);
    #1;
    w_en   = 1'b0;
    w_data = '0;
  endtask

  task automatic read_byte(input logic [DATA_WIDTH-1:0] expected_data);
    @(negedge clk);
    w_en = 1'b0;
    r_en = 1'b1;
    @(posedge clk);
    #1;
    if (r_data !== expected_data) begin
      $fatal(1, "FAIL [read]: expected data=0x%0h, got 0x%0h", expected_data, r_data);
    end
    r_en = 1'b0;
  endtask

  task automatic pulse_read;
    @(negedge clk);
    r_en = 1'b1;
    @(posedge clk);
    #1;
    r_en = 1'b0;
  endtask

  task automatic fill_fifo;
    for (int i = 0; i < FIFO_DEPTH; i++) begin
      write_byte(test_data(i));
      check_flags(1'b0, (i == FIFO_DEPTH - 1), "fill-to-full");
    end
  endtask

  task automatic drain_fifo;
    for (int i = 0; i < FIFO_DEPTH; i++) begin
      read_byte(test_data(i));
      check_flags((i == FIFO_DEPTH - 1), 1'b0, "drain-to-empty");
    end
  endtask

  task automatic clear_mem_for_waveform;
    for (int i = 0; i < FIFO_DEPTH; i++) begin
      dut.mem[i] = '0;
    end
  endtask



  initial begin : run_tests
    logic [ADDR_WIDTH:0] saved_w_ptr;
    logic [ADDR_WIDTH:0] saved_r_ptr;
    int half_depth;
    logic read_accepted;
    logic [DATA_WIDTH-1:0] queue_mem[$:FIFO_DEPTH-1];
    logic [DATA_WIDTH-1:0] expected_r_data;

    $dumpfile("fifo.vcd");
    $dumpvars(0, tb_sync_fifo);

    half_depth = FIFO_DEPTH / 2;

    // Test 1: reset state.
    reset_fifo();

    // Test 2: one write followed by one read.
    write_byte(test_data(73));
    check_flags(1'b0, 1'b0, "single write");
    read_byte(test_data(73));
    check_flags(1'b1, 1'b0, "single read");

    // Test 3: full is asserted on exactly the FIFO_DEPTH-th accepted write.
    reset_fifo();
    fill_fifo();

    // Test 4: a write attempted while full changes neither pointer nor data.
    reset_fifo();
    fill_fifo();
    saved_w_ptr = dut.w_ptr;
    write_byte(test_data(FIFO_DEPTH));
    check_flags(1'b0, 1'b1, "overflow protection");
    if (dut.w_ptr !== saved_w_ptr) begin
      $fatal(1, "FAIL [overflow protection]: write pointer advanced while full");
    end
    drain_fifo();

    // Test 5: drain all entries in FIFO order and become empty on the last read.
    reset_fifo();
    fill_fifo();
    drain_fifo();

    // Test 6: reads while empty do not advance the read pointer.
    reset_fifo();
    saved_r_ptr = dut.r_ptr;
    for (int i = 0; i < FIFO_DEPTH + 2; i++) begin
      pulse_read();
      check_flags(1'b1, 1'b0, "underflow protection");
      if (dut.r_ptr !== saved_r_ptr) begin
        $fatal(1, "FAIL [underflow protection]: read pointer advanced while empty");
      end
    end
    write_byte(test_data(91));
    read_byte(test_data(91));
    check_flags(1'b1, 1'b0, "underflow recovery");

    // Test 7: simultaneous reads and writes preserve occupancy and ordering.
    reset_fifo();
    for (int i = 0; i < half_depth; i++) begin
      write_byte(test_data(i));
    end
    check_flags(1'b0, 1'b0, "simultaneous R/W initial fill");
    for (int i = 0; i < 10; i++) begin
      @(negedge clk);
      w_en   = 1'b1;
      w_data = test_data(half_depth + i);
      r_en   = 1'b1;
      @(posedge clk);
      #1;
      if (r_data !== test_data(i)) begin
        $fatal(1, "FAIL [simultaneous R/W]: cycle %0d expected 0x%0h, got 0x%0h", i, test_data(i),
               r_data);
      end
      check_flags(1'b0, 1'b0, "simultaneous R/W");
      w_en   = 1'b0;
      r_en   = 1'b0;
      w_data = '0;
    end
    for (int i = 10; i < 10 + half_depth; i++) begin
      read_byte(test_data(i));
    end
    check_flags(1'b1, 1'b0, "simultaneous R/W drain");

    // Test 8: randomized writes/reads checked against a queue.
    reset_fifo();
    clear_mem_for_waveform();
    queue_mem.delete();
    repeat (1000) begin
      @(negedge clk);
      if (std::randomize(w_en, r_en, w_data) == 0) begin
        $fatal(1, "FAIL: could not randomize w_en, r_en, w_data");
      end

      read_accepted = r_en && (queue_mem.size() != 0);
      case ({
        (queue_mem.size() != 0), r_en, w_en
      })
        3'b001, 3'b011: begin
          queue_mem.push_back(w_data);
        end
        3'b101: begin
          if (queue_mem.size() < FIFO_DEPTH) begin
            queue_mem.push_back(w_data);
          end
        end
        3'b110: begin
          expected_r_data = queue_mem.pop_front();
        end
        3'b111: begin
          if (queue_mem.size() < FIFO_DEPTH) begin
            queue_mem.push_back(w_data);
          end
          expected_r_data = queue_mem.pop_front();
        end
        default: begin
        end
      endcase

      @(posedge clk);
      #1;
      if (read_accepted && r_data !== expected_r_data) begin
        $fatal(1, "FAIL [random W/R]: expected data=0x%0h, got 0x%0h", expected_r_data, r_data);
      end
      check_flags((queue_mem.size() == 0), (queue_mem.size() == FIFO_DEPTH), "random W/R");
    end

    $display("TESTS 1-8 PASSED");
    $finish;
  end
endmodule
