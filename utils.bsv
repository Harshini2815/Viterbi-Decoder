package utils;

// Defining a structure for floating point numbers
typedef struct {
    Bit#(1) sign;
    Bit#(8) exp;
    Bit#(23) mant;
} Float32 deriving (Bits, Eq);

// Pack components to floating point number
function Bit#(32) packFloat(Float32 parts);
    return {parts.sign, parts.exp, parts.mant};
endfunction

// Check for special values
function Bool isZero(Float32 f);
    return (f.exp == 0 && f.mant == 0);
endfunction

function Bool isInf(Float32 f);
    return (f.exp == 8'hFF && f.mant == 0);
endfunction

function Bool isNaN(Float32 f);
    return (f.exp == 8'hFF && f.mant != 0);
endfunction

// Add two unsigned integers using bit manipulation (kept for integer ops)
function Bit#(n) addBits(Bit#(n) a, Bit#(n) b);
    return a + b;  // Hardware addition is fine for integers
endfunction

// Subtract unsigned integers
function Bit#(n) subBits(Bit#(n) a, Bit#(n) b);
    return a - b;  // Hardware subtraction is fine for integers
endfunction

// Compare two unsigned integers: returns True if a > b
function Bool greaterThan(Bit#(n) a, Bit#(n) b);
    return (a > b);
endfunction

// Count leading zeros in mantissa - OPTIMIZED
function Bit#(8) countLeadingZeros(Bit#(24) val);
    Bit#(8) count = 0;
    
    // Binary search approach for leading zeros
    if (val[23:12] == 0) begin
        count = 12;
        if (val[11:6] == 0) begin
            count = 18;
            if (val[5:3] == 0) begin
                count = 21;
                if (val[2:1] == 0) begin
                    count = 23;
                    if (val[0] == 0) count = 24;
                end
                else if (val[2] == 0) count = 22;
            end
            else if (val[5:4] == 0) begin
                count = 20;
                if (val[3] == 0) count = 20;
                else count = 19;
            end
            else if (val[5] == 0) count = 18;
        end
        else if (val[11:9] == 0) begin
            count = 15;
            if (val[8:7] == 0) begin
                count = 17;
                if (val[6] == 0) count = 17;
                else count = 16;
            end
            else if (val[8] == 0) count = 15;
            else count = 14;
        end
        else if (val[11:10] == 0) begin
            count = 13;
            if (val[9] == 0) count = 13;
            else count = 12;
        end
    end
    else if (val[23:18] == 0) begin
        count = 6;
        if (val[17:15] == 0) begin
            count = 9;
            if (val[14:13] == 0) begin
                count = 11;
                if (val[12] == 0) count = 11;
                else count = 10;
            end
            else if (val[14] == 0) count = 9;
            else count = 8;
        end
        else if (val[17:16] == 0) begin
            count = 7;
            if (val[15] == 0) count = 7;
            else count = 6;
        end
    end
    else if (val[23:21] == 0) begin
        count = 3;
        if (val[20:19] == 0) begin
            count = 5;
            if (val[18] == 0) count = 5;
            else count = 4;
        end
        else if (val[20] == 0) count = 3;
        else count = 2;
    end
    else if (val[23:22] == 0) begin
        count = 1;
        if (val[21] == 0) count = 1;
        else count = 0;
    end
    
    return count;
endfunction

endpackage