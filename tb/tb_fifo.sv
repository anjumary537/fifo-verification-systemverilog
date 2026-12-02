module tb_fifo;
  logic       clk = 0, rst;
  logic       wr_en, rd_en;
  logic [7:0] din, dout;
  logic       full, empty;

  logic [7:0] ref_q[$];       // model: what SHOULD be inside
  logic [7:0] last_dout;      // last value really read

  fifo dut (.*);
  always #5 clk = ~clk;

  // ================= TASKS =================
  task do_reset();
    rst = 1; wr_en = 0; rd_en = 0; din = 0;
    ref_q.delete();
    last_dout = 0;
    @(negedge clk); @(negedge clk);
    rst = 0;
  endtask

  task write(input logic [7:0] data);
    @(negedge clk);
    wr_en = 1;
    din   = data;
    if (ref_q.size() < 4) ref_q.push_back(data);
    @(negedge clk);
    wr_en = 0;
  endtask

  task read_and_check();
    logic [7:0] expected;
    logic       was_empty;
    @(negedge clk);
    rd_en = 1;
    was_empty = (ref_q.size() == 0);
    @(negedge clk);
    rd_en = 0;
    if (!was_empty) begin
      expected  = ref_q.pop_front();
      last_dout = expected;
      if (dout !== expected) $error("Expected %0d, got %0d", expected, dout);
    end
    else begin
      if (dout !== last_dout) $error("Read from empty FIFO changed dout! got %0d", dout);
    end
  endtask

  // ⭐ ================= COVERAGE (the checklist) =================
  covergroup fifo_cg;

  // Checklist 1: how full is the FIFO?
  cp_count: coverpoint dut.count {
    bins empty  = {0};
    bins partly = {[1:3]};
    bins full   = {4};
  }

  // Checklist 2: did we ever try to WRITE while FULL?
  cp_wr_full: coverpoint (wr_en && full) {
    bins happened = {1};
  }

  // Checklist 3: did we ever try to READ while EMPTY?
  cp_rd_empty: coverpoint (rd_en && empty) {
    bins happened = {1};
  }

  // Checklist 4: which values did we write?
  cp_din: coverpoint din iff (wr_en) {
    bins zero   = {0};
    bins middle = {[1:254]};
    bins max    = {255};
  }

endgroup
  //  ============================================================
fifo_cg cg = new();                   // ← creates "cg"
always @(posedge clk) cg.sample();    // ← ticks the boxes
  // ================= TESTS =================
  initial begin
    $dumpfile("dump.vcd"); $dumpvars;
    do_reset();
    if (empty !== 1) $error("After reset, FIFO should be empty");

    // TEST 1: order
    write(5); write(9); write(2);
    read_and_check(); read_and_check(); read_and_check();

    // TEST 2: full
    write(10); write(20); write(30); write(40);
    if (full !== 1) $error("FIFO should be full after 4 writes");
    write(50);
    read_and_check(); read_and_check(); read_and_check(); read_and_check();
    if (empty !== 1) $error("FIFO should be empty after 4 reads");

    // TEST 3: read when empty
    read_and_check();

    // TEST 4: random values AND random write/read
    for (int i = 0; i < 50; i++) begin
      if ($urandom_range(1, 0) == 1)
        write($urandom_range(255, 0));
     else
       read_and_check();
    end
   // TEST 5: edge values
//write(0);   write(255);
//read_and_check(); read_and_check();

   $display("count    = %0.1f %%", cg.cp_count.get_coverage());
   $display("wr_full  = %0.1f %%", cg.cp_wr_full.get_coverage());
   $display("rd_empty = %0.1f %%", cg.cp_rd_empty.get_coverage());
   $display("din      = %0.1f %%", cg.cp_din.get_coverage());
   $display("Test finished");
   $finish;
  end
endmodule
