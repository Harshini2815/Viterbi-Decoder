package final_model;

import fp_adder :: *;

typedef Bit#(32) Word;
typedef Bit#(10) Addr;

// State enums for the input at t = 0
typedef enum {
    IDLE,
    REQUEST_INPUT,
    READ_VALS,
    PROCESS,
    PREV_TRANSMIT,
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
    WAIT_SUM_RESULT,
    PREV_READ,
    CURR_TRANSMIT,
    BACK_TRASNMIT,
    PREV_CURR_SWITCH
} S1_State deriving (Bits, Eq, FShow);

// State enums for the termination step (includes finding the best path and maximum probability)
typedef enum {
    IDLE,
    FINAL_VITERBI,
    FIND_MAX,
    MAKE_PATH,
    INIT_STAGE,
    CURR_READ,
    PATH_READ,
    PATH_TRANSMIT,
    STATE_PTR_INCREMENT,
    UPDATE_PATH,
    ALL_DONE
} S2_State deriving (Bits, Eq, FShow);

// ==================== INTERFACE FOR THE DECODER MODULE ====================
interface Decoder_IFC;

    method Action configure(Bit#(5) n, Bit#(5) m);  // Load the N and M values (e.g., number of states and input symbols)
    method Addr getAReq();                          // Sends the Amat address request
    method Addr getBReq();                          // Sends the Bmat address request
    method Addr getInputReq();                      // Sends the input address request
    method Action putAResp(Word a);                 // Put the requested value into the A response
    method Action putBResp(Word b);                 // Put the requested value into the B response
    method Action putInputResp(Word inp);           // Put the requested value into the input response
    method Bool isAReqValid();                      // Check if the Amat address request is valid
    method Bool isBReqValid();                      // Check if the Bmat address request is valid
    method Bool isInputReqValid();                  // Check if the input address request is valid
    method Word getProb();                          // Sends the maximum probability for the best path
    method Bit#(6) getSeqLen();                     // Sends the input sequence length
    method S2_State getFinalState();                // Sends the final state of the decoder

    // ==== Prev Vector Interface ====
    method Bit#(5) getPrevReq();                    // Sends the previous vector address request
    method Bool isPrevTransmitValid();              // Check if a value wants to transmit to the previous vector
    method Word getPrevResp();                      // Sends the previous response to transmit or receive
    method Action setPrevTransmitStatus();          // Sets the transmission flag once transmission to previous vector succeeds
    method Bool isPrevReqValid();                   // Check if the previous address request is valid
    method Action putPrevResp(Word prev);           // Put the received value into the previous response

    // ==== Current Vector Interface ====
    method Bit#(5) getCurrReq();                    // Sends the current vector address request
    method Bool isCurrTransmitValid();              // Check if a value wants to transmit to the current vector
    method Word getCurrResp();                      // Sends the current response to transmit or receive
    method Action setCurrTransmitStatus();          // Sets the transmission flag once transmission to current vector succeeds
    method Bool isCurrReqValid();                   // Check if the current address request is valid
    method Action putCurrResp(Word curr);           // Put the received value into the current response

    // ==== Backtrace Buffer Interface ====
    method Bit#(11) getBackReq();                   // Sends the backtrace address request
    method Bool isBackTransmitValid();              // Check if a value is ready to transmit to the backtrace buffer
    method Bit#(5) getBackResp();                   // Sends the backtrace response (previous state index)
    method Action setBackTransmitStatus();          // Sets the transmission flag once data is sent to backtrace buffer
    method Bool isBackReqValid();                   // Check if the backtrace address request is valid

    // ==== Switch/Iteration Control ====
    method Bool isSwitchReq();                      // Indicates if the decoder requests a state switch between current/previous buffers
    method Action setSwicthStatus();                // Sets the flag acknowledging the switch request completion

    // ==== Path Reconstruction Interface ====
    method Bit#(6) getPathReq();                    // Sends the path address request (for traceback or output sequence)
    method Bool isPathTransmitValid();              // Check if a value is ready to transmit to the path memory
    method Bit#(5) getPathResp();                   // Sends the path response (decoded state/symbol)
    method Action setPathTransmitStatus();          // Sets the flag once transmission to the path memory succeeds
    method Bool isPathReqValid();                   // Check if the path address request is valid
    method Action putPathResp(Bit#(5) path);        // Put the received path value into the response buffer

    // ==== Path Update Control ====
    method Bool updatePath();                       // Indicates whether the path update operation should occur
    method Action setUpdateStatus();                // Sets the status flag confirming the path vector update completion

endinterface

// ==================== VITERBI DECODER MODULE ====================
(* synthesize *)
module mkViterbiDecoder(Decoder_IFC);

    // Adder instantiation
    FPAdder_IFC adder <- mkFPAdder();

    // Configuration
    Reg#(Bit#(5)) regN <- mkReg(0);
    Reg#(Bit#(5)) regM <- mkReg(0);
    Reg#(Bool) configured <- mkReg(False);

    // FSM States
    Reg#(S0_State) s0_state <- mkReg(IDLE);
    Reg#(S1_State) s1_state <- mkReg(REQUEST_INPUT);
    Reg#(S2_State) s2_state <- mkReg(FIND_MAX);

    // Memory Request Addresses
    Reg#(Addr) aReq <- mkReg(0);
    Reg#(Addr) bReq <- mkReg(0);
    Reg#(Addr) inputReq <- mkReg(0);

    // Memory Responses
    Reg#(Word) aResp <- mkReg(0);
    Reg#(Word) bResp <- mkReg(0);
    Reg#(Word) inputResp <- mkReg(0);

    // Request/Response Flags
    Reg#(Bool) aReqValid <- mkReg(False);
    Reg#(Bool) bReqValid <- mkReg(False);
    Reg#(Bool) inputReqValid <- mkReg(False);
    Reg#(Bool) aRespReady <- mkReg(False);
    Reg#(Bool) bRespReady <- mkReg(False);
    Reg#(Bool) inputRespReady <- mkReg(False);

    // Loop Counters
    Reg#(Bit#(5)) statePtr <- mkReg(0);
    Reg#(Bit#(5)) stateSubPtr <- mkReg(0);
    Reg#(Addr) inputPtr <- mkReg(0);
    Reg#(Addr) inputStart <- mkReg(0);
    Reg#(Addr) backPtr <- mkReg(0);

    // Max Tracking
    Reg#(Word) maxProb <- mkReg(32'hFFFFFFFF);
    Reg#(Bit#(5)) maxProbState <- mkReg(0);
    Reg#(Word) backTrackMax <- mkReg(32'hFFFFFFFF);

    // Stage Done Flags
    Reg#(Bool) t0_done <- mkReg(False);
    Reg#(Bool) t1_done <- mkReg(False);

    // Previous State
    Reg#(Bit#(5)) prevReq <- mkReg(0);
    Reg#(Word) prevResp <- mkReg(0);
    Reg#(Bool) prevReqValid <- mkReg(False);
    Reg#(Bool) prevTransmit <- mkReg(False);
    Reg#(Bool) prevTransmitted <- mkReg(False);
    Reg#(Bool) prevRespReady <- mkReg(False);

    // Current State
    Reg#(Bit#(5)) currReq <- mkReg(0);
    Reg#(Word) currResp <- mkReg(0);
    Reg#(Bool) currReqValid <- mkReg(False);
    Reg#(Bool) currTransmit <- mkReg(False);
    Reg#(Bool) currTransmitted <- mkReg(False);
    Reg#(Bool) currRespReady <- mkReg(False);

    // Backtracking
    Reg#(Bit#(11)) backReq <- mkReg(0);
    Reg#(Bit#(5)) backResp <- mkReg(0);
    Reg#(Bool) backReqValid <- mkReg(False);
    Reg#(Bool) backTransmit <- mkReg(False);
    Reg#(Bool) backTransmitted <- mkReg(False);

    // Switching and Path Tracking
    Reg#(Bool) switchReq <- mkReg(False);
    Reg#(Bool) switchedPrevCurr <- mkReg(False);
    Reg#(Bit#(6)) pathReq <- mkReg(0);
    Reg#(Bit#(5)) pathResp <- mkReg(0);
    Reg#(Bool) pathReqValid <- mkReg(False);
    Reg#(Bool) pathRespReady <- mkReg(False);
    Reg#(Bool) pathTransmit <- mkReg(False);
    Reg#(Bool) pathTransmitted <- mkReg(False);
    Reg#(Bool) updatedPath <- mkReg(False);

    // ========= Rules =========

    // Initialization Phase
    rule s0_idle(s0_state == IDLE && !t0_done && configured);
        if(!inputReqValid && !inputRespReady) begin
            inputReqValid <= True;
            inputReq <= inputPtr;
        end
        else if(inputRespReady) begin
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
        prevReq <= statePtr;
        prevResp <= res;
        s0_state <= PREV_TRANSMIT;
    endrule

    rule s0_prev_transmit(s0_state == PREV_TRANSMIT && !t0_done && configured);
        if(!prevTransmit && !prevTransmitted) begin
            prevTransmit <= True;
        end
        else if(prevTransmitted) begin
            prevTransmitted <= False;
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
        prevReq <= stateSubPtr;
        s1_state <= PREV_READ;
    endrule

    rule s1_prev_read(s1_state == PREV_READ && t0_done && !t1_done);
        if(!prevReqValid && !prevRespReady) begin
            prevReqValid <= True;
        end
        else if(prevRespReady) begin
            prevRespReady <= False;
            adder.put_ops(prevResp, aResp);
            s1_state <= WAIT_MAX_RESULT;
        end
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
        currReq <= statePtr;
        currResp <= res;
        s1_state <= CURR_TRANSMIT;
    endrule

    rule s1_curr_transmit(s1_state == CURR_TRANSMIT && t0_done && !t1_done);
        if(!currTransmit && !currTransmitted) begin
            currTransmit <= True;
        end
        else if(currTransmitted) begin
            currTransmitted <= False;
            backReq <= zeroExtend(inputPtr - inputStart) * zeroExtend(regN) + zeroExtend(statePtr);
            backResp <= maxProbState + 1;
            s1_state <= BACK_TRASNMIT;
        end
    endrule

    rule s1_back_transmit(s1_state == BACK_TRASNMIT && t0_done &&!t1_done);
        if(!backTransmit && !backTransmitted) begin
            backTransmit <= True;
        end
        else if(backTransmitted) begin
            backTransmitted <= False;
            maxProb <= 32'hFFFFFFFF;
            maxProbState <= 0;
            s1_state <= FINAL_PROCESS;
        end
    endrule

    rule s1_final_process(s1_state == FINAL_PROCESS && t0_done && !t1_done);
        if(statePtr < regN - 1) begin
            statePtr <= statePtr + 1;
            s1_state <= READ_BMAT;
        end
        else begin
            s1_state <= PREV_CURR_SWITCH;
        end
    endrule

    rule s1_prev_curr_swicth(s1_state == PREV_CURR_SWITCH && t0_done && !t1_done);
        if(!switchReq && !switchedPrevCurr) begin
            switchReq <= True;
        end
        else if(switchedPrevCurr) begin
            switchedPrevCurr <= False;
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
            currReq <= statePtr;
            s2_state <= CURR_READ;
        end
        else begin
            backPtr <= inputPtr - inputStart - 1;
            s2_state <= MAKE_PATH;
        end
    endrule

    rule s2_curr_read(s2_state == CURR_READ && t1_done && t0_done);
        if(!currReqValid && !currRespReady) begin
            currReqValid <= True;
        end
        else if(currRespReady) begin
            currRespReady <= False;
            if(currResp < backTrackMax) begin
                backTrackMax <= currResp;
                pathReq <= truncate(inputPtr - inputStart);
                pathResp <= statePtr + 1;
                s2_state <= PATH_TRANSMIT;
            end
            else begin
                s2_state <= STATE_PTR_INCREMENT;
            end
        end
    endrule

    rule s2_path_transmit(s2_state == PATH_TRANSMIT && t1_done && t0_done);
        if(!pathTransmit && !pathTransmitted) begin
            pathTransmit <= True;
        end
        else if(pathTransmitted) begin
            pathTransmitted <= False;
            s2_state <= STATE_PTR_INCREMENT;
        end
    endrule

    rule s2_state_ptr_increment(s2_state == STATE_PTR_INCREMENT && t1_done && t0_done);
        statePtr <= statePtr + 1;
        s2_state <= FIND_MAX;
    endrule

    rule s2_make_path(s2_state == MAKE_PATH && t1_done && t0_done);
        if(backPtr > 0) begin
            pathReq <= truncate(backPtr) + 1;
            s2_state <= PATH_READ;
        end
        else begin
            s2_state <= INIT_STAGE;
        end
    endrule

    rule s2_path_read(s2_state == PATH_READ && t1_done && t0_done);
        if(!pathReqValid && !pathRespReady) begin
            pathReqValid <= True;
        end
        else if(pathRespReady) begin
            pathRespReady <= False;
            backReq <= zeroExtend(backPtr) * zeroExtend(regN) + zeroExtend(pathResp - 1);
            pathReq <= truncate(backPtr);
            s2_state <= UPDATE_PATH;
        end
    endrule

    rule s2_update_path(s2_state == UPDATE_PATH && t1_done && t0_done);
        if(!backReqValid && !pathReqValid && !updatedPath) begin
            backReqValid <= True;
            pathReqValid <= True;
        end
        else if(updatedPath) begin
            updatedPath <= False;
            backPtr <= backPtr - 1;
            s2_state <= MAKE_PATH;
        end
    endrule

    rule s2_init_stage(s2_state == INIT_STAGE && t1_done && t0_done);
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

    method Word getProb();
        return backTrackMax;
    endmethod

    method Bit#(6) getSeqLen();
        return truncate(inputPtr - inputStart + 1);
    endmethod

    method S2_State getFinalState();
        return s2_state;
    endmethod

    method Bit#(5) getPrevReq();
        return prevReq;
    endmethod

    method Bool isPrevTransmitValid();
        return prevTransmit;
    endmethod

    method Word getPrevResp();
        return prevResp;
    endmethod

    method Action setPrevTransmitStatus();
        prevTransmitted <= True;
        prevTransmit <= False;
    endmethod

    method Bool isPrevReqValid();
        return prevReqValid;
    endmethod

    method Action putPrevResp(Word prev);
        prevResp <= prev;
        prevRespReady <= True;
        prevReqValid <= False;
    endmethod

    method Bit#(5) getCurrReq();
        return currReq;
    endmethod

    method Bool isCurrTransmitValid();
        return currTransmit;
    endmethod

    method Word getCurrResp();
        return currResp;
    endmethod

    method Action setCurrTransmitStatus();
        currTransmitted <= True;
        currTransmit <= False;
    endmethod

    method Bit#(11) getBackReq();
        return backReq;
    endmethod

    method Bool isBackTransmitValid();
        return backTransmit;
    endmethod

    method Bit#(5) getBackResp();
        return backResp;
    endmethod

    method Action setBackTransmitStatus();
        backTransmitted <= True;
        backTransmit <= False;
    endmethod

    method Bool isSwitchReq();
        return switchReq;
    endmethod

    method Action setSwicthStatus();
        switchedPrevCurr <= True;
        switchReq <= False;
    endmethod

    method Bool isCurrReqValid();
        return currReqValid;
    endmethod

    method Action putCurrResp(Word curr);
        currResp <= curr;
        currReqValid <= False;
        currRespReady <= True;
    endmethod

    method Bit#(6) getPathReq();
        return pathReq;
    endmethod

    method Bool isPathTransmitValid();
        return pathTransmit;
    endmethod

    method Bit#(5) getPathResp();
        return pathResp;
    endmethod

    method Action setPathTransmitStatus();
        pathTransmitted <= True;
        pathTransmit <= False;
    endmethod

    method Bool isBackReqValid();
        return backReqValid;
    endmethod

    method Bool isPathReqValid();
        return pathReqValid;
    endmethod

    method Action putPathResp(Bit#(5) path);
        pathResp <= path;
        pathRespReady <= True;
        pathReqValid <= False;
    endmethod

    method Bool updatePath();
        return s2_state == UPDATE_PATH;
    endmethod

    method Action setUpdateStatus();
        updatedPath <= True;
        backReqValid <= False;
        pathReqValid <= False;
    endmethod

endmodule

endpackage