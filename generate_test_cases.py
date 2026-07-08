import os
import struct
import numpy as np
import random
import shutil

TEST_CASES_DIR = "test_cases"
LOG_ZERO = -1000.0
LOG_ONE = 0.0

class Color:
    YELLOW = "\033[93m"
    RESET = "\033[0m"

def log(msg, color = Color.RESET):
    print(f"{color}{msg}{Color.RESET}")

def write_float(f, val):
    if val == -np.inf:
        val = LOG_ZERO
    f.write(f"{struct.pack('>f', np.float32(val)).hex().upper()}\n")

def gen_testcase(name, states = 2, obs = 3, seq_len = 3, pattern = "random", num_seq = 1):
    path = os.path.join(TEST_CASES_DIR, name)
    os.makedirs(path, exist_ok=True)

    with open(os.path.join(path, "N.dat"), "w") as f:
        f.write(f"{states:08X}\n{obs:08X}\n")

    with open(os.path.join(path, "A.dat"), "w") as f:
        for _ in range((states + 1) * states):
            write_float(f, np.log(random.uniform(0.1, 1.0)))

    with open(os.path.join(path, "B.dat"), "w") as f:
        for _ in range(states * obs):
            write_float(f, np.log(random.uniform(0.1, 1.0)))

    with open(os.path.join(path, "input.dat"), "w") as f:
        for _ in range(num_seq):
            if pattern == "FFF":
                seq = ["FFFFFFFF"] * seq_len
            elif pattern == "one_FFF":
                seq = [f"{1:08X}", "FFFFFFFF", f"{2:08X}"]
            elif pattern == "zero":
                seq = ["00000000"] * seq_len
            else:
                seq = [f"{random.randint(1, obs):08X}" for _ in range(seq_len)]
            for s in seq:
                f.write(f"{s}\n")
            f.write("FFFFFFFF\n")
        f.write("00000000\n")
    return path

def gen_custom_testcase(name, A_matrix, B_matrix, input_seqs):
    states = A_matrix.shape[1]
    obs = B_matrix.shape[1]
    path = os.path.join(TEST_CASES_DIR, name)
    os.makedirs(path, exist_ok=True)

    with open(os.path.join(path, "N.dat"), "w") as f:
        f.write(f"{states:08X}\n{obs:08X}\n")

    with open(os.path.join(path, "A.dat"), "w") as f:
        for row in A_matrix:
            for val in row:
                write_float(f, val)

    with open(os.path.join(path, "B.dat"), "w") as f:
        for row in B_matrix:
            for val in row:
                write_float(f, val)

    with open(os.path.join(path, "input.dat"), "w") as f:
        for seq in input_seqs:
            for s_int in seq:
                if s_int == 0xFFFFFFFF:
                    f.write("FFFFFFFF\n")
                else:
                    f.write(f"{s_int:08X}\n")
            f.write("FFFFFFFF\n")
        f.write("00000000\n")
    return path

def main():
    log(f"Test Cases Directory: {TEST_CASES_DIR}", Color.YELLOW)

    os.makedirs(TEST_CASES_DIR, exist_ok = True)

    gen_testcase("random_small", states = 4, obs = 7, seq_len = 5)
    gen_testcase("random_medium", states = 12, obs = 10, seq_len = 30, num_seq = 10)
    gen_testcase("random_large", states = 30, obs = 30, seq_len = 60, num_seq = 10)
    log("→ Standard Random Cases Generated")

    gen_testcase("edge_min_1s1o", states = 1, obs = 1, seq_len = 5, num_seq = 2)
    gen_testcase("edge_min_1s3o", states = 1, obs = 3, seq_len = 10)
    gen_testcase("edge_min_3s1o", states = 3, obs = 1, seq_len = 10)
    log("→ Minimal Parameter Cases Generated")

    gen_testcase("edge_in_fff", states = 2, obs = 2, seq_len = 5, pattern = "FFF", num_seq = 3)
    gen_testcase("edge_in_one_fff", states = 2, obs = 3, pattern = "one_FFF")
    log("→ Input Sequence Edge Cases Generated")

    A_rand = np.log(np.random.uniform(0.1, 1.0, size = (3, 2)))
    B_rand = np.log(np.random.uniform(0.1, 1.0, size = (2, 2)))
    gen_custom_testcase("edge_seq_len_1", A_rand, B_rand, [[1]])
    gen_custom_testcase("edge_seq_len_0", A_rand, B_rand, [[]])
    gen_custom_testcase("edge_seq_len_0_and_1", A_rand, B_rand, [[], [1]])

    states, obs = 3, 3
    A_det = np.full((states + 1, states), LOG_ZERO)
    B_det = np.full((states, obs), LOG_ZERO)
    A_det[0, 0] = LOG_ONE
    A_det[1, 1] = LOG_ONE
    A_det[2, 2] = LOG_ONE
    A_det[3, 0] = LOG_ONE
    B_det[0, 0] = LOG_ONE
    B_det[1, 1] = LOG_ONE
    B_det[2, 2] = LOG_ONE
    seq_det = [1, 2, 3, 1, 2]
    gen_custom_testcase("edge_deterministic_path", A_det, B_det, [seq_det])

    seq_det_1 = [1, 2, 3]
    seq_det_2 = [1, 1, 2]
    gen_custom_testcase("edge_multi_sequence", A_det, B_det, [seq_det_1, seq_det_2])

    states, obs = 3, 2
    log_prob_A = np.log(1.0 / states)
    log_prob_B = np.log(1.0 / obs)
    A_uni = np.full((states + 1, states), log_prob_A)
    B_uni = np.full((states, obs), log_prob_B)
    seq_uni = [1, 2, 1, 1, 2, 1]
    gen_custom_testcase("edge_uniform_probs", A_uni, B_uni, [seq_uni])

    states, obs = 2, 2
    A_forbid = np.full((states + 1, states), LOG_ZERO)
    B_forbid = np.full((states, obs), LOG_ZERO)
    A_forbid[0, 0] = LOG_ONE
    A_forbid[1, 0] = np.log(0.5)
    A_forbid[1, 1] = np.log(0.5)
    A_forbid[2, 0] = LOG_ZERO
    A_forbid[2, 1] = LOG_ONE
    B_forbid[0, 0] = LOG_ONE
    B_forbid[1, 1] = LOG_ONE
    seq_forbid = [1, 2, 2, 1]
    gen_custom_testcase("edge_forbidden_transition", A_forbid, B_forbid, [seq_forbid])

    states, obs = 3, 2
    A_force = np.log(np.random.uniform(0.1, 1.0, size = (states + 1, states)))
    B_force = np.log(np.random.uniform(0.1, 1.0, size = (states, obs)))
    A_force[0, :] = [LOG_ZERO, LOG_ZERO, LOG_ONE]
    seq_force = [random.randint(1, obs) for _ in range(10)]
    gen_custom_testcase("edge_force_start_state", A_force, B_force, [seq_force])

    log("→ Probability Matrix Edge Cases Generated")

if __name__ == "__main__":
    main()
