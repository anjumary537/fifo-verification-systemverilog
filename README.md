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
- **Randomized test:** random data and a random mix of reads and
  writes (2000 transactions), reproducible with `-seed`
- **Functional coverage:** occupancy (empty / partly / full),
  write-when-full, read-when-empty, data edge values.
  Coverage holes were found and closed with directed tests (100%).
- **SystemVerilog Assertions (SVA)**, checked on every clock edge:
  | Assertion | Rule |
  |---|---|
  | `a_not_full_and_empty` | the FIFO is never full and empty at the same time |
  | `a_no_read_when_empty` | a read from an empty FIFO does not change `dout` |
  | `a_no_write_when_full` | a write to a full FIFO changes neither `count` nor the write pointer |

## Bug injection
To check that the testbench really finds bugs, I injected design bugs:

| Injected bug | Caught by |
|---|---|
| Counter only 2 bits wide (wraps at 4 → FIFO reports empty when full) | full-flag check, scoreboard (lost and stuck data) |
| Read allowed when FIFO is empty | read-when-empty check |
| `full` flag always 1 | `a_not_full_and_empty` at the first cycle after reset, 75 ns before the scoreboard |
| Write allowed when FIFO is full (overwrites oldest data) | `a_no_write_when_full`, one cycle after the bad write, before the scoreboard saw the corrupted data |

The randomized test alone also detected the counter bug, without the
directed "fill the FIFO" test.

**Lesson learned:** the first version of `a_no_write_when_full` only
checked `count` and missed the overwrite bug. Adding the write pointer
to the rule made it catch the bug: an assertion only catches what it checks.

## How to run
EDA Playground → Cadence Xcelium, run options:
`-timescale 1ns/1ns -sysv -access +rw -coverage functional`

## Next steps
- Parameterized depth/width
- Class-based and UVM testbench
