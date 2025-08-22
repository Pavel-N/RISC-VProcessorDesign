// Pavel Novák
// Completed on 11/11/2024
// github.com/Pavel-N


`default_nettype none

module processor(
    input         clk, reset,
    output [31:0] PC,
    input  [31:0] instruction,
    output        WE,
    output [31:0] address_to_mem,
    output [31:0] data_to_mem,
    input  [31:0] data_from_mem
);
    // PC
    reg [31:0] myPC = 0;
    assign PC = myPC;

    // PC next MUX
    wire BranchOutcome;
    wire [31:0] BranchTarget;
    wire [31:0] PCn;
    MUX2 pcn_mux(PCPlus4, BranchTarget, BranchOutcome, PCn);

    // PC Register
    always @(posedge clk) begin
        if (reset)
            myPC <= 0;
        else
            myPC <= PCn;
    end

    // PCPlus4 adder 
    wire [31:0] PCPlus4 = 4 + PC;

    // Control Unit
    wire BranchBxx, BranchJal, BranchJalr, RegWrite, MemToReg, MemWrite, ALUSrc;
    wire [3:0] ALUControl;
    wire [6:0] ImmControl;
    assign WE = MemWrite;
    ControlUnit control_unit(instruction, BranchBxx, BranchJal, BranchJalr, RegWrite, MemToReg, MemWrite, ALUControl, ALUSrc, ImmControl);

    // GPR Set
    wire [31:0] rs1, rs2;
    wire [31:0] res;
    GPRSet gpr_set(clk, instruction[19:15], instruction[24:20], rs1, rs2, instruction[11:7], RegWrite, res);

    // Immidiate Decode
    wire [31:0] ImmOp;  // Immidiate value/operand ~ number
    ImmExtract imm_extract(instruction[31:7], ImmControl, ImmOp);

    // ALU SrcB Mux
    wire [31:0] SrcB;
    MUX2 alu_src_mux(rs2, ImmOp, ALUSrc, SrcB);

    // ALU
    wire        ALUZero;
    wire [31:0] ALUOut;
    ALU alu(rs1, SrcB, ALUControl, ALUZero, ALUOut);
    assign address_to_mem = ALUOut;
    assign data_to_mem = rs2;  // WriteData

    // PCImmAdder
    wire signed [31:0] PCImmAdd = ImmOp + PC;

    // Branch Target MUX
    MUX2 branch_target_mux(PCImmAdd, ALUOut, BranchJalr, BranchTarget);

    // When to branchv - beq or blt
    assign BranchOutcome = (!ALUZero && BranchBxx) || (ALUOut[0] && BranchBxx && ALUControl == 4'b0101) || BranchJalx;

    // Branch Jal Mux Out
    wire BranchJalx = BranchJal || BranchJalr;
    wire [31:0] BranchJalxMuxOut;
    MUX2 branch_jal_mux(ALUOut, PCPlus4, BranchJalx, BranchJalxMuxOut);

    // MemToReg Mux
    MUX2 mem_to_reg_mux(BranchJalxMuxOut, data_from_mem, MemToReg, res);

endmodule

// General Purpose Register Set
module GPRSet (
    input      CLK,              // Clock
    // Read register
    input      [4:0]  A1, A2,    // Number of register 1/2
    output     [31:0] RD1, RD2,  // Data in register number 1/2
    // Write register
    input      [4:0]  A3,        // Number of register to which will data from WD3 will be written into
    input             WE3,       // Register number A3 write enable
    input      [31:0] WD3        // Data to write into register number A3
);
    // All processor registers
    reg [31:0] all_registers[31:0];
    // Initialize registers to zero
    integer i;
    initial begin
        for (i = 0; i < 32; i = i + 1) begin
            all_registers[i] = 32'b0;
        end
    end

    // Read - NOTE: Register x0 has always value '0' as per RISC-V standard
    assign RD1 = A1 == 0 ? 0 : all_registers[A1];
    assign RD2 = A2 == 0 ? 0 : all_registers[A2];

    // Write
    always @(posedge CLK) begin
        if (WE3)
            all_registers[A3] = WD3;
    end

endmodule

// Multiplexor - 2 values, 1bit select
// Select = 0  =>  out = in0, ...
module MUX2 (
    input  [31:0] in0, in1,  // Input values
    input         select,    // Select bit
    output [31:0] out        // Output value
);
    assign out = select ? in1 : in0;
endmodule

// Imidiate operand extract
module ImmExtract (
    input             [31:7] instruction,  // Instruction value without opcode (least significant 7 bits)
    input              [6:0] immControl,   // Instruction type (I, S, B, U, J)
    output reg signed [31:0] out           // Output value (for ALU)
);
    always @(*) begin
        case (immControl)
            // addi - I-type
            7'b0010011,
            // lw - I-type
            7'b0000011,
            // jalr - I-type
            7'b1100111: begin
                out[11:0]  = instruction[31:20];
                out[31:12] = {20{instruction[31]}};
            end
            // sw - S-type
            7'b0100011: begin
                out[4:0]  = instruction[11:7];
                out[11:5] = instruction[31:25];
                out[31:12] = {20{instruction[31]}};
            end
            // beq, blt - B-type
            7'b1100011: begin
                out[0]     = 0;  // always multiple of two
                out[4:1]   = instruction[11:8];
                out[10:5]  = instruction[30:25];
                out[11]    = instruction[7];
                out[31:12] = {20{instruction[31]}};
            end
            // lui - U-type 
            // load a 20bit immediate value into the upper 20 bits of a 32-bit register
            // lower 12 bits are zero
            7'b0110111: begin
                out[11:0]  = 12'b0;
                out[31:12] = instruction[31:12];
            end
            // jal - J-type
            7'b1101111: begin
                out[0]     = 0;  // always multiple of two
                out[10:1]  = instruction[30:21];
                out[11]    = instruction[20];
                out[19:12] = instruction[19:12];
                out[31:20] = {12{instruction[31]}};
            end
            // Other instructions dont include immidiate value
            default: 
                out = 0;
        endcase
    end
endmodule

// 32bit ALU, 4bit opcodes
module ALU (
    input      signed [31:0] SrcA, SrcB,  // 32bit input values
    input              [3:0] ALUControl,  // What operation will ALU perform
    output                   Zero,        // Determines if outpul value is zero
    output reg signed [31:0] ALUOut       // Output value
);
    always @(*) begin
        case (ALUControl)
            // Addition
            4'b0000:
                ALUOut = SrcA + SrcB;
            // Substraction
            4'b0001:
                ALUOut = SrcA - SrcB;
            // Logical AND
            4'b0010:
                ALUOut = SrcA & SrcB;
            // Shift Right Logical
            4'b0011:
                ALUOut = SrcA >> SrcB;
            // Equality
            4'b0100:
                ALUOut = SrcA == SrcB;
            // Less Than
            4'b0101:
                ALUOut = SrcA < SrcB;
            // Floor Log
            4'b0110:
                ALUOut = SrcA[30:23] - 127;
            default: 
                ALUOut = 0;
        endcase
    end

    assign Zero = ALUOut == 0;
endmodule

module ControlUnit (
    input      [31:0] instruction,  // 32bit instruction
    output reg        BranchBxx,    // Conditional Jump
    output reg        BranchJal,    // Jump And Link
    output reg        BranchJalr,   // Jump And Link Register (target address is in register)
    output reg        RegWrite,     // Enable writing to register
    output reg        MemToReg,     // Memory output for write-back (Memory or ALU result)
    output reg        MemWrite,     // Enable storing to memory
    output reg  [3:0] ALUControl,   // What operation should ALU perform
    output reg        ALUSrc,       // Is one of ALU inputs an immidiate (1 = from ImmExtract)
    output reg  [6:0] ImmControl    // Type of instruction - so ImmExtract knows where is immidiate value in instruction
);
    reg [6:0] opcode;
    reg [2:0] funct3;
    reg [6:0] funct7;

    always @(*) begin
        opcode = instruction[6:0];
        funct3 = instruction[14:12];
        funct7 = instruction[31:25];

        // Branching - beq, blt
        BranchBxx  = opcode == 7'b1100011;
        // Jump and link - jal
        BranchJal  = opcode == 7'b1101111;
        // Jump and link register - jalr
        BranchJalr = opcode == 7'b1100111 && funct3 == 3'b000;  // NOTE: funct3 here is redundant
        // Writing to reg - add, and, sub, srl 
        RegWrite   = opcode == 7'b0110011 
                     // addi
                     || opcode == 7'b0010011 
                     // - lw
                     || opcode == 7'b0000011 
                     // - lui
                     || opcode == 7'b0110111 
                     // - jal
                     || opcode == 7'b1101111
                     // - jalr
                     || opcode == 7'b1100111
                     // - floor_log
                     || opcode == 7'b0001011;
        // Reading from memory - only lw
        MemToReg   = opcode == 7'b0000011 && funct3 == 3'b010;
        // Writing to memory - only sw
        MemWrite   = opcode == 7'b0100011 && funct3 == 3'b010;

        // Immidiate Control = opcode
        ImmControl = opcode;
        // ALUControl & ALU source - 0 = from reg, 1 = from immidiate
        case (opcode)
            // add, and, sub, srl
            7'b0110011: begin
                // add
                if (funct3 == 3'b000 && funct7 == 7'b0000000)
                    ALUControl = 4'b0000;
                // sub
                else if (funct3 == 3'b000 && funct7 == 7'b0100000)
                    ALUControl = 4'b0001;
                // and
                else if (funct3 == 3'b111)
                    ALUControl = 4'b0010;
                // slr
                else if (funct3 == 3'b101)
                    ALUControl = 4'b0011;

                // Data from register
                ALUSrc = 0;
            end
            // addi
            7'b0010011: begin
                ALUControl = 4'b0000;
                ALUSrc     = 1;
            end
            // beq, blt
            7'b1100011: begin
                // beq
                if (funct3 == 3'b000)
                    ALUControl = 4'b0100; 
                // blt
                else
                    ALUControl = 4'b0101;
                ALUSrc = 0;
            end
            // lw
            7'b0000011,
            // sw
            7'b0100011,
            // lui
            7'b0110111,
            // jal
            7'b1101111,
            // jalr
            7'b1100111: begin
                ALUControl = 4'b0000;
                ALUSrc     = 1;
            end
            // floor_log
            7'b0001011: begin
                ALUControl = 4'b0110;
                ALUSrc     = 0;
            end

            default: begin
                ALUControl = 0;
                ALUSrc     = 0;
                ImmControl = 0;
            end
        endcase
    end
    
endmodule

`default_nettype wire
