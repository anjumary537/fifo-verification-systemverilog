// ================= TRANSACTION (the order slip) =================
class fifo_txn;
  rand bit       is_write;
  rand bit [7:0] data;
  constraint c_mostly_write { is_write dist {1 := 7, 0 := 3}; }
  function void print();
    $display("%s data=%0d", is_write ? "WRITE" : "READ ", data);
  endfunction
endclass

module tb_fifo;
  logic       clk = 0, rst;
  logic       wr_en, rd_en;
  logic [7:0] din, dout;
  logic       full, empty;

  fifo dut (.*);
  always #5 clk = ~clk;
  mailbox #(fifo_txn) mon2sb = new();

  // ================= DRIVER TASKS (only press buttons) =================
  task do_reset();
    rst = 1; wr_en = 0; rd_en = 0; din = 0;
    @(negedge clk); @(negedge clk);
    rst = 0;
  endtask

  task write(input logic [7:0] data);
    @(negedge clk);
    wr_en = 1;
    din   = data;
    @(negedge clk);
    wr_en = 0;
  endtask

  task read();                          // ⭐ just press READ, no checking
    @(negedge clk);
    rd_en = 1;
    @(negedge clk);
    rd_en = 0;
  endtask

  task drive(fifo_txn t);
    if (t.is_write) write(t.data);
    else            read();             // ⭐ read() instead of read_and_check()
  endtask

  // ================= COVERAGE =================
  covergroup fifo_cg;
    cp_count: coverpoint dut.count {
      bins empty  = {0};
      bins partly = {[1:3]};
      bins full   = {4};
    }
    cp_wr_full:  coverpoint (wr_en && full)  { bins happened = {1}; }
    cp_rd_empty: coverpoint (rd_en && empty) { bins happened = {1}; }
    cp_din: coverpoint din iff (wr_en) {
      bins zero   = {0};
      bins middle = {[1:254]};
      bins max    = {255};
    }
  endgroup
  fifo_cg cg = new();
  always @(posedge clk) cg.sample();

  // ================= MONITOR (the camera) =================
  logic rd_seen = 0;
  always @(posedge clk) begin
    fifo_txn m;
    if (rd_seen) begin
      m = new(); m.is_write = 0; m.data = dout;
      mon2sb.put(m);
    end
    rd_seen <= (!rst && rd_en);
    if (!rst && wr_en) begin
      m = new(); m.is_write = 1; m.data = din;
      mon2sb.put(m);
    end
  end

  // ================= SCOREBOARD (the judge) =================
  int sb_wr = 0, sb_rd = 0, sb_err = 0;
  initial begin
    fifo_txn    s;
    logic [7:0] sb_q[$];
    logic [7:0] expected;
    logic [7:0] sb_last;
    sb_last = 0;
    forever begin
      mon2sb.get(s);
      if (s.is_write) begin
        sb_wr++;
        if (sb_q.size() < 4) sb_q.push_back(s.data);
      end
      else begin
        sb_rd++;
        if (sb_q.size() > 0) begin
          expected = sb_q.pop_front();
          sb_last  = expected;
        end
        else expected = sb_last;
        if (s.data !== expected) begin
          $error("SB: expected %0d, camera saw %0d", expected, s.data);
          sb_err++;
        end
      end
    end
  end

  // ================= ASSERTIONS =================
  a_not_full_and_empty: assert property (
    @(posedge clk) disable iff (rst) !(full && empty)
  ) else $error("FIFO is FULL and EMPTY at the same time!");

  a_no_read_when_empty: assert property (
    @(posedge clk) disable iff (rst) (rd_en && empty) |=> $stable(dout)
  ) else $error("Read from EMPTY FIFO changed dout!");

  a_no_write_when_full: assert property (
    @(posedge clk) disable iff (rst)
    (wr_en && full && !rd_en) |=> $stable(dut.count) && $stable(dut.wr_ptr)
  ) else $error("Write to FULL FIFO changed count or write pointer!");

  // ================= TESTS =================
  initial begin
    fifo_txn t;
    int n_wr;
    n_wr = 0;

    $dumpfile("dump.vcd"); $dumpvars;
    do_reset();
    if (empty !== 1) $error("After reset, FIFO should be empty");

    // TEST 1: order
    write(5); write(9); write(2);
    read(); read(); read();

    // TEST 2: full
    write(10); write(20); write(30); write(40);
    if (full !== 1) $error("FIFO should be full after 4 writes");
    write(50);
    read(); read(); read(); read();
    if (empty !== 1) $error("FIFO should be empty after 4 reads");

    // TEST 3: read when empty
    read();

    // TEST 4: edge values
    write(0); write(255);
    read(); read();

    // TEST 5: random objects
    t = new();
    for (int i = 0; i < 2000; i++) begin
      void'(t.randomize());
      if (t.is_write) n_wr++;
      drive(t);
    end

    repeat (2) @(posedge clk);          // drain: let the last slip arrive
    $display("Writes: %0d of 2000 (%0.1f %%)", n_wr, n_wr * 100.0 / 2000);
    $display("Scoreboard: %0d writes, %0d reads, %0d errors", sb_wr, sb_rd, sb_err);
    $display("count    = %0.1f %%", cg.cp_count.get_coverage());
    $display("wr_full  = %0.1f %%", cg.cp_wr_full.get_coverage());
    $display("rd_empty = %0.1f %%", cg.cp_rd_empty.get_coverage());
    $display("din      = %0.1f %%", cg.cp_din.get_coverage());
    $display("Test finished");
    $finish;
  end
endmodule
