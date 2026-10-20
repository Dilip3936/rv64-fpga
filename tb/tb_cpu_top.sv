`timescale 1ns/1ps

module tb_cpu_top();
    logic clk;
    logic rst;

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    cpu_top dut (
        .clk(clk),
        .rst(rst)
    );

    // Strict Memory Boundary Enforcement Checker
    always @(posedge clk) begin
        if (!rst && (dut.u_memory.i_mem_read || dut.u_memory.i_mem_write)) begin
            logic [63:0] addr = dut.u_memory.i_alu_result;
            logic [1:0]  size = dut.u_memory.i_mem_size;
            logic [2:0]  offset = addr[2:0];
            
            if (size == 2'b11 && offset != 0) begin
                $display("FATAL ERROR: Double-word (8B) access at unaligned address %0h.", addr);
                $finish;
            end
        end
    end

    initial begin
        $dumpfile("outputs/waveform.vcd");
        $dumpvars(0, tb_cpu_top);
        
        $readmemh("tb/imem.hex", dut.u_imem.mem);
        
        rst = 1;
        #15;
        rst = 0;
        
        // Increased time to allow the loops to finish calculating
        #3000; 
        
        begin
            integer f = $fopen("outputs/sim_reg", "w");
            for (int i = 0; i < 32; i++) begin
                $fdisplay(f, "R%0d:%0h", i, dut.u_decode.u_reg_file.reg_array[i]);
            end
            $fclose(f);
        end
        
        $display("Simulation completed successfully.");
        $finish;
    end
endmodule