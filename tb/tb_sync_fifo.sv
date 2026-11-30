`timescale 1ns / 1ps

module tb_sync_fifo #(
    parameter int DATA_WIDTH = 8,
    parameter int FIFO_DEPTH = 16,
    parameter int WATCHDOG_CYCLES = 1_000_000
);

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
    return DATA_WIDTH'(index);
  endfunction

  function automatic logic [31:0] prng_next(input logic [31:0] state);
    logic [31:0] value;
    value = state;
    value ^= value << 13;
    value ^= value >> 17;
    value ^= value << 5;
    return value;
  endfunction

  task automatic check_flags(input logic expected_empty, input logic expected_full,
                             input string test_name);
    assert (empty === expected_empty && full === expected_full)
    else
      $fatal(
          1,
          "FAIL [%s]: expected empty=%0b full=%0b, got empty=%0b full=%0b",
          test_name,
          expected_empty,
          expected_full,
          empty,
          full
      );
  endtask

  task automatic pass_test(input string test_name);
    $display("[PASS] %s", test_name);
  endtask

  task automatic fail_random(input string reason, input int unsigned seed, input int cycle,
                             input int occupancy_before, input int occupancy_after,
                             input logic [DATA_WIDTH-1:0] expected_data);
    $fatal(
        1,
        "FAIL [random]: %s seed=%0d cycle=%0d occupancy=%0d->%0d w_en=%0b r_en=%0b w_data=0x%0h expected_r_data=0x%0h got=0x%0h empty=%0b full=%0b",
        reason, seed, cycle, occupancy_before, occupancy_after, w_en, r_en, w_data, expected_data,
        r_data, empty, full);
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
    assert (r_data === expected_data)
    else $fatal(1, "FAIL [read]: expected data=0x%0h, got 0x%0h", expected_data, r_data);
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

  initial begin : watchdog
    #(WATCHDOG_CYCLES * 10);
    $fatal(1, "FAIL [watchdog]: simulation exceeded %0d cycles; test may be stuck",
           WATCHDOG_CYCLES);
  end

  initial begin : run_tests
    int half_depth;
    int random_cycles;
    int unsigned random_seed;
    logic [31:0] random_state;
    int occupancy_before;
    logic read_accepted;
    logic write_accepted;
    logic r_data_known;  // r_data is unreset, so check it only after an accepted read
    logic [DATA_WIDTH-1:0] queue_mem[$:FIFO_DEPTH-1];
    logic [DATA_WIDTH-1:0] expected_r_data;
    int blocked_write_hits;
    int blocked_read_hits;
    int simultaneous_empty_hits;
    int simultaneous_full_hits;

    $dumpfile("fifo.vcd");
    $dumpvars(0, tb_sync_fifo);

    half_depth = FIFO_DEPTH / 2;

    random_cycles = 1000;
    random_seed = 32'h1bad_f00d;
    void'($value$plusargs("seed=%d", random_seed));
    void'($value$plusargs("cycles=%d", random_cycles));
    if (random_cycles < 1)
      $fatal(1, "FAIL: random cycle count must be positive (got %0d)", random_cycles);
    if (random_seed == 0) $fatal(1, "FAIL: random seed must be nonzero");
    if (WATCHDOG_CYCLES < 1)
      $fatal(1, "FAIL: watchdog cycle count must be positive (got %0d)", WATCHDOG_CYCLES);
    random_state = random_seed;
    $display("Random test seed=%0d cycles=%0d; watchdog=%0d cycles", random_seed, random_cycles,
             WATCHDOG_CYCLES);

    // Test: Reset state
    reset_fifo();
    pass_test("reset state");

    // Test: One write followed by one read
    write_byte(test_data(73));
    check_flags(1'b0, 1'b0, "single write");
    read_byte(test_data(73));
    check_flags(1'b1, 1'b0, "single read");
    pass_test("single write and read");

    // Test: Reset timing and r_data retention
    write_byte(test_data(74));
    read_byte(test_data(74));
    write_byte(test_data(75));

    @(negedge clk);
    rst_n = 1'b0;
    #1;
    check_flags(1'b0, 1'b0, "synchronous reset before edge");
    assert (r_data === test_data(74))
    else $fatal(1, "FAIL [synchronous reset]: r_data changed before the active edge");

    @(posedge clk);
    #1;
    check_flags(1'b1, 1'b0, "synchronous reset after edge");
    assert (r_data === test_data(74))
    else $fatal(1, "FAIL [synchronous reset]: reset changed r_data");

    @(negedge clk);
    rst_n = 1'b1;
    pass_test("synchronous reset timing and r_data retention");

    // Test: Full boundary, overflow rejection, and FIFO-order drain
    reset_fifo();
    fill_fifo();
    write_byte(test_data(FIFO_DEPTH));
    check_flags(1'b0, 1'b1, "overflow protection");
    drain_fifo();
    pass_test("full boundary, overflow rejection, and FIFO-order drain");

    // Test: Reads while empty are rejected and the FIFO recovers on a later write
    reset_fifo();
    for (int i = 0; i < FIFO_DEPTH + 2; i++) begin
      pulse_read();
      check_flags(1'b1, 1'b0, "underflow protection");
    end
    write_byte(test_data(91));
    read_byte(test_data(91));
    check_flags(1'b1, 1'b0, "underflow recovery");
    pass_test("blocked reads while empty and recovery");

    // Test: Simultaneous operations at empty accept only the write
    reset_fifo();
    @(negedge clk);
    w_en   = 1'b1;
    w_data = test_data(101);
    r_en   = 1'b1;

    @(posedge clk);
    #1;
    check_flags(1'b0, 1'b0, "simultaneous at empty");
    w_en = 1'b0;
    r_en = 1'b0;
    read_byte(test_data(101));
    check_flags(1'b1, 1'b0, "simultaneous empty recovery");
    pass_test("simultaneous read and write at empty accepts the write");

    // Test: Simultaneous operations at full accept only the read
    reset_fifo();
    fill_fifo();
    @(negedge clk);
    w_en   = 1'b1;
    w_data = test_data(102);
    r_en   = 1'b1;

    @(posedge clk);
    #1;
    assert (r_data === test_data(0))
    else $fatal(1, "FAIL [simultaneous at full]: expected 0x%0h, got 0x%0h", test_data(0), r_data);
    check_flags(1'b0, 1'b0, "simultaneous at full");

    w_en = 1'b0;
    r_en = 1'b0;
    for (int i = 1; i < FIFO_DEPTH; i++) read_byte(test_data(i));
    check_flags(1'b1, 1'b0, "simultaneous full recovery");
    pass_test("simultaneous read and write at full accepts the read");

    // Test: Simultaneous reads and writes preserve occupancy and ordering
    reset_fifo();
    for (int i = 0; i < half_depth; i++) write_byte(test_data(i));
    check_flags(1'b0, 1'b0, "simultaneous R/W initial fill");

    for (int i = 0; i < 10; i++) begin
      @(negedge clk);
      w_en   = 1'b1;
      w_data = test_data(half_depth + i);
      r_en   = 1'b1;

      @(posedge clk);
      #1;
      assert (r_data === test_data(i))
      else
        $fatal(
            1,
            "FAIL [simultaneous R/W]: cycle %0d expected 0x%0h, got 0x%0h",
            i,
            test_data(
                i
            ),
            r_data
        );
      check_flags(1'b0, 1'b0, "simultaneous R/W");
      w_en   = 1'b0;
      r_en   = 1'b0;
      w_data = '0;
    end

    for (int i = 10; i < 10 + half_depth; i++) read_byte(test_data(i));
    check_flags(1'b1, 1'b0, "simultaneous R/W drain");
    pass_test("simultaneous reads and writes preserve occupancy and order");

    // Test: Repeated fill/drain passes wrap both pointers without reset
    reset_fifo();
    for (int pass = 0; pass < 3; pass++) begin
      for (int i = 0; i < FIFO_DEPTH; i++) begin
        write_byte(test_data(pass * FIFO_DEPTH + i));
        check_flags(1'b0, (i == FIFO_DEPTH - 1), "wraparound fill");
      end
      for (int i = 0; i < FIFO_DEPTH; i++) begin
        read_byte(test_data(pass * FIFO_DEPTH + i));
        check_flags((i == FIFO_DEPTH - 1), 1'b0, "wraparound drain");
      end
    end
    pass_test("pointers wrap across repeated fills and drains");

    // Test: Reset a partially occupied FIFO and reject stale data
    reset_fifo();
    write_byte(test_data(111));
    read_byte(test_data(111));
    for (int i = 0; i < half_depth; i++) write_byte(test_data(120 + i));

    reset_fifo();
    check_flags(1'b1, 1'b0, "partial reset");

    pulse_read();
    check_flags(1'b1, 1'b0, "partial reset rejects stale read");

    write_byte(test_data(130));
    read_byte(test_data(130));
    check_flags(1'b1, 1'b0, "partial reset recovery");
    pass_test("reset discards partially occupied FIFO contents");

    // Test: Reset takes priority over asserted read and write enables
    write_byte(test_data(131));
    @(negedge clk);
    rst_n  = 1'b0;
    w_en   = 1'b1;
    r_en   = 1'b1;
    w_data = test_data(132);
    #1;
    check_flags(1'b0, 1'b0, "reset priority before edge");

    @(posedge clk);
    #1;
    check_flags(1'b1, 1'b0, "reset priority after edge");
    assert (dut.w_ptr === '0 && dut.r_ptr === '0)
    else $fatal(1, "FAIL [reset priority]: pointers did not reset with enables asserted");
    assert (r_data === test_data(130))
    else $fatal(1, "FAIL [reset priority]: read was accepted during reset");

    @(negedge clk);
    rst_n  = 1'b1;
    w_en   = 1'b0;
    r_en   = 1'b0;
    w_data = '0;
    pass_test("reset takes priority over read and write enables");

    // Test: r_data holds after a valid read when no read is accepted
    pulse_read();
    assert (r_data === test_data(130))
    else $fatal(1, "FAIL [r_data hold]: expected 0x%0h, got 0x%0h", test_data(130), r_data);
    pass_test("r_data holds without an accepted read");

    // Test: Reproducible randomized traffic is checked against a software queue
    reset_fifo();
    queue_mem.delete();
    blocked_write_hits = 0;
    blocked_read_hits = 0;
    simultaneous_empty_hits = 0;
    simultaneous_full_hits = 0;
    r_data_known = 1'b0;

    for (int cycle = 0; cycle < random_cycles; cycle++) begin
      @(negedge clk);
      occupancy_before = queue_mem.size();

      random_state = prng_next(random_state);
      w_en = random_state[0];
      r_en = random_state[1];
      w_data = DATA_WIDTH'(prng_next(random_state) >> 8);

      read_accepted = r_en && (queue_mem.size() != 0);
      write_accepted = w_en && (queue_mem.size() < FIFO_DEPTH);

      if (w_en && queue_mem.size() == FIFO_DEPTH) blocked_write_hits++;
      if (r_en && queue_mem.size() == 0) blocked_read_hits++;
      if (w_en && r_en && queue_mem.size() == 0) simultaneous_empty_hits++;
      if (w_en && r_en && queue_mem.size() == FIFO_DEPTH) simultaneous_full_hits++;

      if (read_accepted) expected_r_data = queue_mem.pop_front();
      if (write_accepted) queue_mem.push_back(w_data);

      @(posedge clk);
      #1;
      assert (!read_accepted || r_data === expected_r_data)
      else
        fail_random("read data mismatch", random_seed, cycle, occupancy_before, queue_mem.size(),
                    expected_r_data);
      if (read_accepted) r_data_known = 1'b1;
      assert (read_accepted || !r_data_known || r_data === expected_r_data)
      else
        fail_random("r_data changed without an accepted read", random_seed, cycle, occupancy_before,
                    queue_mem.size(), expected_r_data);
      assert (empty === (queue_mem.size() == 0) && full === (queue_mem.size() == FIFO_DEPTH))
      else
        fail_random("flags do not match model occupancy", random_seed, cycle, occupancy_before,
                    queue_mem.size(), expected_r_data);
    end

    $display(
        "Random coverage (observed only; no random hit minimums; directed tests cover these cases): blocked_writes=%0d blocked_reads=%0d simultaneous_empty=%0d simultaneous_full=%0d",
        blocked_write_hits, blocked_read_hits, simultaneous_empty_hits, simultaneous_full_hits);
    pass_test("seeded randomized traffic matches the queue model");
    $display("ALL DIRECTED AND RANDOMIZED TESTS PASSED");
    $finish;
  end
endmodule
