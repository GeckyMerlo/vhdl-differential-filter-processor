# VHDL Differential Filter Processor

Hardware project developed for the **Digital Logic Networks Final Project** at **Politecnico di Milano** (Academic Year 2024/2025).

## Overview

This project implements a fully synchronous VHDL module capable of:

1. Reading a sequence of signed 8-bit values from external memory.
2. Applying a configurable differential filter (order 3 or order 5).
3. Normalizing the result using shift-based approximations.
4. Saturating outputs to the range `[-128, 127]`.
5. Writing the filtered sequence back to memory.

The design communicates with a single-port RAM through dedicated control and addressing signals and follows a START/DONE handshake protocol.

---

## Features

- Support for:
  - 3rd-order differential filter
  - 5th-order differential filter
- Runtime-configurable filter coefficients
- Signed arithmetic support
- Output saturation (clamping)
- Memory-mapped operation
- Fully synchronous design
- Reset support during execution
- Three-stage processing pipeline
- Synthesizable FPGA implementation

---

## Memory Layout

Starting from the base address `ADD`, the module expects:

| Offset | Content |
|----------|----------|
| 0-1 | Sequence length K |
| 2 | Filter selection byte S |
| 3-16 | Filter coefficients C1-C14 |
| 17..17+K-1 | Input sequence W |

The filtered output sequence is written at:

```text
ADD + 17 + K
```

---

## Filter Equations

The module computes:

```text
f'(i) = (1/n) * Σ(Cj · f(i+j))
```

where:

### 3rd-Order Filter

```text
l = 2
n = 12
```

### 5th-Order Filter

```text
l = 3
n = 60
```

Values outside the sequence boundaries are assumed to be zero.

---

## Architecture

The design is composed of two finite-state machines and a three-stage processing pipeline.

### Main FSM

Controls the overall execution flow:

```text
IDLE
  │
START
  ▼
PROCESSING
  │
END OF COMPUTATION
  ▼
DONE
  │
START = 0
  ▼
IDLE
```

### Memory Access FSM

Manages communication with external memory:

```text
READ
  ▼
READ_DELAY
  ▼
READ_DONE
  ▼
PIPELINE_STAGE1
  ▼
PIPELINE_STAGE2
  ▼
WRITE
  ▼
READ
```

### Internal Data Structures

#### Static Memory

Stores:

- Sequence length (K)
- Filter selection (S)
- Filter coefficients (C1-C14)

#### Shift Register

A 7-element sliding window used during filtering operations.

---

## Processing Pipeline

### Stage 1 – Product Computation

Computes:

```text
sample × coefficient
```

for all elements in the current window.

### Stage 2 – Accumulation

Computes:

```text
Σ products
```

to obtain the filtered value before normalization.

### Stage 3 – Normalization & Clamping

Performs:

- Shift-based normalization
- Negative-value correction
- Saturation to the signed 8-bit range

```text
[-128, 127]
```

before writing the result back to memory.

---

## Interface

```vhdl
entity project_reti_logiche is
port (
    i_clk      : in  std_logic;
    i_rst      : in  std_logic;
    i_start    : in  std_logic;
    i_add      : in  std_logic_vector(15 downto 0);

    o_done     : out std_logic;

    o_mem_addr : out std_logic_vector(15 downto 0);
    i_mem_data : in  std_logic_vector(7 downto 0);
    o_mem_data : out std_logic_vector(7 downto 0);
    o_mem_we   : out std_logic;
    o_mem_en   : out std_logic
);
end project_reti_logiche;
```

---

## Verification

The design was verified using both the official project testbenches and an extended validation suite.

### Testbenches

| Testbench | Description |
|------------|-------------|
| `tb2425.vhd` | Official reference testbench provided with the project specification. |
| `tb2425_es1.vhd` | Validation scenario derived from Specification Example 1. |
| `tb2425_es2.vhd` | Validation scenario derived from Specification Example 2. |
| `tb2425_es4.vhd` | Validation scenario derived from Specification Example 4. |
| `TestBench_mark2.vhd` | Extended verification suite covering advanced and edge-case scenarios. |

### Extended Validation

The verification process includes:

- Correct operation of the 3rd-order filter
- Correct operation of the 5th-order filter
- Output saturation verification
- Correct truncation during normalization
- Reset during execution
- Consecutive executions without reset
- Non-standard filter coefficient configurations
- Large-sequence stress testing

---

## Note on Testbenches

The VHDL implementation was entirely developed by the authors.

Some verification testbenches included in this repository were not originally written by us. They were obtained through collaboration and comparison with other student groups working on the same project, in addition to the official material provided by the course staff. They are included exclusively for validation and reproducibility purposes.

---

## Synthesis Results

Target clock period:

```text
20 ns
```

Vivado timing summary:

| Metric | Value |
|----------|----------|
| Slack | 8.722 ns |
| Data Path Delay | 11.165 ns |
| Logic Levels | 10 |
| LUT Utilization | 6.23 % |
| Register Utilization | 1.81 % |

The design successfully meets timing requirements with a comfortable timing margin.

---

## Repository Structure

```text
.
├── project_reti_logiche.vhd
│
├── Tb/
│   ├── tb2425.vhd
│   ├── tb2425_es1.vhd
│   ├── tb2425_es2.vhd
│   ├── tb2425_es4.vhd
│   └── TestBench_mark2.vhd
│
├── Documentation/
│   ├── project-schematic1.jpeg
│   ├── project-schematic2
│   └── Report.pdf
│
└── README.md
```

---

## Documentation

Additional documentation is available in the `Documentation/` directory:

- **Report.pdf** – Complete project report describing the design choices, architecture, implementation details, verification methodology, and synthesis results.
- **project-schematic1.jpeg** – Synthesized architecture overview.
- **project-schematic2** – Additional schematic generated during synthesis.

---

## Authors

**Giacomo Merlo**  
**Botond Meszaros**

Politecnico di Milano  
Computer Engineering

Academic Year 2024/2025