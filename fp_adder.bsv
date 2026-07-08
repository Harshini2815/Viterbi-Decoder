package fp_adder;

import utils :: *;

// Extract components from floating point number
function Float32 unpackFloat(Bit#(32) f);
    Float32 parts;
    parts.sign = f[31];
    parts.exp = f[30:23];
    parts.mant = f[22:0];
    return parts;
endfunction

// Interface - Single cycle
interface FPAdder_IFC;
    method Action put_ops(Bit#(32) a, Bit#(32) b);
    method Bit#(32) get_result();
endinterface

(* synthesize *)
module mkFPAdder(FPAdder_IFC);

    Reg#(Bit#(32)) result_reg <- mkReg(0);
    
    method Action put_ops(Bit#(32) a, Bit#(32) b);
        Float32 fa = unpackFloat(a);
        Float32 fb = unpackFloat(b);
        Bit#(32) result = 0;
        
        // Handle special cases
        if(isNaN(fa) || isNaN(fb)) begin
            result = 32'h7FC00000;
        end
        else if(isInf(fa) && isInf(fb)) begin
            if(fa.sign != fb.sign) 
                result = 32'h7FC00000;
            else 
                result = a;
        end
        else if(isInf(fa)) begin
            result = a;
        end
        else if(isInf(fb)) begin
            result = b;
        end
        else if(isZero(fa)) begin
            result = b;
        end
        else if(isZero(fb)) begin
            result = a;
        end
        else begin

            // Normal addition path
            Bit#(24) mant_a = {1'b1, fa.mant};
            Bit#(24) mant_b = {1'b1, fb.mant};
            Bit#(8) exp_a = fa.exp;
            Bit#(8) exp_b = fb.exp;
            
            // Align exponents
            Bit#(8) aligned_exp;
            Bit#(24) aligned_mant_a;
            Bit#(24) aligned_mant_b;
            
            if(greaterThan(exp_a, exp_b)) begin
                Bit#(8) exp_diff = subBits(exp_a, exp_b);
                aligned_exp = exp_a;
                aligned_mant_a = mant_a;
                aligned_mant_b = (mant_b >> exp_diff);
            end
            else begin
                Bit#(8) exp_diff = subBits(exp_b, exp_a);
                aligned_exp = exp_b;
                aligned_mant_a = (mant_a >> exp_diff);
                aligned_mant_b = mant_b;
            end
            
            // Add or subtract mantissas
            Bit#(25) ext_mant_a = zeroExtend(aligned_mant_a);
            Bit#(25) ext_mant_b = zeroExtend(aligned_mant_b);
            Bit#(25) result_mant;
            Bit#(1) result_sign;
            
            if(fa.sign == fb.sign) begin
                result_mant = ext_mant_a + ext_mant_b;
                result_sign = fa.sign;
            end
            else begin
                if(greaterThan(ext_mant_a, ext_mant_b)) begin
                    result_mant = ext_mant_a - ext_mant_b;
                    result_sign = fa.sign;
                end
                else begin
                    result_mant = ext_mant_b - ext_mant_a;
                    result_sign = fb.sign;
                end
            end
            
            // Normalize
            if(result_mant == 0) begin
                result = 32'h00000000;
            end
            else if(result_mant[24] == 1) begin
                result_mant = (result_mant >> 1);
                aligned_exp = addBits(aligned_exp, 1);
                if(aligned_exp == 8'hFF) begin
                    result = {result_sign, 8'hFF, 23'h000000};
                end
                else begin
                    result = {result_sign, aligned_exp, result_mant[22:0]};
                end
            end
            else begin
                Bit#(8) shift_amount = countLeadingZeros(truncate(result_mant));
                if(greaterThan(shift_amount, aligned_exp)) begin
                    shift_amount = aligned_exp;
                end
                if(shift_amount > 0) begin
                    result_mant = (result_mant << shift_amount);
                    aligned_exp = subBits(aligned_exp, shift_amount);
                end
                if(aligned_exp == 0) begin
                    result = {result_sign, 8'h00, 23'h000000};
                end
                else begin
                    result = {result_sign, aligned_exp, result_mant[22:0]};
                end
            end
        end
        result_reg <= result;
    endmethod
    
    method Bit#(32) get_result();
        return result_reg;
    endmethod

endmodule

endpackage