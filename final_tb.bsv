import final_model :: *;
import RegFile :: *;
import Vector :: *;

(* synthesize *)
module mkTestBench();

    // Decoder instance
    Decoder_IFC decoder <- mkViterbiDecoder();

    // File paths
    String nFile = "./temp_dir/N.dat";
    String aFile = "./temp_dir/A.dat";
    String bFile = "./temp_dir/B.dat";
    String inFile = "./temp_dir/input.dat";
    String outFilePath = "./temp_dir/output.dat";

    // Memory files
    RegFile#(Bit#(1), Bit#(5)) nMem <- mkRegFileLoad(nFile, 0, 1);
    RegFile#(Bit#(10), Bit#(32)) inMem <- mkRegFileLoad(inFile, 0, 1023);
    RegFile#(Bit#(10), Bit#(32)) aMem <- mkRegFileLoad(aFile, 0, 1023);
    RegFile#(Bit#(10), Bit#(32)) bMem <- mkRegFileLoad(bFile, 0, 1023);

    // Memory request addresses
    Reg#(Addr) tb_AReq <- mkReg(0);
    Reg#(Addr) tb_BReq <- mkReg(0);
    Reg#(Addr) tb_InputReq <- mkReg(0);
    Reg#(Bit#(5)) tb_PrevReq <- mkReg(0);
    Reg#(Bit#(5)) tb_CurrReq <- mkReg(0);
    Reg#(Bit#(6)) tb_PathReq <- mkReg(0);

    // Request valid flags
    Reg#(Bool) tb_AReqValid <- mkReg(False);
    Reg#(Bool) tb_BReqValid <- mkReg(False);
    Reg#(Bool) tb_InputReqValid <- mkReg(False);
    Reg#(Bool) tb_PrevReqValid <- mkReg(False);
    Reg#(Bool) tb_CurrReqValid <- mkReg(False);
    Reg#(Bool) tb_PathReqValid <- mkReg(False);

    // Transmission flags
    Reg#(Bool) tb_PrevTransmit <- mkReg(False);
    Reg#(Bool) tb_CurrTransmit <- mkReg(False);
    Reg#(Bool) tb_BackTransmit <- mkReg(False);
    Reg#(Bool) tb_PathTransmit <- mkReg(False);

    // Control signals
    Reg#(Bool) tb_SwicthReq <- mkReg(False);
    Reg#(Bool) tb_PathUpdate <- mkReg(False);

    // State tracking
    Reg#(Bool) loaded <- mkReg(False);
    Reg#(Bool) started <- mkReg(False);

    // Output file
    Reg#(Bool) fileOpened <- mkReg(False);
    Reg#(File) outFile <- mkReg(InvalidFile);
    Reg#(Bool) writeDone <- mkReg(False);

    // State vectors
    Vector#(32, Reg#(Word)) prevVec <- replicateM(mkReg(0));
    Vector#(32, Reg#(Word)) currVec <- replicateM(mkReg(0));
    Vector#(64, Reg#(Bit#(5))) pathVec <- replicateM(mkReg(0));
    Vector#(2048, Reg#(Bit#(5))) backVec <- replicateM(mkReg(0));

    // Cycle counter
    Reg#(Bit#(32)) cycleCount <- mkReg(0);
    rule count_cycles;
        cycleCount <= cycleCount + 1;
    endrule

    // Number of sequences
    Reg#(Bit#(32)) numSeq <- mkReg(0);

    // Open output file
    rule open_file(!fileOpened);
        File f <- $fopen(outFilePath, "w");
        fileOpened <= True;
        outFile <= f;
    endrule

    rule load_NM(!loaded && fileOpened);
        decoder.configure(nMem.sub(0), nMem.sub(1));
        loaded <= True;
        started <= True;
    endrule

    rule receive_input_req(decoder.isInputReqValid() && !tb_InputReqValid && loaded);
        let addr = decoder.getInputReq();
        tb_InputReq <= addr;
        tb_InputReqValid <= True;
    endrule

    rule send_input_response(tb_InputReqValid);
        tb_InputReqValid <= False;
        decoder.putInputResp(inMem.sub(tb_InputReq));
    endrule

    rule receive_Amat_req(decoder.isAReqValid() && !tb_AReqValid && loaded);
        let a_addr = decoder.getAReq();
        tb_AReq <= a_addr;
        tb_AReqValid <= True;
    endrule

    rule send_a_val(tb_AReqValid);
        tb_AReqValid <= False;
        decoder.putAResp(aMem.sub(tb_AReq));
    endrule

    rule receive_Bmat_req(decoder.isBReqValid() && !tb_BReqValid && loaded);
        let b_addr = decoder.getBReq();
        tb_BReq <= b_addr;
        tb_BReqValid <= True;
    endrule

    rule send_b_val(tb_BReqValid);
        tb_BReqValid <= False;
        decoder.putBResp(bMem.sub(tb_BReq));
    endrule

    rule receive_prev_transmit_req(decoder.isPrevTransmitValid() && !tb_PrevTransmit && loaded);
        let prev_addr = decoder.getPrevReq();
        let prev_data = decoder.getPrevResp();
        prevVec[prev_addr] <= prev_data;
        tb_PrevTransmit <= True;
    endrule

    rule send_prev_transmit_status(tb_PrevTransmit);
        tb_PrevTransmit <= False;
        decoder.setPrevTransmitStatus();
    endrule

    rule receive_prev_req(decoder.isPrevReqValid() && !tb_PrevReqValid && loaded);
        let prev_addr = decoder.getPrevReq();
        tb_PrevReq <= prev_addr;
        tb_PrevReqValid <= True;
    endrule

    rule send_prev_resp(tb_PrevReqValid);
        tb_PrevReqValid <= False;
        decoder.putPrevResp(prevVec[tb_PrevReq]);
    endrule

    rule receive_curr_transmit_req(decoder.isCurrTransmitValid() && !tb_CurrTransmit && loaded);
        let curr_addr = decoder.getCurrReq();
        let curr_data = decoder.getCurrResp();
        currVec[curr_addr] <= curr_data;
        tb_CurrTransmit <= True;
    endrule

    rule send_curr_transmit_status(tb_CurrTransmit);
        decoder.setCurrTransmitStatus();
        tb_CurrTransmit <= False;
    endrule

    rule receive_curr_req(decoder.isCurrReqValid() && !tb_CurrReqValid && loaded);
        let curr_addr = decoder.getCurrReq();
        tb_CurrReq <= curr_addr;
        tb_CurrReqValid <= True;
    endrule

    rule send_curr_resp(tb_CurrReqValid);
        tb_CurrReqValid <= False;
        decoder.putCurrResp(currVec[tb_CurrReq]);
    endrule

    rule receive_swicth_req(decoder.isSwitchReq() && !tb_SwicthReq && loaded);
        for(Integer i = 0; fromInteger(i) < 32; i = i + 1) begin
            prevVec[i] <= currVec[i];
        end
        tb_SwicthReq <= True;
    endrule

    rule send_swicth_status(tb_SwicthReq);
        decoder.setSwicthStatus();
        tb_SwicthReq <= False;
    endrule

    rule receive_back_transmit_req(decoder.isBackTransmitValid() && !tb_BackTransmit && loaded);
        let back_addr = decoder.getBackReq();
        let back_data = decoder.getBackResp();
        backVec[back_addr] <= back_data;
        tb_BackTransmit <= True;
    endrule

    rule send_back_transmit_status(tb_BackTransmit);
        decoder.setBackTransmitStatus();
        tb_BackTransmit <= False;
    endrule

    rule receive_path_transmit_req(decoder.isPathTransmitValid() && !tb_PathTransmit && loaded);
        let path_addr = decoder.getPathReq();
        let path_data = decoder.getPathResp();
        pathVec[path_addr] <= path_data;
        tb_PathTransmit <= True;
    endrule

    rule send_path_transmit_status(tb_PathTransmit);
        decoder.setPathTransmitStatus();
        tb_PathTransmit <= False;
    endrule

    rule receive_path_req(decoder.isPathReqValid() && !tb_PathReqValid && loaded);
        let path_addr = decoder.getPathReq();
        tb_PathReq <= path_addr;
        tb_PathReqValid <= True;
    endrule

    rule send_path_resp(tb_PathReqValid);
        tb_PathReqValid <= False;
        decoder.putPathResp(pathVec[tb_PathReq]);
    endrule

    rule update_path(decoder.updatePath() && decoder.isBackReqValid() && decoder.isPathReqValid() && !tb_PathUpdate && loaded);
        let back_addr = decoder.getBackReq();
        let path_addr = decoder.getPathReq();
        pathVec[path_addr] <= backVec[back_addr];
        tb_PathUpdate <= True;
    endrule

    rule send_update_status(tb_PathUpdate);
        tb_PathUpdate <= False;
        decoder.setUpdateStatus();
    endrule

    rule write_final_result;
        let final_state = decoder.getFinalState();
        if(final_state == MAKE_PATH && writeDone) begin
            writeDone <= False;
        end
        else if(final_state == INIT_STAGE && !writeDone) begin
            for(Integer i = 0; i < 64; i = i + 1) begin
                pathVec[i] <= 0; 
            end
            let max_prob = decoder.getProb();
            let length = decoder.getSeqLen();
            for(Integer i = 1; fromInteger(i) < length; i = i + 1) begin
                Bit#(32) st = zeroExtend(pathVec[fromInteger(i)]);
                $fwrite(outFile, "%h\n", st);
            end
            $fwrite(outFile, "%h\n", max_prob);
            $fwrite(outFile, "ffffffff\n");
            numSeq <= numSeq + 1;
            writeDone <= True;
        end
        else if(final_state == ALL_DONE) begin
            $fwrite(outFile, "00000000\n");
            $fclose(outFile);
            $display("Number of Cycles: %0d", cycleCount);
            $display("Number of Sequences: %0d", numSeq);
            $finish;
        end
    endrule

endmodule