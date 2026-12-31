# Synchronous FIFO – Design & Verification (SystemVerilog)

A 4-entry, 8-bit synchronous FIFO and a self-checking, layered
SystemVerilog testbench, simulated with Cadence Xcelium (EDA Playground).

## Design (`rtl/fifo.sv`)
- Circular buffer with 2-bit read/write pointers (wrap-around)
- 3-bit occupancy counter driving `full` / `empty` flags
- Writes are ignored when full, reads are ignored when empty

## Testbench architecture (`tb/tb_fifo.sv`)

```
transaction ──► driver ──► DUT pins
                             ├──► monitor ──mailbox──► scoreboard (model + check)
                             ├──► functional coverage
                             └──► SVA assertions
```

- **Transaction class** (`fifo_txn`): `rand` fields for operation and data,
  with a `dist` constraint (~70% writes) to steer the test toward full/overflow.
- **Driver** tasks: only drive the pins (write / read); no checking.
- **Monitor:** samples the pins and rebuilds transactions. Read data is
  sampled one cycle after the read request, when `dout` is valid.
- **Mailbox:** carries the monitor's transactions to the scoreboard.
- **Scoreboard:** keeps its own queue-based reference model, fed only by the
  monitor, and compares every read. It never uses the DUT's `full`/`empty`
  flags, so a bug in those flags cannot fool the checker. A short drain time
  at the end lets the last transactions reach the scoreboard.
- **Functional coverage:** occupancy (empty / partly / full),
  write-when-full, read-when-empty, data edge values.
  Coverage holes were found and closed with directed tests (100%).
- **SystemVerilog Assertions (SVA)**, checked on every clock edge:
  | Assertion | Rule |
  |---|---|
  | `a_not_full_and_empty` | the FIFO is never full and empty at the same time |
  | `a_no_read_when_empty` | a read from an empty FIFO does not change `dout` |
  | `a_no_write_when_full` | a write to a full FIFO changes neither `count` nor the write pointer |

## Tests
- **Directed:** FIFO order, overflow (write when full), underflow
  (read when empty), edge data values 0 and 255
- **Constrained-random:** 2000 random transactions, reproducible with `-seed`

## Bug injection
To check that the testbench really finds bugs, I injected design bugs:

| Injected bug | Caught by |
|---|---|
| Counter only 2 bits wide (wraps at 4 → FIFO reports empty when full) | full-flag check, scoreboard (lost and stuck data) |
| Read allowed when FIFO is empty | read-when-empty check / scoreboard |
| `full` flag always 1 | `a_not_full_and_empty` at the first cycle after reset, 75 ns before the scoreboard |
| Write allowed when FIFO is full (overwrites oldest data) | `a_no_write_when_full`, one cycle after the bad write, before the scoreboard saw the corrupted data |

The randomized test alone also detected the counter bug, without the
directed "fill the FIFO" test.

## Lessons learned
- The first version of `a_no_write_when_full` only checked `count` and
  missed the overwrite bug. Adding the write pointer made it catch the bug:
  an assertion only catches what it checks.
- An early reference model used the DUT's `full` flag and was fooled by the
  counter bug. Making the model count on its own gave honest error messages.
- The scoreboard first reported one read too few: the last read's data
  arrives one cycle later. A drain time before reporting fixed it.

## How to run
EDA Playground → Cadence Xcelium, run options:
`-timescale 1ns/1ns -sysv -access +rw -coverage functional`

## Next steps
- Parameterized depth/width
- Fully class-based and UVM testbench
