# Synchronous FIFO – Design & Verification (SystemVerilog)

A 4-entry, 8-bit synchronous FIFO, verified with two SystemVerilog
testbenches: a module-based layered testbench and a fully class-based
testbench. Simulated with Cadence Xcelium (EDA Playground).

## Design (`rtl/fifo.sv`)
- Circular buffer with 2-bit read/write pointers (wrap-around)
- 3-bit occupancy counter driving `full` / `empty` flags
- Writes are ignored when full, reads are ignored when empty

## Testbenches

| File | Style | Contents |
|---|---|---|
| `tb/tb_fifo.sv` | module-based, layered | directed + random tests, monitor, mailbox, scoreboard, coverage, SVA |
| `tb/tb_fifo_class.sv` | fully class-based | generator, driver, monitor, scoreboard and environment classes |

## Class-based architecture (`tb/tb_fifo_class.sv`)

```
 environment
 ├── generator ──mailbox──► driver ──virtual interface──► DUT pins
 │                                                           │
 └── scoreboard ◄──mailbox── monitor ◄──virtual interface────┘
```

- **Interface** (`fifo_if`): bundles all DUT signals; classes access it
  through a **virtual interface** passed in their constructors.
- **Transaction** (`fifo_txn`): `rand` fields with a `dist` constraint
  (~70% writes) to steer the test toward full/overflow; `virtual` methods,
  so derived transactions (e.g. write-only) can override behavior.
- **Generator:** creates a new randomized transaction for each item and
  sends it to the driver through a mailbox.
- **Driver:** takes transactions from the mailbox and drives the pins.
- **Monitor:** samples the pins and rebuilds transactions. Read data is
  sampled one cycle after the read request, when `dout` is valid.
- **Scoreboard:** keeps its own queue-based reference model, fed only by
  the monitor, and compares every read. It never uses the DUT's
  `full`/`empty` flags, so a bug in those flags cannot fool the checker.
- **Environment:** builds and connects all components, starts the
  `forever` tasks with `fork … join_none`, and waits for a drain time
  before reporting.

Result: 2000 random transactions, 0 scoreboard errors, 100% functional coverage.

## Coverage and assertions (both testbenches)
- **Functional coverage:** occupancy (empty / partly / full),
  write-when-full, read-when-empty, data edge values.
  Coverage holes were found and closed with directed tests (100%).
- **SystemVerilog Assertions (SVA)**, checked on every clock edge:
  | Assertion | Rule |
  |---|---|
  | `a_not_full_and_empty` | the FIFO is never full and empty at the same time |
  | `a_no_read_when_empty` | a read from an empty FIFO does not change `dout` |
  | `a_no_write_when_full` | a write to a full FIFO changes neither `count` nor the write pointer |

## Tests (`tb/tb_fifo.sv`)
- **Directed:** FIFO order, overflow (write when full), underflow
  (read when empty), edge data values 0 and 255
- **Constrained-random:** 2000 random transactions, reproducible with `-seed`
- **Inheritance:** a write-only transaction class (derived from `fifo_txn`)
  reused with the same driver task, without changing it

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
- After converting the testbench to an interface, the results were
  identical (same seed, same counts), confirming a behavior-preserving refactor.

## How to run
EDA Playground → Cadence Xcelium, run options:
`-timescale 1ns/1ns -sysv -access +rw -coverage functional`

## Next steps
- UVM version of the testbench
- Parameterized depth/width
- Simultaneous read/write corner case
