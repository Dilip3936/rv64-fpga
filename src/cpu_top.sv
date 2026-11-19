module cpu_top_pipe (
    input  logic        clk,
    input  logic        rst,
    input  logic [63:0] i_dmem_rdata,
    output logic        o_dmem_read,
    output logic        o_dmem_write,
    output logic [63:0] o_dmem_addr,
    output logic [7:0]  o_dmem_byte_en,
    output logic [63:0] o_dmem_wdata
);

    logic [63:0] if_pc, id_pc, ex_pc, mem_pc, wb_pc;
    logic [31:0] if_instr, id_instr;

    logic [63:0] id_rs1_data, id_rs2_data, id_imm;
    logic [63:0] id_rs1_data_bypassed, id_rs2_data_bypassed;
    logic [63:0] ex_rs1_data, ex_rs2_data, ex_imm;
    logic [63:0] ex_rs1_data_forwarded, ex_rs2_data_forwarded;
    logic [63:0] mem_forward_data;
    logic [63:0] ex_alu_result, mem_alu_result, wb_alu_result;
    logic [63:0] mem_rs2_data, mem_read_data, wb_mem_data;
    logic [63:0] wb_data;

    logic [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
    logic [4:0]  ex_rs1_addr, ex_rs2_addr, ex_rd_addr;
    logic [4:0]  mem_rd_addr, wb_rd_addr;

    logic [4:0]  id_alu_op, ex_alu_op;
    logic [1:0]  id_wb_sel, ex_wb_sel, mem_wb_sel, wb_wb_sel;
    logic [1:0]  id_mem_size, ex_mem_size, mem_mem_size;

    logic id_alu_src, id_branch, id_jump, id_mem_read, id_mem_write;
    logic id_reg_write, id_mem_unsigned, id_pc_sel, id_is_word;

    logic ex_alu_src, ex_branch, ex_jump, ex_mem_read, ex_mem_write;
    logic ex_reg_write, ex_mem_unsigned, ex_pc_sel, ex_is_word;
    logic ex_branch_taken;
    logic [63:0] ex_branch_target;

    logic mem_mem_read, mem_mem_write, mem_mem_unsigned, mem_reg_write;
    logic wb_reg_write;

    logic stall;
    logic flush;
    logic id_uses_rs1, id_uses_rs2;

    always_comb begin
        id_uses_rs1 = 1'b0;
        id_uses_rs2 = 1'b0;
        case (id_instr[6:0])
            7'b0110011, 7'b0111011, 7'b0100011, 7'b1100011: begin
                id_uses_rs1 = 1'b1;
                id_uses_rs2 = 1'b1;
            end
            7'b0010011, 7'b0011011, 7'b0000011, 7'b1100111:
                id_uses_rs1 = 1'b1;
            default: ;
        endcase
    end

    assign flush = ex_branch_taken;
    assign stall = !flush && ex_mem_read && (ex_rd_addr != 5'd0)
                   && ((id_uses_rs1 && (id_rs1_addr == ex_rd_addr))
                       || (id_uses_rs2 && (id_rs2_addr == ex_rd_addr)));

    assign mem_forward_data = (mem_wb_sel == 2'b10)
                              ? (mem_pc + 64'd4) : mem_alu_result;

    always_comb begin
        ex_rs1_data_forwarded = ex_rs1_data;
        ex_rs2_data_forwarded = ex_rs2_data;

        // The newer MEM result wins; loads become available through WB.
        if (mem_reg_write && !mem_mem_read && (mem_rd_addr != 5'd0)
            && (mem_rd_addr == ex_rs1_addr)) begin
            ex_rs1_data_forwarded = mem_forward_data;
        end else if (wb_reg_write && (wb_rd_addr != 5'd0)
                     && (wb_rd_addr == ex_rs1_addr)) begin
            ex_rs1_data_forwarded = wb_data;
        end

        if (mem_reg_write && !mem_mem_read && (mem_rd_addr != 5'd0)
            && (mem_rd_addr == ex_rs2_addr)) begin
            ex_rs2_data_forwarded = mem_forward_data;
        end else if (wb_reg_write && (wb_rd_addr != 5'd0)
                     && (wb_rd_addr == ex_rs2_addr)) begin
            ex_rs2_data_forwarded = wb_data;
        end
    end

    fetch_stage u_fetch (
        .clk             (clk),
        .rst             (rst),
        .enable          (!stall),
        .i_branch_taken  (ex_branch_taken),
        .i_branch_target (ex_branch_target),
        .o_pc            (if_pc)
    );

    instruction_memory u_imem (
        .i_addr  (if_pc),
        .o_instr (if_instr)
    );

    pipe_if_id u_pipe_if_id (
        .clk     (clk),
        .rst     (rst),
        .i_stall (stall),
        .i_flush (flush),
        .i_pc    (if_pc),
        .i_instr (if_instr),
        .o_pc    (id_pc),
        .o_instr (id_instr)
    );

    decode_stage u_decode (
        .clk            (clk),
        .i_instr        (id_instr),
        .i_rst          (rst),
        .i_wb_reg_we    (wb_reg_write),
        .i_wb_rd_addr   (wb_rd_addr),
        .i_wb_data      (wb_data),
        .o_rs1_data     (id_rs1_data),
        .o_rs2_data     (id_rs2_data),
        .o_imm          (id_imm),
        .o_rs1_addr     (id_rs1_addr),
        .o_rs2_addr     (id_rs2_addr),
        .o_rd_addr      (id_rd_addr),
        .o_alu_op       (id_alu_op),
        .o_alu_src      (id_alu_src),
        .o_branch       (id_branch),
        .o_jump         (id_jump),
        .o_mem_read     (id_mem_read),
        .o_mem_write    (id_mem_write),
        .o_reg_write    (id_reg_write),
        .o_wb_sel       (id_wb_sel),
        .o_mem_size     (id_mem_size),
        .o_mem_unsigned (id_mem_unsigned),
        .o_pc_sel       (id_pc_sel),
        .o_is_word      (id_is_word)
    );

    // WB and ID/EX update on the same edge, so register-file reads still
    // contain the old value. Bypass the selected writeback result into ID/EX.
    assign id_rs1_data_bypassed = (wb_reg_write && (wb_rd_addr != 5'd0)
                                  && (wb_rd_addr == id_rs1_addr))
                                  ? wb_data : id_rs1_data;
    assign id_rs2_data_bypassed = (wb_reg_write && (wb_rd_addr != 5'd0)
                                  && (wb_rd_addr == id_rs2_addr))
                                  ? wb_data : id_rs2_data;

    pipe_id_ex u_pipe_id_ex (
        .clk            (clk),
        .rst            (rst),
        .i_flush        (flush || stall),
        .i_alu_op       (id_alu_op),
        .i_alu_src      (id_alu_src),
        .i_pc_sel       (id_pc_sel),
        .i_is_word      (id_is_word),
        .i_branch       (id_branch),
        .i_jump         (id_jump),
        .i_mem_read     (id_mem_read),
        .i_mem_write    (id_mem_write),
        .i_mem_size     (id_mem_size),
        .i_mem_unsigned (id_mem_unsigned),
        .i_reg_write    (id_reg_write),
        .i_wb_sel       (id_wb_sel),
        .i_pc           (id_pc),
        .i_rs1_data     (id_rs1_data_bypassed),
        .i_rs2_data     (id_rs2_data_bypassed),
        .i_imm          (id_imm),
        .i_rs1_addr     (id_rs1_addr),
        .i_rs2_addr     (id_rs2_addr),
        .i_rd_addr      (id_rd_addr),
        .o_alu_op       (ex_alu_op),
        .o_alu_src      (ex_alu_src),
        .o_pc_sel       (ex_pc_sel),
        .o_is_word      (ex_is_word),
        .o_branch       (ex_branch),
        .o_jump         (ex_jump),
        .o_mem_read     (ex_mem_read),
        .o_mem_write    (ex_mem_write),
        .o_mem_size     (ex_mem_size),
        .o_mem_unsigned (ex_mem_unsigned),
        .o_reg_write    (ex_reg_write),
        .o_wb_sel       (ex_wb_sel),
        .o_pc           (ex_pc),
        .o_rs1_data     (ex_rs1_data),
        .o_rs2_data     (ex_rs2_data),
        .o_imm          (ex_imm),
        .o_rs1_addr     (ex_rs1_addr),
        .o_rs2_addr     (ex_rs2_addr),
        .o_rd_addr      (ex_rd_addr)
    );

    execute_stage u_execute (
        .i_alu_op        (ex_alu_op),
        .i_alu_src       (ex_alu_src),
        .i_pc_sel        (ex_pc_sel),
        .i_is_word       (ex_is_word),
        .i_branch        (ex_branch),
        .i_jump          (ex_jump),
        .i_rs1_data      (ex_rs1_data_forwarded),
        .i_rs2_data      (ex_rs2_data_forwarded),
        .i_imm           (ex_imm),
        .i_pc            (ex_pc),
        .o_alu_result    (ex_alu_result),
        .o_branch_target (ex_branch_target),
        .o_branch_taken  (ex_branch_taken)
    );

    pipe_ex_mem u_pipe_ex_mem (
        .clk            (clk),
        .rst            (rst),
        .i_flush        (1'b0),
        .i_mem_read     (ex_mem_read),
        .i_mem_write    (ex_mem_write),
        .i_mem_size     (ex_mem_size),
        .i_mem_unsigned (ex_mem_unsigned),
        .i_reg_write    (ex_reg_write),
        .i_wb_sel       (ex_wb_sel),
        .i_alu_result   (ex_alu_result),
        .i_rs2_data     (ex_rs2_data_forwarded),
        .i_pc           (ex_pc),
        .i_rd_addr      (ex_rd_addr),
        .o_mem_read     (mem_mem_read),
        .o_mem_write    (mem_mem_write),
        .o_mem_size     (mem_mem_size),
        .o_mem_unsigned (mem_mem_unsigned),
        .o_reg_write    (mem_reg_write),
        .o_wb_sel       (mem_wb_sel),
        .o_alu_result   (mem_alu_result),
        .o_rs2_data     (mem_rs2_data),
        .o_pc           (mem_pc),
        .o_rd_addr      (mem_rd_addr)
    );

    memory_stage u_memory (
        .i_mem_read     (mem_mem_read),
        .i_mem_write    (mem_mem_write),
        .i_mem_size     (mem_mem_size),
        .i_mem_unsigned (mem_mem_unsigned),
        .i_alu_result   (mem_alu_result),
        .i_rs2_data     (mem_rs2_data),
        .i_dmem_rdata   (i_dmem_rdata),
        .o_dmem_read    (o_dmem_read),
        .o_dmem_write   (o_dmem_write),
        .o_dmem_addr    (o_dmem_addr),
        .o_dmem_byte_en (o_dmem_byte_en),
        .o_dmem_wdata   (o_dmem_wdata),
        .o_mem_data     (mem_read_data)
    );

    pipe_mem_wb u_pipe_mem_wb (
        .clk          (clk),
        .rst          (rst),
        .i_reg_write  (mem_reg_write),
        .i_wb_sel     (mem_wb_sel),
        .i_alu_result (mem_alu_result),
        .i_mem_data   (mem_read_data),
        .i_pc         (mem_pc),
        .i_rd_addr    (mem_rd_addr),
        .o_reg_write  (wb_reg_write),
        .o_wb_sel     (wb_wb_sel),
        .o_alu_result (wb_alu_result),
        .o_mem_data   (wb_mem_data),
        .o_pc         (wb_pc),
        .o_rd_addr    (wb_rd_addr)
    );

    write_back_stage u_write_back (
        .i_alu_result (wb_alu_result),
        .i_mem_data   (wb_mem_data),
        .i_pc         (wb_pc),
        .i_wb_sel     (wb_wb_sel),
        .o_wb_data    (wb_data)
    );

endmodule