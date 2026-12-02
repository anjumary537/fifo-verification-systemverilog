module fifo (
  input  logic       clk, rst,
  input  logic       wr_en, rd_en,
  input  logic [7:0] din,
  output logic [7:0] dout,
  output logic       full, empty
);
  // ---- storage ----
  logic [7:0] mem [0:3];        // 4 boxes, each 8 bits
  logic [1:0] wr_ptr, rd_ptr;   // arrows W and R (2 bits → wrap 3 → 0)
  logic [2:0] count;            // items inside: 0..4 (needs 3 bits!)

  // ---- status ----
  assign full  = (count == 4);
  assign empty = (count == 0);

  always_ff @(posedge clk) begin
    if (rst) begin
      wr_ptr <= 0;
      rd_ptr <= 0;
      count  <= 0;
      dout   <= 0;
    end
    else begin
      // ---- WRITE: put din where W points, move W ----
      if (wr_en && !full) begin
        mem[wr_ptr] <= din;
        wr_ptr      <= wr_ptr + 1;
      end

      // ---- READ: take value where R points, move R ----
      if (rd_en && !empty) begin
        dout   <= mem[rd_ptr];
        rd_ptr <= rd_ptr + 1;
      end

      // ---- COUNT: +1 write only, -1 read only, same otherwise ----
      case ({wr_en && !full, rd_en && !empty})
        2'b10:   count <= count + 1;   // wrote only
        2'b01:   count <= count - 1;   // read only
        default: count <= count;       // both, or neither
      endcase
    end
  end
endmodule
