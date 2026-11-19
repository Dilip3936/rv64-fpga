`timescale 1ns/1ps

module cpu_pipeline_tb;
    localparam int RANDOM_PROGRAMS = 32;
    localparam int RANDOM_INSTRUCTIONS = 96;
    localparam int MAX_STEPS = 1024;
    localparam logic [31:0] RANDOM_SEED = 32'h6407_2026;

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic checking = 1'b0;
    logic [31:0] random_state = RANDOM_SEED;
    logic [31:0] program_words [0:1023];
    logic [63:0] model_regs [0:31];
    logic [7:0] model_memory [0:4095];
    logic [63:0] expected_pc [0:MAX_STEPS-1];
    logic [4:0] expected_rd [0:MAX_STEPS-1];
    logic [63:0] expected_value [0:MAX_STEPS-1];
    logic [63:0] expected_store_pc [0:MAX_STEPS-1];
    logic [63:0] expected_store_addr [0:MAX_STEPS-1];
    logic [7:0] expected_store_mask [0:MAX_STEPS-1];
    logic [63:0] expected_store_data [0:MAX_STEPS-1];

    integer program_length;
    integer expected_writes, expected_stores, expected_stalls, model_steps;
    integer actual_writes, actual_stores, actual_stalls;
    integer checks = 0;
    integer failures = 0;
    integer programs_passed = 0;
    integer total_model_steps = 0;
    integer total_writes = 0;
    integer total_stores = 0;
    integer total_stalls = 0;
    string program_name;

    cpu_system u_dut (
        .clk (clk),
        .rst (rst),
        .o_done (),
        .o_passed ()
    );

    always #5 clk = ~clk;

    function automatic logic [31:0] next_random();
        random_state = random_state ^ (random_state << 13);
        random_state = random_state ^ (random_state >> 17);
        random_state = random_state ^ (random_state << 5);
        return random_state;
    endfunction

    function automatic logic [31:0] encode_r(
        input logic [6:0] opcode,
        input logic [2:0] funct3,
        input logic [4:0] rd, rs1, rs2,
        input logic [6:0] funct7
    );
        return {funct7, rs2, rs1, funct3, rd, opcode};
    endfunction

    function automatic logic [31:0] encode_i(
        input logic [6:0] opcode,
        input logic [2:0] funct3,
        input logic [4:0] rd, rs1,
        input logic [11:0] imm
    );
        return {imm, rs1, funct3, rd, opcode};
    endfunction

    function automatic logic [31:0] encode_s(
        input logic [2:0] funct3,
        input logic [4:0] rs1, rs2,
        input logic [11:0] imm
    );
        return {imm[11:5], rs2, rs1, funct3, imm[4:0], 7'b0100011};
    endfunction

    function automatic logic [31:0] encode_b(
        input logic [2:0] funct3,
        input logic [4:0] rs1, rs2,
        input logic [12:0] imm
    );
        return {imm[12], imm[10:5], rs2, rs1, funct3,
                imm[4:1], imm[11], 7'b1100011};
    endfunction

    function automatic logic [31:0] encode_j(
        input logic [4:0] rd,
        input logic [20:0] imm
    );
        return {imm[20], imm[10:1], imm[11], imm[19:12], rd, 7'b1101111};
    endfunction

    task automatic check(input logic condition, input string message);
        checks++;
        if (condition !== 1'b1) begin
            failures++;
            $display("FAIL [%s] %s", program_name, message);
        end
    endtask

    task automatic emit(input logic [31:0] instr);
        if (program_length >= 1024) $fatal(1, "Program exceeds instruction memory");
        program_words[program_length] = instr;
        program_length++;
    endtask

    // The reference executes architectural instructions, independently of stage timing.
    task automatic build_reference();
        logic [63:0] pc, next_pc, end_pc, a, b, value, imm, addr;
        logic [31:0] instr, word_value;
        logic [6:0] opcode;
        logic [2:0] funct3;
        logic [4:0] rd, rs1, rs2, previous_load;
        logic uses_rs1, uses_rs2, writes_rd, taken;
        integer size_bytes, shift_count;

        for (integer n = 0; n < 32; n++) model_regs[n] = 64'd0;
        for (integer n = 0; n < 4096; n++) model_memory[n] = 8'd0;
        expected_writes = 0;
        expected_stores = 0;
        expected_stalls = 0;
        model_steps = 0;
        previous_load = 5'd0;
        pc = 64'd0;

        // XSim 2020.2 skips this loop when the bound expression is inline.
        end_pc = 64'(program_length) * 64'd4;
        while (pc < end_pc) begin
            if (model_steps >= MAX_STEPS) $fatal(1, "Reference exceeded step limit");
            if (pc[1:0] != 2'b00) $fatal(1, "Reference instruction alignment error");
            instr = program_words[pc[11:2]];
            opcode = instr[6:0];
            funct3 = instr[14:12];
            rd = instr[11:7];
            rs1 = instr[19:15];
            rs2 = instr[24:20];
            a = model_regs[rs1];
            b = model_regs[rs2];
            imm = {{52{instr[31]}}, instr[31:20]};
            next_pc = pc + 64'd4;
            value = 64'd0;
            writes_rd = 1'b0;
            uses_rs1 = 1'b0;
            uses_rs2 = 1'b0;

            case (opcode)
                7'h33, 7'h3b, 7'h23, 7'h63: begin
                    uses_rs1 = 1'b1;
                    uses_rs2 = 1'b1;
                end
                7'h13, 7'h1b, 7'h03, 7'h67: uses_rs1 = 1'b1;
                default: ;
            endcase
            if ((previous_load != 5'd0)
                && ((uses_rs1 && (rs1 == previous_load))
                    || (uses_rs2 && (rs2 == previous_load)))) expected_stalls++;
            previous_load = (opcode == 7'h03) ? rd : 5'd0;

            case (opcode)
                7'h33, 7'h13: begin
                    if (opcode == 7'h13) b = imm;
                    shift_count = int'(b[5:0]);
                    case (funct3)
                        3'd0: value = ((opcode == 7'h33) && instr[30]) ? a - b : a + b;
                        3'd1: value = a << shift_count;
                        3'd2: value = {63'd0, ($signed(a) < $signed(b))};
                        3'd3: value = {63'd0, (a < b)};
                        3'd4: value = a ^ b;
                        3'd5: begin
                            if (instr[30]) value = $signed(a) >>> shift_count;
                            else value = a >> shift_count;
                        end
                        3'd6: value = a | b;
                        3'd7: value = a & b;
                    endcase
                    writes_rd = 1'b1;
                end
                7'h3b, 7'h1b: begin
                    if (opcode == 7'h1b) b = imm;
                    shift_count = int'(b[4:0]);
                    word_value = 32'd0;
                    case (funct3)
                        3'd0: word_value = ((opcode == 7'h3b) && instr[30])
                                          ? a[31:0] - b[31:0] : a[31:0] + b[31:0];
                        3'd1: word_value = a[31:0] << shift_count;
                        3'd5: begin
                            if (instr[30]) word_value = $signed(a[31:0]) >>> shift_count;
                            else word_value = a[31:0] >> shift_count;
                        end
                        default: $fatal(1, "Invalid generated word instruction");
                    endcase
                    value = {{32{word_value[31]}}, word_value};
                    writes_rd = 1'b1;
                end
                7'h37, 7'h17: begin
                    value = {{32{instr[31]}}, instr[31:12], 12'd0};
                    if (opcode == 7'h17) value = value + pc;
                    writes_rd = 1'b1;
                end
                7'h03: begin
                    size_bytes = 1 << funct3[1:0];
                    addr = a + imm;
                    if ((addr + 64'(size_bytes) > 64'd4096)
                        || ((addr % 64'(size_bytes)) != 64'd0))
                        $fatal(1, "Invalid generated load address");
                    for (integer n = 0; n < size_bytes; n++)
                        value = value | ({56'd0, model_memory[int'(addr) + n]} << (8 * n));
                    if (!funct3[2]) begin
                        case (size_bytes)
                            1: value = {{56{value[7]}}, value[7:0]};
                            2: value = {{48{value[15]}}, value[15:0]};
                            4: value = {{32{value[31]}}, value[31:0]};
                            default: ;
                        endcase
                    end
                    writes_rd = 1'b1;
                end
                7'h23: begin
                    imm = {{52{instr[31]}}, instr[31:25], instr[11:7]};
                    size_bytes = 1 << funct3;
                    addr = a + imm;
                    if ((addr + 64'(size_bytes) > 64'd4096)
                        || ((addr % 64'(size_bytes)) != 64'd0))
                        $fatal(1, "Invalid generated store address");
                    for (integer n = 0; n < size_bytes; n++)
                        model_memory[int'(addr) + n] = b[8*n +: 8];
                    expected_store_pc[expected_stores] = pc;
                    expected_store_addr[expected_stores] = addr;
                    expected_store_mask[expected_stores] = 8'(((1 << size_bytes) - 1) << addr[2:0]);
                    expected_store_data[expected_stores] = b << (8 * int'(addr[2:0]));
                    expected_stores++;
                end
                7'h63: begin
                    imm = {{51{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
                    taken = 1'b0;
                    case (funct3)
                        3'd0: taken = (a == b);
                        3'd1: taken = (a != b);
                        3'd4: taken = ($signed(a) < $signed(b));
                        3'd5: taken = ($signed(a) >= $signed(b));
                        3'd6: taken = (a < b);
                        3'd7: taken = (a >= b);
                        default: $fatal(1, "Invalid generated branch");
                    endcase
                    if (taken) next_pc = pc + imm;
                end
                7'h6f: begin
                    imm = {{43{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
                    value = pc + 64'd4;
                    next_pc = pc + imm;
                    writes_rd = 1'b1;
                end
                7'h67: begin
                    value = pc + 64'd4;
                    next_pc = (a + imm) & ~64'd1;
                    writes_rd = 1'b1;
                end
                default: $fatal(1, "Unsupported generated opcode %h", opcode);
            endcase

            if (writes_rd && (rd != 5'd0)) begin
                model_regs[rd] = value;
                expected_pc[expected_writes] = pc;
                expected_rd[expected_writes] = rd;
                expected_value[expected_writes] = value;
                expected_writes++;
            end
            pc = next_pc;
            model_steps++;
        end
    endtask

    always @(posedge clk) begin
        if (checking && !rst) begin
            if (u_dut.u_cpu.wb_reg_write && (u_dut.u_cpu.wb_rd_addr != 5'd0)) begin
                check(actual_writes < expected_writes, "Unexpected register write");
                if (actual_writes < expected_writes) begin
                    check({u_dut.u_cpu.wb_pc, u_dut.u_cpu.wb_rd_addr, u_dut.u_cpu.wb_data}
                          === {expected_pc[actual_writes], expected_rd[actual_writes], expected_value[actual_writes]},
                          $sformatf("Write %0d: pc=%h x%0d=%h; expected pc=%h x%0d=%h",
                                    actual_writes, u_dut.u_cpu.wb_pc, u_dut.u_cpu.wb_rd_addr, u_dut.u_cpu.wb_data,
                                    expected_pc[actual_writes], expected_rd[actual_writes], expected_value[actual_writes]));
                end
                actual_writes++;
            end
            if (u_dut.u_cpu.mem_mem_write) begin
                check(actual_stores < expected_stores, "Unexpected store");
                if (actual_stores < expected_stores) begin
                    check({u_dut.u_cpu.mem_pc, u_dut.u_cpu.mem_alu_result,
                           u_dut.u_cpu.u_memory.shifted_byte_en, u_dut.u_cpu.u_memory.shifted_wdata}
                          === {expected_store_pc[actual_stores], expected_store_addr[actual_stores],
                               expected_store_mask[actual_stores], expected_store_data[actual_stores]},
                          $sformatf("Store %0d: pc=%h addr=%h", actual_stores, u_dut.u_cpu.mem_pc, u_dut.u_cpu.mem_alu_result));
                end
                actual_stores++;
            end
            if (u_dut.u_cpu.stall) actual_stalls++;
        end
    end

    task automatic run_program(input string name);
        integer failures_before;
        program_name = name;
        failures_before = failures;
        build_reference();
        @(negedge clk);
        checking = 1'b0;
        rst = 1'b1;
        repeat (2) @(negedge clk);
        for (integer n = 0; n < 1024; n++) begin
            if (n < program_length) u_dut.u_cpu.u_imem.mem[n] = program_words[n];
            else u_dut.u_cpu.u_imem.mem[n] = 32'h0000_0013;
        end
        for (integer n = 0; n < 512; n++) u_dut.u_dmem.mem[n] = 64'd0;
        actual_writes = 0;
        actual_stores = 0;
        actual_stalls = 0;
        rst = 1'b0;
        checking = 1'b1;

        // Drain past the final modeled instruction; the remaining image is NOPs.
        repeat (model_steps * 4 + 16) @(negedge clk);
        checking = 1'b0;
        check(actual_writes == expected_writes, "Missing register writes");
        check(actual_stores == expected_stores, "Missing stores");
        check(actual_stalls == expected_stalls,
              $sformatf("Load-use stalls: got %0d, expected %0d", actual_stalls, expected_stalls));
        for (integer n = 0; n < 32; n++)
            check(u_dut.u_cpu.u_decode.u_reg_file.reg_array[n] === model_regs[n],
                  $sformatf("Final x%0d: got %h, expected %h", n, u_dut.u_cpu.u_decode.u_reg_file.reg_array[n], model_regs[n]));
        for (integer n = 0; n < 4096; n++)
            check(u_dut.u_dmem.mem[n/8][8*(n%8) +: 8] === model_memory[n],
                  $sformatf("Final memory byte %0d mismatch", n));
        if (failures == failures_before) programs_passed++;
        total_model_steps += model_steps;
        total_writes += actual_writes;
        total_stores += actual_stores;
        total_stalls += actual_stalls;
        $display("%s %-20s instructions=%0d writes=%0d stores=%0d stalls=%0d",
                 (failures == failures_before) ? "PASS" : "FAIL", name,
                 model_steps, actual_writes, actual_stores, actual_stalls);
    endtask

    task automatic generate_random();
        logic [4:0] rd, rs1, rs2, last_rd;
        logic [2:0] funct3;
        logic [6:0] funct7;
        logic [11:0] imm;
        logic [31:0] bits;
        integer choice, size_bytes;
        program_length = 0;
        last_rd = 5'd0;
        for (integer n = 0; n < RANDOM_INSTRUCTIONS; n++) begin
            rd = 5'(next_random() % 12);
            rs1 = (next_random() % 4 != 0) ? last_rd : 5'(next_random() % 12);
            rs2 = (next_random() % 2 != 0) ? last_rd : 5'(next_random() % 12);
            choice = int'(next_random() % 10);
            funct3 = 3'(next_random() % 8);
            funct7 = 7'd0;
            imm = 12'(next_random());
            case (choice)
                0: begin
                    if ((funct3 == 3'd0) || (funct3 == 3'd5))
                        funct7 = (next_random() % 2 != 0) ? 7'h20 : 7'd0;
                    emit(encode_r(7'h33, funct3, rd, rs1, rs2, funct7));
                end
                1: begin
                    if ((funct3 == 3'd1) || (funct3 == 3'd5)) begin
                        imm = {6'd0, imm[5:0]};
                        if ((funct3 == 3'd5) && (next_random() % 2 != 0)) imm[10] = 1'b1;
                    end
                    emit(encode_i(7'h13, funct3, rd, rs1, imm));
                end
                2, 3: begin
                    case (next_random() % 3)
                        0: funct3 = 3'd0;
                        1: funct3 = 3'd1;
                        2: funct3 = 3'd5;
                    endcase
                    if (choice == 2) begin
                        if ((funct3 == 3'd0) || (funct3 == 3'd5))
                            funct7 = (next_random() % 2 != 0) ? 7'h20 : 7'd0;
                        emit(encode_r(7'h3b, funct3, rd, rs1, rs2, funct7));
                    end else begin
                        if (funct3 != 3'd0) begin
                            imm = {7'd0, imm[4:0]};
                            if ((funct3 == 3'd5) && (next_random() % 2 != 0)) imm[10] = 1'b1;
                        end
                        emit(encode_i(7'h1b, funct3, rd, rs1, imm));
                    end
                end
                4: begin
                    bits = next_random();
                    emit({bits[31:12], rd, (bits[0] ? 7'h37 : 7'h17)});
                end
                5: begin
                    funct3 = 3'(next_random() % 7);
                    size_bytes = 1 << funct3[1:0];
                    imm = 12'((next_random() % (256 / size_bytes)) * size_bytes);
                    emit(encode_i(7'h03, funct3, rd, 5'd0, imm));
                end
                6: begin
                    funct3 = 3'(next_random() % 4);
                    size_bytes = 1 << funct3;
                    imm = 12'((next_random() % (256 / size_bytes)) * size_bytes);
                    emit(encode_s(funct3, 5'd0, rs2, imm));
                    rd = last_rd;
                end
                7: begin
                    case (next_random() % 6)
                        0: funct3 = 3'd0;
                        1: funct3 = 3'd1;
                        2: funct3 = 3'd4;
                        3: funct3 = 3'd5;
                        4: funct3 = 3'd6;
                        5: funct3 = 3'd7;
                    endcase
                    emit(encode_b(funct3, rs1, rs2, 13'd12));
                    rd = last_rd;
                end
                8: emit(encode_j(rd, 21'd12));
                9: emit(encode_i(7'h67, 3'd0, rd, 5'd0, 12'(n * 4 + 13)));
            endcase
            last_rd = rd;
        end
    endtask

    initial begin
        #1;
        $display("Pipeline regression: seed=%h, random_programs=%0d, instructions_per_program=%0d",
                 RANDOM_SEED, RANDOM_PROGRAMS, RANDOM_INSTRUCTIONS);

        program_length = 0;
        emit(encode_i(7'h13, 3'd0, 5'd1, 5'd0, 12'd64));
        emit(encode_i(7'h13, 3'd0, 5'd2, 5'd0, 12'hfff));
        emit(encode_s(3'd3, 5'd1, 5'd2, 12'd0));
        emit(encode_i(7'h03, 3'd3, 5'd3, 5'd1, 12'd0));
        emit(encode_r(7'h3b, 3'd0, 5'd4, 5'd3, 5'd3, 7'd0));
        emit(encode_i(7'h1b, 3'd5, 5'd5, 5'd4, 12'd31));
        emit(encode_i(7'h1b, 3'd5, 5'd6, 5'd4, 12'h41f));
        emit(encode_r(7'h3b, 3'd1, 5'd7, 5'd5, 5'd1, 7'd0));
        emit(encode_i(7'h13, 3'd0, 5'd7, 5'd0, 12'd1));
        emit(encode_i(7'h13, 3'd0, 5'd7, 5'd0, 12'd2));
        emit(encode_r(7'h33, 3'd0, 5'd8, 5'd7, 5'd7, 7'd0));
        emit(encode_i(7'h03, 3'd3, 5'd9, 5'd1, 12'd0));
        emit(encode_s(3'd3, 5'd1, 5'd9, 12'd8));
        emit(encode_i(7'h03, 3'd3, 5'd10, 5'd1, 12'd8));
        emit(encode_b(3'd1, 5'd10, 5'd2, 13'd12));
        emit(encode_r(7'h33, 3'd0, 5'd11, 5'd10, 5'd10, 7'd0));
        run_program("data_hazards");

        program_length = 0;
        emit(encode_i(7'h13, 3'd0, 5'd1, 5'd0, 12'd5));
        emit(encode_i(7'h13, 3'd0, 5'd2, 5'd0, 12'd0));
        emit(encode_r(7'h33, 3'd0, 5'd2, 5'd2, 5'd1, 7'd0));
        emit(encode_i(7'h13, 3'd0, 5'd1, 5'd1, 12'hfff));
        emit(encode_b(3'd1, 5'd1, 5'd0, 13'h1ff8));
        emit(encode_j(5'd3, 21'd12));
        emit(encode_s(3'd3, 5'd0, 5'd2, 12'd0));
        emit(encode_i(7'h13, 3'd0, 5'd4, 5'd0, 12'd99));
        emit(encode_r(7'h33, 3'd0, 5'd4, 5'd3, 5'd3, 7'd0));
        emit(encode_i(7'h13, 3'd0, 5'd5, 5'd0, 12'd53));
        emit(encode_i(7'h67, 3'd0, 5'd6, 5'd5, 12'd0));
        emit(encode_s(3'd3, 5'd0, 5'd2, 12'd8));
        emit(encode_i(7'h13, 3'd0, 5'd7, 5'd0, 12'd99));
        emit(encode_r(7'h33, 3'd0, 5'd7, 5'd6, 5'd6, 7'd0));
        emit(encode_i(7'h03, 3'd3, 5'd8, 5'd0, 12'd0));
        emit(encode_b(3'd0, 5'd8, 5'd0, 13'd12));
        emit(encode_s(3'd3, 5'd0, 5'd2, 12'd16));
        emit(encode_i(7'h13, 3'd0, 5'd9, 5'd0, 12'd99));
        emit(encode_i(7'h13, 3'd0, 5'd9, 5'd0, 12'd9));
        run_program("control_flow");

        program_length = 0;
        emit(encode_i(7'h03, 3'd3, 5'd5, 5'd0, 12'd0));
        emit(encode_i(7'h13, 3'd0, 5'd3, 5'd0, 12'd5));
        emit(encode_i(7'h03, 3'd3, 5'd5, 5'd0, 12'd0));
        emit({20'h00028, 5'd4, 7'h37});
        emit(encode_i(7'h03, 3'd3, 5'd5, 5'd0, 12'd0));
        emit({20'h00028, 5'd4, 7'h17});
        emit(encode_i(7'h03, 3'd3, 5'd0, 5'd0, 12'd0));
        emit(encode_r(7'h33, 3'd0, 5'd3, 5'd0, 5'd0, 7'd0));
        emit(encode_i(7'h13, 3'd0, 5'd8, 5'd0, 12'd42));
        emit(encode_s(3'd3, 5'd0, 5'd0, 12'd8));
        emit(encode_i(7'h13, 3'd0, 5'd3, 5'd8, 12'd0));
        run_program("false_dependencies");

        for (integer n = 0; n < RANDOM_PROGRAMS; n++) begin
            generate_random();
            run_program($sformatf("random_%0d", n));
        end

        $display("========================================");
        $display("Programs passed: %0d/%0d", programs_passed, RANDOM_PROGRAMS + 3);
        $display("Model instructions: %0d", total_model_steps);
        $display("Register writes checked: %0d", total_writes);
        $display("Stores checked: %0d", total_stores);
        $display("Load-use stall cycles: %0d", total_stalls);
        $display("Checks: %0d | Failures: %0d", checks, failures);
        $display("========================================");
        if (failures != 0) $fatal(1, "Pipeline regression failed");
        $display("PASS: pipeline regression");
        $finish;
    end

    initial begin
        #1000000;
        $fatal(1, "Pipeline regression timed out");
    end
endmodule
