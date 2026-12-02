# Synchronous FIFO – Design & Verification (SystemVerilog)

A 4-entry, 8-bit synchronous FIFO and a self-checking SystemVerilog
testbench, simulated with Cadence Xcelium (EDA Playground).

## Design (`rtl/fifo.sv`)
- Circular buffer with 2-bit read/write pointers (wrap-around)
- 3-bit occupancy counter driving `full` / `empty` flags
- Writes are ignored when full, reads are ignored when empty

## Testbench (`tb/tb_fifo.sv`)
- **Tasks** for reset, write and read-and-check
- **Reference model:** a SystemVerilog queue that predicts every output.
  It is independent of the DUT: it never uses the DUT's `full`/`empty`
  flags, so a bug in those flags cannot fool the checker.
- **Directed tests:** FIFO order, overflow (write when full),
  underflow (read when empty), edge data values 0 and 255
- **Constrained-random test:** random data and a random mix of
  reads and writes; reproducible with `-seed`
- **Functional coverage:** occupancy (empty / partly / full),
  write-when-full, read-when-empty, data edge values.
  Coverage holes were found and closed with directed tests (100%).

## Bug injection
To check that the testbench really finds bugs, I injected design bugs:
| Injected bug | Caught by |
|---|---|
| Counter only 2 bits wide (wraps at 4 → FIFO reports empty when full) | full-flag check, scoreboard (lost and stuck data) |
| Read allowed when FIFO is empty | read-when-empty check |

The random test alone also detected the counter bug, without the
directed "fill the FIFO" test.

## How to run
EDA Playground → Cadence Xcelium, run options:
`-timescale 1ns/1ns -sysv -access +rw -coverage functional`

## Next steps
- Parameterized depth/width
- SystemVerilog Assertions (SVA)
- Class-based and UVM testbench
