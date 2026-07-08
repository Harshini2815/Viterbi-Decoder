# Viterbi Decoder in Bluespec SystemVerilog

This project implements a **Viterbi Decoder** as part of the **CS6230: CAD for VLSI** course.
The design is written entirely in **Bluespec SystemVerilog (BSV)** and determines the most probable sequence of hidden states from a given sequence of observations in a **Hidden Markov Model (HMM)**.

---

## 1. Design Overview

The core of this project is the `mkViterbiDecoder` module, which implements the Viterbi algorithm as a **pipelined state machine**.
A key design constraint was the **prohibition of native `+` or `*` operators** for floating-point arithmetic.
To meet this constraint, the design is modularized into two key components.

### `final_model.bsv` — Main Decoder

This module implements the overall control flow of the Viterbi algorithm through the following stages:

1. **S0_State (Initialization):**
   - Loads initial state probabilities from TestBench by combining start-state transitions (`A.dat`) with the emission probabilities (`B.dat`) of the first observation.
   - Adds PREV_TRANSMIT to write the initial probability column to the external `prevVec`.


2. **S1_State (From t = 1 to t = T (end)):**
   - `PREV_READ`: Reads probabilities from `prevVec`.
   - `CURR_TRANSMIT`: Writes newly computed probabilities to `currVec`.
   - `BACK_TRANSMIT`: Writes the chosen path pointer to the external `backVec`. 
   - `PREV_CURR_SWITCH`: Signals the testbench to swap the `prevVec` and `currVec` pointers for the next iteration.

3. **S2_State (Termination Step - Finding Max probability):**
   - `CURR_READ`: Reads the final column from `currVec` to find the max probability
   - `PATH_READ/UPDATE_PATH`: Iteratively reads from the external `backVec` to reconstruct the final path.


---

### `fp_adder.bsv` — Custom Floating-Point Adder

This module implements a **custom 32-bit pipelined floating-point adder (`mkFPAdder`)** used for all log-domain additions required in the Viterbi computation.
- It first unpacks inputs taken through `put_ops` floats into sign, exponent, and mantissa fields using `unpackFloat`.
- It aligns exponents, performs mantissa addition or subtraction based on operand signs, and finally normalizes and reassembles the result.
- The computed result is stored in a register and returned through `get_result`.


---

## 2. Compilation and Execution Instructions

This project includes a fully automated verification and synthesis environment for reproducible testing.

### Prerequisites

1. **Bluespec Compiler:** `bsc` must be installed and accessible in the system `PATH`.
2. **Make:** Required for compiling the design and running simulations.
3. **Python 3:** Used for generating and verifying test cases.
4. **Dependencies:**

   ```bash
   pip install numpy
   ```

---

### Automated Verification (Recommended)

The `verify_decoder.sh` script automates the complete process of test generation, compilation, simulation, and output comparison.

```bash
chmod +x verify_decoder.sh
./verify_decoder.sh
```

The script produces  results for each test case directory and summarizes the verification status.

---

### Manual Verification (Single Test Case)

To run a single test case manually (for example, `test_cases/small`):

1. **Generate test cases:**

   ```bash
   python3 generate_tests_cases.py
   ```
2. **Copy test files:**

   ```bash
   cp test_cases/small/*.dat .
   ```
3. **Run BSV simulation:**

   ```bash
   make b_sim
   ```
4. **Run the reference model:**

   ```bash
   python3 tester.py
   ```

---

## 3. Maximum Clock Frequency Achieved

| Metric                             | Value                                                     |
| ---------------------------------- | --------------------------------------------------------- |
| **Maximum Clock Frequency (Fmax)** | 167 MHz                                                   |
| **Target Clock Period**            | 6.00 ns                                                   |
| **Synthesis Environment**          | Shakti Docker Image (Bluespec + Synopsys Design Compiler) |

---

## 4. Key Highlights

* From an internal register-based design to a fully external, memory-mapped structure using handshake interfaces for all vector and path data is achieved.
* Custom 32-bit pipelined floating-point arithmetic unit replacing native operators.
* Automated and customizable verification framework integrated with Python.
* Modular design with distinct computation, control, and memory units.
* Achieved significant reductions in power and area while maintaining target performance.
