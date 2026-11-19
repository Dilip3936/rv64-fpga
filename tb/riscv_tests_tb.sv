`timescale 1ns/1ps

module riscv_tests_tb;
    logic clk = 1'b0;
    logic rst = 1'b1;
    logic rv32_mode;
    string imem_file, dmem_file, test_name;
    logic [63:0] pass_pc, fail_pc;
    int max_cycles = 20000;
    int file_handle;

    cpu_top_pipe u_dut (
        .clk (clk),
        .rst (rst),
        .i_rv32_mode (rv32_mode)
    );

    always #5 clk = ~clk;

    initial begin
        rv32_mode = $test$plusargs("rv32");
        if (!$value$plusargs("imem=%s", imem_file)
            || !$value$plusargs("dmem=%s", dmem_file)
            || !$value$plusargs("pass_pc=%h", pass_pc)
            || !$value$plusargs("fail_pc=%h", fail_pc))
            $fatal(1, "Required: +imem=... +dmem=... +pass_pc=... +fail_pc=...");
        if (!$value$plusargs("test=%s", test_name)) begin
            if (rv32_mode) test_name = "rv32ui";
            else test_name = "rv64ui";
        end
        if ($value$plusargs("max_cycles=%d", max_cycles)) begin end
        if (max_cycles <= 0 || pass_pc == fail_pc
            || pass_pc >= 64'd4096 || fail_pc >= 64'd4096
            || pass_pc[1:0] != 2'b00 || fail_pc[1:0] != 2'b00)
            $fatal(1, "Invalid completion addresses or cycle limit");

        file_handle = $fopen(imem_file, "r");
        if (file_handle == 0) $fatal(1, "Cannot open %s", imem_file);
        $fclose(file_handle);
        file_handle = $fopen(dmem_file, "r");
        if (file_handle == 0) $fatal(1, "Cannot open %s", dmem_file);
        $fclose(file_handle);

        repeat (3) @(posedge clk);
        @(negedge clk);
        // Unknown-fill first so truncated files cannot inherit the default image.
        for (int i = 0; i < 1024; i++) u_dut.u_imem.mem[i] = 32'bx;
        for (int i = 0; i < 512; i++) u_dut.u_memory.u_dmem.mem[i] = 64'bx;
        $readmemh(imem_file, u_dut.u_imem.mem);
        $readmemh(dmem_file, u_dut.u_memory.u_dmem.mem);
        for (int i = 0; i < 1024; i++)
            if ($isunknown(u_dut.u_imem.mem[i]))
                $fatal(1, "Incomplete instruction image at word %0d", i);
        for (int i = 0; i < 512; i++)
            if ($isunknown(u_dut.u_memory.u_dmem.mem[i]))
                $fatal(1, "Incomplete data image at row %0d", i);
        if (u_dut.u_imem.mem[pass_pc >> 2] !== 32'h0000_006f
            || u_dut.u_imem.mem[fail_pc >> 2] !== 32'h0000_006f)
            $fatal(1, "Completion markers must be JAL x0 self-loops");
        rst = 1'b0;

        // A fetched marker can be wrong-path; only accept it at writeback.
        for (int cycle = 1; cycle <= max_cycles; cycle++) begin
            @(posedge clk);
            if (u_dut.id_mode_reject && !u_dut.flush && !u_dut.stall)
                $fatal(1, "FAIL %s mode rejection pc=%h cycles=%0d", test_name, u_dut.id_pc, cycle);
            if (u_dut.wb_reg_write === 1'b1) begin
                if (u_dut.wb_pc === fail_pc)
                    $fatal(1, "FAIL %s testnum=%0d cycles=%0d", test_name,
                           u_dut.u_decode.u_reg_file.reg_array[3], cycle);
                if (u_dut.wb_pc === pass_pc) begin
                    $display("PASS %s cycles=%0d", test_name, cycle);
                    $finish;
                end
            end
        end
        $fatal(1, "TIMEOUT %s after %0d cycles; testnum=%0d", test_name,
               max_cycles, u_dut.u_decode.u_reg_file.reg_array[3]);
    end
endmodule
