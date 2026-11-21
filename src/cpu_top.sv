module cpu_top_pipe #(
    parameter bit DUAL_BOOT = 1'b0,
    parameter bit HOST_LOAD = 1'b0
)(
    input logic clk,
    input logic rst,
    input logic i_rv32_mode,
    output logic o_rv32_mode,
    input  logic       i_debug_halt,
    input  logic [4:0] i_debug_reg_addr,
    output logic [63:0] o_debug_reg_data,
    output logic o_halted,
    output logic o_fault,
    output logic o_store_en,
    output logic [63:0] o_store_addr,
    output logic [1:0] o_store_size,
    output logic [63:0] o_store_data,
    input  logic        i_mem_cpu_enable,
    input  logic        i_host_clk,
    input  logic        i_host_imem_en,
    input  logic [3:0]  i_host_imem_we,
    input  logic [11:0] i_host_imem_addr,
    input  logic [31:0] i_host_imem_wdata,
    output logic [31:0] o_host_imem_rdata,
    input  logic        i_host_dmem_en,
    input  logic [3:0]  i_host_dmem_we,
    input  logic [11:0] i_host_dmem_addr,
    input  logic [31:0] i_host_dmem_wdata,
    output logic [31:0] o_host_dmem_rdata
);

    logic [63:0] if_pc, id_pc, ex_pc, mem_pc, wb_pc;
    logic [31:0] if_instr, id_instr;
    logic id_fetch_valid;
    logic if_predicted_taken, id_predicted_taken, ex_predicted_taken;

    logic [63:0] id_rs1_data, id_rs2_data, id_imm;
    logic [63:0] id_rs1_data_bypassed, id_rs2_data_bypassed;
    logic [63:0] ex_rs1_data, ex_rs2_data, ex_imm;
    logic [63:0] ex_rs1_data_forwarded, ex_rs2_data_forwarded;
    logic [63:0] mem_forward_data, mem_pc_plus_4;
    logic [63:0] ex_alu_result, mem_alu_result, wb_alu_result;
    logic [63:0] mem_rs2_data, wb_mem_data;
    logic [63:0] wb_data;

    logic [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
    logic [4:0]  ex_rs1_addr, ex_rs2_addr, ex_rd_addr;
    logic [4:0]  mem_rd_addr, wb_rd_addr;

    logic [4:0]  id_alu_op, ex_alu_op;
    logic [1:0]  id_wb_sel, ex_wb_sel, mem_wb_sel, wb_wb_sel;
    logic [1:0]  id_mem_size, ex_mem_size, mem_mem_size, wb_mem_size;

    logic id_alu_src, id_branch, id_jump, id_mem_read, id_mem_write;
    logic id_reg_write, id_mem_unsigned, id_pc_sel, id_is_word;

    logic ex_alu_src, ex_branch, ex_jump, ex_mem_read, ex_mem_write;
    logic ex_reg_write, ex_mem_unsigned, ex_pc_sel, ex_is_word;
    logic ex_branch_taken;
    logic [63:0] ex_branch_target, ex_pc_plus_4, ex_redirect_pc;
    logic ex_btb_update;

    logic mem_mem_read, mem_mem_write, mem_mem_unsigned, mem_reg_write;
    logic wb_reg_write, wb_mem_unsigned;

    logic stall;
    logic flush;
    logic id_uses_rs1, id_uses_rs2;
    logic id_illegal;
    logic rv32_mode;
    logic id_fault, id_fault_candidate, debug_halt, halt_pending, fault_pending;
    logic halt_front, discard_front, load_use_hazard;

    // The whole pipeline shares one XLEN until the next reset.
    always_ff @(posedge clk) begin
        if (rst) rv32_mode <= i_rv32_mode;
    end

    assign o_rv32_mode = rv32_mode;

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

    assign o_store_en = mem_mem_write;
    assign o_store_addr = mem_alu_result;
    assign o_store_size = mem_mem_size;
    assign o_store_data = mem_rs2_data;

    assign flush = ex_jump || (ex_branch && (ex_branch_taken != ex_predicted_taken));
    assign ex_pc_plus_4 = ex_pc + 64'd4;
    assign ex_redirect_pc = ex_branch_taken ? ex_branch_target
                            : (rv32_mode ? {32'd0, ex_pc_plus_4[31:0]} : ex_pc_plus_4);
    assign ex_btb_update = ex_branch && ex_branch_taken;
    assign id_fault_candidate = !rst && !halt_pending && !o_halted
                                && id_fetch_valid && id_illegal;
    assign id_fault = !flush && id_fault_candidate;
    assign debug_halt = HOST_LOAD && !rst && i_debug_halt && !o_halted;
    assign halt_front = debug_halt || halt_pending || o_halted;
    // Recovery discards younger work even when it suppresses a fault report.
    assign discard_front = flush || id_fault_candidate || halt_front;
    assign load_use_hazard = ex_mem_read && (ex_rd_addr != 5'd0)
                            && ((id_uses_rs1 && (id_rs1_addr == ex_rd_addr))
                                || (id_uses_rs2 && (id_rs2_addr == ex_rd_addr)));
    assign stall = !discard_front && load_use_hazard;

    always_ff @(posedge clk) begin
        if (rst) begin
            halt_pending <= 1'b0;
            fault_pending <= 1'b0;
            o_halted <= 1'b0;
            o_fault <= 1'b0;
        end else if (!halt_pending && (id_fault || debug_halt)) begin
            halt_pending <= 1'b1;
            fault_pending <= id_fault;
        end else if (halt_pending && !(mem_mem_read || mem_mem_write || mem_reg_write)) begin
            // EX is empty; the final older WB can finish on this edge.
            halt_pending <= 1'b0;
            o_halted <= 1'b1;
            o_fault <= fault_pending;
        end
    end

    assign mem_pc_plus_4 = mem_pc + 64'd4;
    assign mem_forward_data = (mem_wb_sel == 2'b10)
                              ? (rv32_mode ? {32'd0, mem_pc_plus_4[31:0]} : mem_pc_plus_4)
                              : mem_alu_result;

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
        .enable          (!halt_front && (flush || (!id_fault_candidate && !load_use_hazard))),
        .i_rv32_mode     (rv32_mode),
        .i_redirect      (flush),
        .i_redirect_pc   (ex_redirect_pc),
        .i_btb_update    (ex_btb_update),
        .i_btb_branch_pc (ex_pc),
        .i_btb_target    (ex_branch_target),
        .o_pc            (if_pc),
        .o_predicted_taken (if_predicted_taken)
    );

    wire mem_cpu_enable = !HOST_LOAD || i_mem_cpu_enable;

    // IF/ID validity masks reset reads; loader HOLD disables the CPU port synchronously.
    instruction_memory #(.DUAL_BOOT(DUAL_BOOT), .HOST_LOAD(HOST_LOAD)) u_imem (
        .clk          (clk),
        .i_read_en    (mem_cpu_enable && !discard_front && !load_use_hazard),
        .i_addr       (if_pc),
        .i_bank       (rv32_mode),
        .o_instr      (if_instr),
        .i_host_clk   (i_host_clk),
        .i_host_en    (i_host_imem_en),
        .i_host_we    (i_host_imem_we),
        .i_host_addr  (i_host_imem_addr),
        .i_host_wdata (i_host_imem_wdata),
        .o_host_rdata (o_host_imem_rdata)
    );

    pipe_if_id u_pipe_if_id (
        .clk     (clk),
        .rst     (rst),
        .i_stall (stall),
        .i_flush (discard_front),
        .i_pc    (if_pc),
        .i_predicted_taken (if_predicted_taken),
        .o_pc    (id_pc),
        .o_predicted_taken (id_predicted_taken),
        .o_valid (id_fetch_valid)
    );

    assign id_instr = id_fetch_valid ? if_instr : 32'h0000_0013;

    decode_stage u_decode (
        .clk            (clk),
        .i_instr        (id_instr),
        .i_rv32_mode    (rv32_mode),
        .o_illegal      (id_illegal),
        .i_debug_reg_addr (i_debug_reg_addr),
        .o_debug_reg_data (o_debug_reg_data),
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
        .i_flush        (discard_front || load_use_hazard),
        .i_alu_op       (id_alu_op),
        .i_alu_src      (id_alu_src),
        .i_pc_sel       (id_pc_sel),
        .i_is_word      (id_is_word),
        .i_branch       (id_branch),
        .i_predicted_taken (id_predicted_taken),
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
        .o_predicted_taken (ex_predicted_taken),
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
        .i_rv32_mode     (rv32_mode),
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

    // The BRAM read register captures the load row on the same edge as MEM/WB.
    memory_stage #(.HOST_LOAD(HOST_LOAD)) u_memory (
        .clk            (clk),
        .i_mem_read     (mem_cpu_enable && mem_mem_read),
        .i_mem_write    (mem_cpu_enable && mem_mem_write),
        .i_mem_size     (mem_mem_size),
        .i_alu_result   (mem_alu_result),
        .i_rs2_data     (mem_rs2_data),
        .o_mem_data     (wb_mem_data),
        .i_host_clk     (i_host_clk),
        .i_host_en      (i_host_dmem_en),
        .i_host_we      (i_host_dmem_we),
        .i_host_addr    (i_host_dmem_addr),
        .i_host_wdata   (i_host_dmem_wdata),
        .o_host_rdata   (o_host_dmem_rdata)
    );

    pipe_mem_wb u_pipe_mem_wb (
        .clk          (clk),
        .rst          (rst),
        .i_reg_write  (mem_reg_write),
        .i_wb_sel     (mem_wb_sel),
        .i_alu_result (mem_alu_result),
        .i_mem_size   (mem_mem_size),
        .i_mem_unsigned (mem_mem_unsigned),
        .i_pc         (mem_pc),
        .i_rd_addr    (mem_rd_addr),
        .o_reg_write  (wb_reg_write),
        .o_wb_sel     (wb_wb_sel),
        .o_alu_result (wb_alu_result),
        .o_mem_size   (wb_mem_size),
        .o_mem_unsigned (wb_mem_unsigned),
        .o_pc         (wb_pc),
        .o_rd_addr    (wb_rd_addr)
    );

    write_back_stage u_write_back (
        .i_rv32_mode  (rv32_mode),
        .i_alu_result (wb_alu_result),
        .i_mem_data   (wb_mem_data),
        .i_mem_size   (wb_mem_size),
        .i_mem_unsigned (wb_mem_unsigned),
        .i_pc         (wb_pc),
        .i_wb_sel     (wb_wb_sel),
        .o_wb_data    (wb_data)
    );

endmodule