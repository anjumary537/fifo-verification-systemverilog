// ================= INTERFACE (the cable) =================
interface fifo_if (input logic clk);
  logic       rst;
  logic       wr_en, rd_en;
  logic [7:0] din, dout;
  logic       full, empty;
endinterface

// ================= TRANSACTION (the slip) =================
class fifo_txn;
  rand bit       is_write;
  rand bit [7:0] data;
  constraint c_mostly_write { is_write dist {1 := 7, 0 := 3}; }
  virtual function void print();
    $display("%s data=%0d", is_write ? "WRITE" : "READ ", data);
  endfunction
endclass

// ================= GENERATOR (writes the slips) =================
class generator;
  mailbox #(fifo_txn) gen2drv;
  int n;                                       // how many slips to make

  function new(mailbox #(fifo_txn) gen2drv, int n);
    this.gen2drv = gen2drv;
    this.n       = n;
  endfunction

  task run();
    fifo_txn t;
    repeat (n) begin
      t = new();                               // ⭐ a NEW slip every time
      if (!t.randomize()) $fatal(1, "randomize failed");
      gen2drv.put(t);                          // hand it to the driver
    end
  endtask
endclass

// ================= DRIVER (the cook) =================
class driver;
  virtual fifo_if vif;                         // 🎮 the remote / phone number
  mailbox #(fifo_txn) gen2drv;

  function new(virtual fifo_if vif, mailbox #(fifo_txn) gen2drv);
    this.vif     = vif;
    this.gen2drv = gen2drv;
  endfunction

  task reset();
    vif.rst = 1; vif.wr_en = 0; vif.rd_en = 0; vif.din = 0;
    repeat (2) @(negedge vif.clk);
    vif.rst = 0;
  endtask

  task write(input logic [7:0] data);
    @(negedge vif.clk);
    vif.wr_en = 1;
    vif.din   = data;
    @(negedge vif.clk);
    vif.wr_en = 0;
  endtask

  task read();
    @(negedge vif.clk);
    vif.rd_en = 1;
    @(negedge vif.clk);
    vif.rd_en = 0;
  endtask

  task run();
    fifo_txn t;
    forever begin
      gen2drv.get(t);                          // wait for the next slip
      if (t.is_write) write(t.data);
      else            read();
    end
  endtask
endclass

// ================= MONITOR (the camera) =================
class monitor;
  virtual fifo_if vif;
  mailbox #(fifo_txn) mon2sb;

  function new(virtual fifo_if vif, mailbox #(fifo_txn) mon2sb);
    this.vif    = vif;
    this.mon2sb = mon2sb;
  endfunction

  task run();
    fifo_txn m;
    logic    rd_seen;
    rd_seen = 0;
    forever begin
      @(posedge vif.clk);
      if (rd_seen) begin
        m = new(); m.is_write = 0; m.data = vif.dout;
        mon2sb.put(m);
      end
      rd_seen = (!vif.rst && vif.rd_en);
      if (!vif.rst && vif.wr_en) begin
        m = new(); m.is_write = 1; m.data = vif.din;
        mon2sb.put(m);
      end
    end
  endtask
endclass

// ================= SCOREBOARD (the judge) =================
class scoreboard;
  mailbox #(fifo_txn) mon2sb;
  int sb_wr, sb_rd, sb_err;

  function new(mailbox #(fifo_txn) mon2sb);
    this.mon2sb = mon2sb;
  endfunction

  task run();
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
  endtask
endclass

// ================= ENVIRONMENT (builds and connects everyone) =================
class environment;
  virtual fifo_if     vif;
  mailbox #(fifo_txn) gen2drv, mon2sb;
  generator  gen;
  driver     drv;
  monitor    mon;
  scoreboard sb;

  function new(virtual fifo_if vif, int n);
    this.vif = vif;
    gen2drv = new();                           // the two postboxes
    mon2sb  = new();
    gen = new(gen2drv, n);                     // build each part,
    drv = new(vif, gen2drv);                   // handing it its
    mon = new(vif, mon2sb);                    // remote and postbox
    sb  = new(mon2sb);
  endfunction

  task run();
    drv.reset();
    fork                                       // start the forever parts
      drv.run();
      mon.run();
      sb.run();
    join_none
    gen.run();                                 // make all the slips
    while (gen2drv.num() != 0) @(posedge vif.clk);   // wait until the driver took the last one
    repeat (5) @(posedge vif.clk);             // drain ☕
  endtask
endclass

// ================= TOP MODULE =================
module tb_fifo;
  logic clk = 0;
  always #5 clk = ~clk;

  fifo_if intf (clk);

  fifo dut (
    .clk(clk), .rst(intf.rst), .wr_en(intf.wr_en), .rd_en(intf.rd_en),
    .din(intf.din), .dout(intf.dout), .full(intf.full), .empty(intf.empty)
  );

  // ----- coverage (same as before) -----
  covergroup fifo_cg;
    cp_count: coverpoint dut.count { bins empty = {0}; bins partly = {[1:3]}; bins full = {4}; }
    cp_wr_full:  coverpoint (intf.wr_en && intf.full)  { bins happened = {1}; }
    cp_rd_empty: coverpoint (intf.rd_en && intf.empty) { bins happened = {1}; }
    cp_din: coverpoint intf.din iff (intf.wr_en) { bins zero = {0}; bins middle = {[1:254]}; bins max = {255}; }
  endgroup
  fifo_cg cg = new();
  always @(posedge clk) cg.sample();

  // ----- assertions (same as before) -----
  a_not_full_and_empty: assert property (
    @(posedge clk) disable iff (intf.rst) !(intf.full && intf.empty)
  ) else $error("FIFO is FULL and EMPTY at the same time!");
  a_no_read_when_empty: assert property (
    @(posedge clk) disable iff (intf.rst) (intf.rd_en && intf.empty) |=> $stable(intf.dout)
  ) else $error("Read from EMPTY FIFO changed dout!");
  a_no_write_when_full: assert property (
    @(posedge clk) disable iff (intf.rst)
    (intf.wr_en && intf.full && !intf.rd_en) |=> $stable(dut.count) && $stable(dut.wr_ptr)
  ) else $error("Write to FULL FIFO changed count or write pointer!");

  // ----- the test -----
  environment env;
  initial begin
    env = new(intf, 2000);                     // 🎮 hand the real cable to the environment
    env.run();
    $display("Scoreboard: %0d writes, %0d reads, %0d errors",
             env.sb.sb_wr, env.sb.sb_rd, env.sb.sb_err);
    $display("count    = %0.1f %%", cg.cp_count.get_coverage());
    $display("wr_full  = %0.1f %%", cg.cp_wr_full.get_coverage());
    $display("rd_empty = %0.1f %%", cg.cp_rd_empty.get_coverage());
    $display("din      = %0.1f %%", cg.cp_din.get_coverage());
    $display("Test finished");
    $finish;
  end
endmodule
