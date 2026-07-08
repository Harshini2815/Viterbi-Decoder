package base_model;

import Vector :: *;
import fp_adder :: *;

typedef Bit#(32) Word;
typedef Bit#(10) Addr;

// State enums for the input at t = 0
typedef enum {
    IDLE,
    REQUEST_INPUT,
    READ_VALS,
    PROCESS,
    WAIT_INIT_RESULT 
} S0_State deriving (Bits, Eq, FShow);

// State enums for the input from t = 1 to T (end of the sequence)
typedef enum {
    IDLE,
    MAIN_LOOP,
    READ_AMAT,
    READ_BMAT,
    REQUEST_INPUT,
    MAX_PROB,
    SUM_PROB_BMAT,
    FINAL_PROCESS,
    PRINT,
    WAIT_MAX_RESULT,
    WAIT_SUM_RESULT
} S1_State deriving (Bits, Eq, FShow);

// State enums for the termination step (includes finding the best path and maximum probability)
typedef enum {
    IDLE,
    FINAL_VITERBI,
    FIND_MAX,
    MAKE_PATH,
    INIT_STAGE,
    ALL_DONE
} S2_State deriving (Bits, Eq, FShow);

// ==================== INTERFACE FOR THE DECODER MODULE ====================
interface Decoder_IFC;

    // Configuration
    method Action configure(Bit#(5) n, Bit#(5) m);           // Load the N and M values

    // Memory Requests
    method Addr getAReq();                                   // Send the A matrix address request
    method Addr getBReq();                                   // Send the B matrix address request
    method Addr getInputReq();                               // Send the input address request

    // Memory Responses
    method Action putAResp(Word a);                          // Provide the requested A value
    method Action putBResp(Word b);                          // Provide the requested B value
    method Action putInputResp(Word inp);                    // Provide the requested input value

    // Validity Checks
    method Bool isAReqValid();                               // Check if the A matrix request is valid
    method Bool isBReqValid();                               // Check if the B matrix request is valid
    method Bool isInputReqValid();                           // Check if the input request is valid

    // Outputs
    method Vector#(64, Reg#(Bit#(5))) getPath();             // Send the best possible path of states
    method Word getProb();                                   // Send the maximum probability for the best path
    method Bit#(6) getSeqLen();                              // Send the input sequence length

    // Decoder Status
    method S2_State getFinalState();                         // Send the final state of the decoder

endinterface

// ==================== VITERBI DECODER MODULE ====================
(* synthesize *)
module mkViterbiDecoder(Decoder_IFC);

    // Adder instantiation
    FPAdder_IFC adder <- mkFPAdder();

    // Configuration registers
    Reg#(Bit#(5)) regN <- mkReg(0);
    Reg#(Bit#(5)) regM <- mkReg(0);
    Reg#(Bool) configured <- mkReg(False);

    // State machines
    Reg#(S0_State) s0_state <- mkReg(IDLE);
    Reg#(S1_State) s1_state <- mkReg(REQUEST_INPUT);
    Reg#(S2_State) s2_state <- mkReg(FIND_MAX);

    // Memory request addresses
    Reg#(Addr) aReq <- mkReg(0);
    Reg#(Addr) bReq <- mkReg(0);
    Reg#(Addr) inputReq <- mkReg(0);

    // Memory response registers
    Reg#(Word) aResp <- mkReg(0);
    Reg#(Word) bResp <- mkReg(0);
    Reg#(Word) inputResp <- mkReg(0); 

    // Request/Response flags
    Reg#(Bool) aReqValid <- mkReg(False);
    Reg#(Bool) bReqValid <- mkReg(False);
    Reg#(Bool) inputReqValid <- mkReg(False);
    Reg#(Bool) aRespReady <- mkReg(False);
    Reg#(Bool) bRespReady <- mkReg(False);
    Reg#(Bool) inputRespReady <- mkReg(False);

    // Loop counters
    Reg#(Bit#(5)) statePtr <- mkReg(0);
    Reg#(Bit#(5)) stateSubPtr <- mkReg(0);
    Reg#(Addr) inputPtr <- mkReg(0);
    Reg#(Addr) inputStart <- mkReg(0);
    Reg#(Addr) backPtr <- mkReg(0);
    
    // Max tracking
    Reg#(Word) maxProb <- mkReg(32'hFFFFFFFF);
    Reg#(Bit#(5)) maxProbState <- mkReg(0);
    Reg#(Word) backTrackMax <- mkReg(32'hFFFFFFFF);

    // Stage done flags
    Reg#(Bool) t0_done <- mkReg(False);
    Reg#(Bool) t1_done <- mkReg(False);

    // State vectors
    Vector#(32, Reg#(Word)) prevVec <- replicateM(mkReg(0));
    Vector#(32, Reg#(Word)) currVec <- replicateM(mkReg(0));
    Vector#(64, Reg#(Bit#(5))) pathVec <- replicateM(mkReg(0)); 
    Vector#(2048, Reg#(Bit#(5))) backVec <- replicateM(mkReg(0));

    // ========= Rules =========

    // Initialization Phase
    rule s0_idle(s0_state == IDLE && !t0_done && configured);
        if(!inputReqValid && !inputRespReady) begin
            inputReqValid <= True;
            inputReq <= inputPtr;
        end
        if(inputRespReady) begin
            s0_state <= READ_VALS;
            inputRespReady <= False;
        end
    endrule

    rule s0_read_vals(s0_state == READ_VALS && !t0_done && configured);
        if(inputResp == 0 && inputPtr != 0) begin
            t0_done <= True;
            t1_done <= True;
            s2_state <= ALL_DONE;
        end
        else if(!aRespReady && !aReqValid && !bRespReady && !bReqValid) begin
            aReqValid <= True;
            bReqValid <= True;
            aReq <= zeroExtend(statePtr);
            bReq <= zeroExtend(statePtr) * zeroExtend(regM) + truncate(inputResp - 1);
        end
        else if(aRespReady && bRespReady) begin
            s0_state <= PROCESS;
            aRespReady <= False;
            bRespReady <= False;
        end
    endrule

    rule s0_process(s0_state == PROCESS && !t0_done && configured);
        adder.put_ops(aResp, bResp); 
        s0_state <= WAIT_INIT_RESULT;
    endrule

    rule s0_wait_init_result(s0_state == WAIT_INIT_RESULT && !t0_done && configured);
        let res = adder.get_result();
        prevVec[statePtr] <= res;
        if(statePtr < regN - 1) begin
            statePtr <= statePtr + 1;
            s0_state <= READ_VALS;
        end
        else begin
            statePtr <= 0;
            t0_done <= True;
            inputPtr <= inputPtr + 1;
            s1_state <= REQUEST_INPUT; 
            t1_done <= False;
        end
    endrule

    // Main Viterbi Loop
    rule s1_request_input (s1_state == REQUEST_INPUT && t0_done && !t1_done);
        if(!inputReqValid && !inputRespReady) begin
            inputReqValid <= True;
            inputReq <= inputPtr;
        end
        else if(inputRespReady) begin
            s1_state <= READ_BMAT;
            inputRespReady <= False;
        end
    endrule

    rule s1_read_bmat(s1_state == READ_BMAT && t0_done && !t1_done);
        if(inputResp == 32'hFFFFFFFF) begin
            s1_state <= PRINT;
        end
        else begin
            if(!bReqValid && !bRespReady) begin
                bReqValid <= True;
                Bit#(32) temp = inputResp - 1;
                bReq <= zeroExtend(statePtr) * zeroExtend(regM) + truncate(temp);
            end
            else if(bRespReady) begin
                s1_state <= READ_AMAT;
                bRespReady <= False;
            end
        end
    endrule

    rule s1_read_amat(s1_state == READ_AMAT && t0_done && !t1_done);
        if(!aReqValid && !aRespReady) begin
            aReqValid <= True;
            aReq <= zeroExtend(stateSubPtr + 1) * zeroExtend(regN) + zeroExtend(statePtr);
        end
        else if(aRespReady) begin
            s1_state <= MAX_PROB;
            aRespReady <= False;
        end
    endrule

    rule s1_max_prob(s1_state == MAX_PROB && t0_done && !t1_done);
        adder.put_ops(prevVec[stateSubPtr], aResp); 
        s1_state <= WAIT_MAX_RESULT;
    endrule

    rule s1_wait_max_result(s1_state == WAIT_MAX_RESULT && t0_done && !t1_done);
        let res = adder.get_result();
        if(res < maxProb && stateSubPtr < regN) begin
            maxProb <= res;
            maxProbState <= stateSubPtr;
        end
        if(stateSubPtr < regN - 1) begin
            stateSubPtr <= stateSubPtr + 1;
            s1_state <= READ_AMAT;
        end
        else begin
            s1_state <= SUM_PROB_BMAT;
        end
    endrule

    rule s1_sum_prob_bmat(s1_state == SUM_PROB_BMAT && t0_done && !t1_done);
        stateSubPtr <= 0;
        adder.put_ops(maxProb, bResp); 
        s1_state <= WAIT_SUM_RESULT;
    endrule

    rule s1_wait_sum_result(s1_state == WAIT_SUM_RESULT && t0_done && !t1_done);
        let res = adder.get_result();
        currVec[statePtr] <= res;
        Bit#(11) bt_index = zeroExtend(inputPtr - inputStart) * zeroExtend(regN) + zeroExtend(statePtr);
        backVec[bt_index] <= maxProbState + 1;
        maxProb <= 32'hFFFFFFFF;
        maxProbState <= 0;
        s1_state <= FINAL_PROCESS;
    endrule

    rule s1_final_process(s1_state == FINAL_PROCESS && t0_done && !t1_done);
        if(statePtr < regN - 1) begin
            statePtr <= statePtr + 1;
            s1_state <= READ_BMAT;
        end
        else begin
            for(Integer i = 0; fromInteger(i) < 32; i = i + 1) begin
                prevVec[i] <= currVec[i];
            end
            statePtr <= 0;
            inputPtr <= inputPtr + 1;
            s1_state <= REQUEST_INPUT;
        end
    endrule

    rule s1_print(s1_state == PRINT && t0_done && !t1_done);
        t1_done <= True;
        statePtr <= 0;
        s2_state <= FIND_MAX; 
    endrule

    // Backtracking Phase
    rule s2_find_max(s2_state == FIND_MAX && t1_done && t0_done);
        if(statePtr < regN - 1) begin
            let curr = currVec[statePtr];
            if(curr < backTrackMax) begin
                backTrackMax <= curr;
                pathVec[inputPtr - inputStart] <= statePtr + 1;
            end
            statePtr <= statePtr + 1;
        end
        else begin
            backPtr <= inputPtr - inputStart - 1;
            s2_state <= MAKE_PATH;
        end
    endrule

    rule s2_make_path(s2_state == MAKE_PATH && t1_done && t0_done);
        if(backPtr > 0) begin
            let bt_index = (backPtr) * zeroExtend(regN) + zeroExtend(pathVec[backPtr + 1] - 1);
            pathVec[backPtr] <= backVec[bt_index];
            backPtr <= backPtr - 1;
        end
        else begin
            s2_state <= INIT_STAGE;
        end
    endrule

    rule s2_init_stage(s2_state == INIT_STAGE && t1_done && t0_done);
        for(Integer i = 0; i < 64; i = i + 1) begin
            pathVec[i] <= 0; 
        end
        statePtr <= 0;
        stateSubPtr <= 0;
        inputPtr <= inputPtr + 1;
        inputStart <= inputPtr + 1;
        maxProb <= 32'hFFFFFFFF;
        backTrackMax <= 32'hFFFFFFFF;
        maxProbState <= 0;
        t0_done <= False;
        t1_done <= False;
        s1_state <= REQUEST_INPUT; 
        s0_state <= IDLE; 
    endrule

    // ========= Methods =========
    method Action configure(Bit#(5) n, Bit#(5) m);
        regN <= n;
        regM <= m;
        configured <= True;
    endmethod

    method Addr getAReq();
        return aReq;
    endmethod

    method Addr getBReq();
        return bReq;
    endmethod

    method Addr getInputReq();
        return inputReq;
    endmethod

    method Action putAResp(Word a);
        aResp <= a;
        aRespReady <= True;
        aReqValid <= False;
    endmethod

    method Action putBResp(Word b);
        bResp <= b;
        bRespReady <= True;
        bReqValid <= False;
    endmethod

    method Action putInputResp(Word inp); 
        inputResp <= inp;
        inputRespReady <= True;
        inputReqValid <= False;
    endmethod

    method Bool isAReqValid();
        return aReqValid;
    endmethod

    method Bool isBReqValid();
        return bReqValid;
    endmethod

    method Bool isInputReqValid();
        return inputReqValid;
    endmethod

    method Vector#(64, Reg#(Bit#(5))) getPath();
        return pathVec;
    endmethod

    method Word getProb();
        return backTrackMax;
    endmethod

    method Bit#(6) getSeqLen();
        return truncate(inputPtr - inputStart + 1);
    endmethod

    method S2_State getFinalState();
        return s2_state;
    endmethod

endmodule

endpackage