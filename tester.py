import numpy as np
import struct
from pathlib import Path
import os

class ViterbiDecoder:
    """ Class for Viterbi Decoder """
    def __init__(self, N, M, transmission_probs, emission_probs, **kwargs):
        """
        N: Number of states
        M: Number of possible observations
        transmission_probs: The (N + 1) x N matrix (transition probabilities) from the A_xxxx.dat file
        emission_probs: The N x M matrix (emission probabilities) from B_xxxx.dat file
        """
        self.N = N
        self.M = M
        self.start_probs = transmission_probs[0] # Transition probabilities of states in the start: {P(state | start)}
        self.trans_probs = transmission_probs[1:, :] # Transition probabilities for the states {1, 2, ... N}
        self.emit_probs = emission_probs
        assert self.start_probs.shape == (self.N,)
        assert self.trans_probs.shape == (self.N, self.N)
        assert self.emit_probs.shape == (self.N, self.M)

    def __call__(self, seqs):
        """ Predicts the state sequence for the given set of observations """
        return self.predict(seqs)

    def predict(self, seqs):
        seq_paths, seq_probs = [], [] # To store the path and max probability for every seq in seqs

        for seq in seqs:
            T = len(seq) # Length of the sequence

            # Handle empty sequences explicitly
            if T == 0:
                seq_paths.append([])
                seq_probs.append(-1000.0) # log(0)
                continue

            # dp[i][j] represents the probability of the most likely path that ends in the state 'i' 
            # after observing the first 'j+1' observations (i.e., from 0 to j)
            dp = np.full((self.N, T), -1000.0, dtype = np.float32)

            # back[i][j] represents the index of the previous state (at t = j - 1) that gives
            # the max probability of reaching state 'i' (at t = j)
            back = np.full((self.N, T), -1, dtype = np.int32)

            # Initialization
            first_obs = seq[0] - 1
            if first_obs < 0 or first_obs >= self.M:
                dp[:, 0] = -1000.0
            else:
                dp[:, 0] = self.start_probs + self.emit_probs[:, first_obs]

            # Iterate over the time t = 1 to  t = T - 1 and calculates the log probability for each state 'j'
            for t in range(1, T):
                for j in range(self.N):
                    log_prob = dp[:, t - 1] + self.trans_probs[:, j]
                    best_prev_state = np.argmax(log_prob)
                    max_prob = log_prob[best_prev_state]

                    dp[j, t] = max_prob + self.emit_probs[j, seq[t] - 1]
                    back[j, t] = best_prev_state

            # Termination step
            last_state = np.argmax(dp[:, T - 1])
            max_prob = dp[last_state, T - 1]
            seq_probs.append(float(max_prob))

            # Finds the best state seq path
            best_path = [int(last_state + 1)]
            for t in range(T - 1, 0, -1):
                last_state = back[last_state, t]
                if last_state == -1:
                    # Fallback for unreachable path
                    last_state = 0
                best_path.append(int(last_state + 1))
            seq_paths.append(best_path[::-1])

        return seq_paths, seq_probs

## End of sequence markers
SEQUENCE_MARKER = "FFFFFFFF"
FILE_MARKER = "00000000"

# Utility functions
def read_Ndat(filepath):
    with open(filepath, 'r') as f:
        N = int(f.readline().strip(), 16)
        M = int(f.readline().strip(), 16)
    return N, M

def read_Adat(filepath, N):
    filename = Path(filepath).name
    A = []
    with open(filepath, 'r') as f:
        for line in f:
            A.append(struct.unpack('!f', bytes.fromhex(line.strip().zfill(8)))[0])
    if len(A) != ((N + 1) * N):
        raise ValueError(f"Number of entries in \033[33m{filename}\033[0m should be {N * (N + 1)}")
    A = np.array(A, dtype = np.float32).reshape((N + 1, N))
    return A

def read_Bdat(filepath, N, M):
    filename = Path(filepath).name
    B = []
    with open(filepath, 'r') as f:
        for line in f:
            B.append(struct.unpack('!f', bytes.fromhex(line.strip().zfill(8)))[0])
    if len(B) != N * M:
        raise ValueError(f"Number of entries in \033[33m{filename}\033[0m should be {N * M}")
    B = np.array(B, dtype = np.float32).reshape((N, M))
    return B

def read_input(filepath):
    seq, seqs = [], []
    with open(filepath, 'r') as f:
        for line in f:
            line = line.strip()
            if line.zfill(8) == FILE_MARKER:
                break
            if line.upper() == SEQUENCE_MARKER:
                seqs.append(seq)
                seq = []
                continue
            seq.append(int(line, 16))
    return seqs

def read_output(filepath, seq_lens):
    seq_idx, line_cnt = 0, 0
    seq_states = []
    prob = 0
    paths, probs = [], []
    with open(filepath, 'r') as f:
        for line in f:
            line = line.strip()
            if line.zfill(8) == FILE_MARKER:
                break
            if line.upper() == SEQUENCE_MARKER:
                paths.append(seq_states)
                probs.append(prob)
                seq_states = []
                seq_idx += 1
                line_cnt = 0
                prob = 0
                continue
            if line_cnt == seq_lens[seq_idx]:
                prob = struct.unpack('!f', bytes.fromhex(line.zfill(8)))[0]
            elif line_cnt < seq_lens[seq_idx]:
                seq_states.append(int(line, 16))
                line_cnt += 1
    return paths, probs

def extract_data(folder_path):
    data = {}
    for filename in os.listdir(folder_path):
        filepath = os.path.join(folder_path, filename)
        if filename.startswith("N") and filename.endswith(".dat"):
            data['N'], data['M'] = read_Ndat(filepath)
    for filename in os.listdir(folder_path):
        filepath = os.path.join(folder_path, filename)
        if filename.startswith("A") and filename.endswith(".dat"):
            data['transmission_probs'] = read_Adat(filepath, data['N'])
        if filename.startswith("B") and filename.endswith(".dat"):
            data['emission_probs'] = read_Bdat(filepath, data['N'], data['M'])
        if filename.startswith("input") and filename.endswith(".dat"):
            data['seqs'] = read_input(filepath)
    return data

def validate(data_folder):
    name = Path(data_folder).name
    data = extract_data(data_folder)
    num_seq = len(data['seqs'])
    seq_lens = [len(seq) for seq in data['seqs']]
    output_filepath = os.path.join(data_folder, f"output.dat")
    paths, probs = read_output(output_filepath, seq_lens)
    model = ViterbiDecoder(**data)
    model_paths, model_probs = model(data['seqs'])
    return model_paths == paths and np.allclose(model_probs, probs, rtol = 1e-05, atol = 1e-08)

def validate_test_cases(test_cases_folder = "test_cases"):
    check = True
    for folder in os.listdir(test_cases_folder):
        folder_path = os.path.join(test_cases_folder, folder)
        if not validate(folder_path):
            print(f"\033[33m{Path(folder_path).name}\033[0m: Failed!")
            check = False
    if check:
        print("All test cases passed verification!")
        return 1
    else:
        return 0

if __name__ == "__main__":
    validate_test_cases()
