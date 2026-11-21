# From the repository root, with Vivado 2020.2 and the PYNQ-Z2 board files:
# vivado -mode batch -nojournal -nolog -source scripts/build_xsdb_loader.tcl -tclargs outputs/xsdb-loader
# Add --project-only after the output directory to generate without synthesis or routing.
if {[llength $argv] ni {1 2} || ([llength $argv] == 2 && [lindex $argv 1] ne "--project-only")} {
    error "Usage: build_xsdb_loader.tcl <output-directory> ?--project-only?"
}
set project_only [expr {[llength $argv] == 2}]
set repo [file dirname [file dirname [file normalize [info script]]]]
set out_dir [file normalize [lindex $argv 0]]
if {($out_dir eq $repo || [string first "$repo/" $out_dir] == 0)
    && [string first "$repo/outputs/" $out_dir] != 0} {
    error "Use a build directory under outputs/ or outside the repository"
}
file mkdir $out_dir
cd $out_dir

create_project loader [file join $out_dir project] -part xc7z020clg400-1
set_property board_part tul.com.tw:pynq-z2:part0:1.0 [current_project]
set_property target_language Verilog [current_project]

create_bd_design loader_ps
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config {make_external {FIXED_IO, DDR} apply_board_preset {1} Master {Disable} Slave {Disable}} [get_bd_cells ps]
set_property -dict {
    CONFIG.PCW_USE_M_AXI_GP0 1 CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ 100
    CONFIG.PCW_EN_CLK1_PORT 1 CONFIG.PCW_FPGA1_PERIPHERAL_FREQMHZ 45
} [get_bd_cells ps]

create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi
set_property -dict {CONFIG.NUM_SI 1 CONFIG.NUM_MI 5} [get_bd_cells axi]
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 axi_reset

connect_bd_intf_net [get_bd_intf_pins ps/M_AXI_GP0] [get_bd_intf_pins axi/S00_AXI]
connect_bd_net [get_bd_pins ps/FCLK_RESET0_N] [get_bd_pins axi_reset/ext_reset_in]
connect_bd_net [get_bd_pins axi_reset/interconnect_aresetn] [get_bd_pins axi/ARESETN]

foreach prefix {imem dmem} {
    set ctrl ${prefix}_ctrl
    create_bd_cell -type ip -vlnv xilinx.com:ip:axi_bram_ctrl:4.1 $ctrl
    set_property -dict {CONFIG.DATA_WIDTH 32 CONFIG.SINGLE_PORT_BRAM 1} [get_bd_cells $ctrl]
    set port [create_bd_intf_port -mode Master -vlnv xilinx.com:interface:bram_rtl:1.0 $prefix]
    set_property -dict {CONFIG.MASTER_TYPE BRAM_CTRL CONFIG.READ_WRITE_MODE READ_WRITE} $port
    connect_bd_intf_net $port [get_bd_intf_pins $ctrl/BRAM_PORTA]
}

create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 gpio
set_property -dict {
    CONFIG.C_IS_DUAL 1
    CONFIG.C_GPIO_WIDTH 8 CONFIG.C_ALL_OUTPUTS 1 CONFIG.C_DOUT_DEFAULT 0x00000000
    CONFIG.C_GPIO2_WIDTH 9 CONFIG.C_ALL_INPUTS_2 1
} [get_bd_cells gpio]
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 cycle_count
set_property -dict {CONFIG.C_GPIO_WIDTH 32 CONFIG.C_ALL_INPUTS 1} [get_bd_cells cycle_count]
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 register_readback
set_property -dict {
    CONFIG.C_IS_DUAL 1 CONFIG.C_GPIO_WIDTH 32 CONFIG.C_ALL_INPUTS 1
    CONFIG.C_GPIO2_WIDTH 32 CONFIG.C_ALL_INPUTS_2 1
} [get_bd_cells register_readback]
foreach {name pin} {
    control gpio/GPIO status gpio/GPIO2 cycles cycle_count/GPIO
    reg_low register_readback/GPIO reg_high register_readback/GPIO2
} {
    set port [create_bd_intf_port -mode Master -vlnv xilinx.com:interface:gpio_rtl:1.0 $name]
    connect_bd_intf_net $port [get_bd_intf_pins $pin]
}

set clk [get_bd_pins ps/FCLK_CLK0]
set aresetn [get_bd_pins axi_reset/peripheral_aresetn]
set clk_port [create_bd_port -dir O -type clk host_clk]
set_property CONFIG.FREQ_HZ 100000000 $clk_port
connect_bd_net $clk $clk_port [get_bd_pins {ps/M_AXI_GP0_ACLK axi/ACLK axi/S00_ACLK axi_reset/slowest_sync_clk}]
connect_bd_net $aresetn [get_bd_pins axi/S00_ARESETN]

set ps_cpu_clk [get_bd_pins ps/FCLK_CLK1]
# The PS divider may not produce the requested frequency exactly.
set ps_cpu_clk_hz [get_property CONFIG.FREQ_HZ $ps_cpu_clk]
set cpu_clk_port [create_bd_port -dir O -type clk ps_cpu_clk]
set_property CONFIG.FREQ_HZ $ps_cpu_clk_hz $cpu_clk_port
connect_bd_net $ps_cpu_clk $cpu_clk_port
set ps_reset_port [create_bd_port -dir O -type rst ps_reset_n]
connect_bd_net [get_bd_pins ps/FCLK_RESET0_N] $ps_reset_port

set ps_data [get_bd_addr_spaces ps/Data]
foreach {port cell segment offset} {
    M00 imem_ctrl Mem0 0x40000000
    M01 dmem_ctrl Mem0 0x40001000
    M02 gpio Reg 0x40002000
    M03 cycle_count Reg 0x40003000
    M04 register_readback Reg 0x40004000
} {
    connect_bd_intf_net [get_bd_intf_pins axi/${port}_AXI] [get_bd_intf_pins $cell/S_AXI]
    connect_bd_net $clk [get_bd_pins [list axi/${port}_ACLK $cell/s_axi_aclk]]
    connect_bd_net $aresetn [get_bd_pins [list axi/${port}_ARESETN $cell/s_axi_aresetn]]
    assign_bd_address -offset $offset -range 4K -target_address_space $ps_data [get_bd_addr_segs $cell/S_AXI/$segment]
}

validate_bd_design
save_bd_design
set bd [get_files loader_ps.bd]
generate_target all $bd

# The AXI controllers expose byte addresses. The RTL owns the memory arrays;
# only the low 12 address bits reach each 4 KiB bank.
set top_file [file join $out_dir loader_top.v]
set top [open $top_file w]
puts $top [string map [list @PS_CPU_CLK_HZ@ $ps_cpu_clk_hz] {module loader_top (
    input wire i_reset_button,
    input wire i_mode_switch,
    output wire o_led_done,
    output wire o_led_passed,
    output wire o_led_rv32,
    output wire o_led_fault,
    inout wire [14:0] DDR_addr,
    inout wire [2:0] DDR_ba,
    inout wire DDR_cas_n,
    inout wire DDR_ck_n,
    inout wire DDR_ck_p,
    inout wire DDR_cke,
    inout wire DDR_cs_n,
    inout wire [3:0] DDR_dm,
    inout wire [31:0] DDR_dq,
    inout wire [3:0] DDR_dqs_n,
    inout wire [3:0] DDR_dqs_p,
    inout wire DDR_odt,
    inout wire DDR_ras_n,
    inout wire DDR_reset_n,
    inout wire DDR_we_n,
    inout wire FIXED_IO_ddr_vrn,
    inout wire FIXED_IO_ddr_vrp,
    inout wire [53:0] FIXED_IO_mio,
    inout wire FIXED_IO_ps_clk,
    inout wire FIXED_IO_ps_porb,
    inout wire FIXED_IO_ps_srstb
);
    wire host_clk, ps_cpu_clk, ps_reset_n;
    wire [7:0] host_control;
    wire [8:0] host_status;
    wire [63:0] host_reg_data;
    wire [31:0] host_cycles;
    wire [11:0] imem_addr, dmem_addr;
    wire imem_en, dmem_en;
    wire [3:0] imem_we, dmem_we;
    wire [31:0] imem_wdata, dmem_wdata;
    wire [31:0] imem_rdata, dmem_rdata;

    loader_ps u_ps (
        .DDR_addr(DDR_addr),
        .DDR_ba(DDR_ba),
        .DDR_cas_n(DDR_cas_n),
        .DDR_ck_n(DDR_ck_n),
        .DDR_ck_p(DDR_ck_p),
        .DDR_cke(DDR_cke),
        .DDR_cs_n(DDR_cs_n),
        .DDR_dm(DDR_dm),
        .DDR_dq(DDR_dq),
        .DDR_dqs_n(DDR_dqs_n),
        .DDR_dqs_p(DDR_dqs_p),
        .DDR_odt(DDR_odt),
        .DDR_ras_n(DDR_ras_n),
        .DDR_reset_n(DDR_reset_n),
        .DDR_we_n(DDR_we_n),
        .FIXED_IO_ddr_vrn(FIXED_IO_ddr_vrn),
        .FIXED_IO_ddr_vrp(FIXED_IO_ddr_vrp),
        .FIXED_IO_mio(FIXED_IO_mio),
        .FIXED_IO_ps_clk(FIXED_IO_ps_clk),
        .FIXED_IO_ps_porb(FIXED_IO_ps_porb),
        .FIXED_IO_ps_srstb(FIXED_IO_ps_srstb),
        .host_clk(host_clk),
        .ps_cpu_clk(ps_cpu_clk),
        .ps_reset_n(ps_reset_n),
        .control_tri_o(host_control),
        .reg_low_tri_i(host_reg_data[31:0]),
        .reg_high_tri_i(host_reg_data[63:32]),
        .status_tri_i(host_status),
        .cycles_tri_i(host_cycles),
        .imem_addr(imem_addr),
        .imem_clk(),
        .imem_rst(),
        .imem_en(imem_en),
        .imem_we(imem_we),
        .imem_din(imem_wdata),
        .imem_dout(imem_rdata),
        .dmem_addr(dmem_addr),
        .dmem_clk(),
        .dmem_rst(),
        .dmem_en(dmem_en),
        .dmem_we(dmem_we),
        .dmem_din(dmem_wdata),
        .dmem_dout(dmem_rdata)
    );

    fpga_top #(.HOST_LOAD(1'b1), .PS_CPU_CLK_HZ(32'd@PS_CPU_CLK_HZ@)) u_fpga (
        .i_clk_125mhz(1'b0),
        .i_ps_cpu_clk(ps_cpu_clk),
        .i_ps_reset_n(ps_reset_n),
        .i_reset_button(i_reset_button),
        .i_mode_switch(i_mode_switch),
        .o_led_done(o_led_done),
        .o_led_passed(o_led_passed),
        .o_led_rv32(o_led_rv32),
        .o_led_fault(o_led_fault),
        .i_host_clk(host_clk),
        .i_host_control(host_control),
        .o_host_reg_data(host_reg_data),
        .o_host_status(host_status),
        .o_host_cycles(host_cycles),
        .i_host_imem_en(imem_en),
        .i_host_imem_we(imem_we),
        .i_host_imem_addr(imem_addr),
        .i_host_imem_wdata(imem_wdata),
        .o_host_imem_rdata(imem_rdata),
        .i_host_dmem_en(dmem_en),
        .i_host_dmem_we(dmem_we),
        .i_host_dmem_addr(dmem_addr),
        .i_host_dmem_wdata(dmem_wdata),
        .o_host_dmem_rdata(dmem_rdata)
    );
endmodule}]
close $top

add_files -norecurse [concat [lsort [glob -directory [file join $repo src] *.sv]] [list $top_file]]
set_property include_dirs [list $repo] [get_filesets sources_1]
set_property top loader_top [get_filesets sources_1]
set board_xdc [open [file join $repo constraints pynq_z2.xdc] r]
set board_constraints [read $board_xdc]
close $board_xdc
set xdc [file join $out_dir loader_top.xdc]
set loader_xdc [open $xdc w]
# The loader has no external CPU clock pin. Keep the shared button, switch and LED pins.
foreach line [split $board_constraints "\n"] {
    if {[string first i_clk_125mhz $line] < 0} {
        puts $loader_xdc [string map { {[get_pins sw0_meta_reg/D]} {[get_pins u_fpga/sw0_meta_reg/D]} } $line]
    }
}
set control_max_delay [format %.3f [expr {1.0e9 / $ps_cpu_clk_hz - 1.0}]]
puts $loader_xdc [string map [list @CONTROL_MAX_DELAY@ $control_max_delay] {
# The control word is held through acknowledgement. Allow one CPU period
# minus 1 ns for the bits to reach the synchronizer before the extra request stage.
set_max_delay -datapath_only @CONTROL_MAX_DELAY@ -from [get_clocks clk_fpga_0] -to [get_pins -hierarchical -filter {NAME =~ *g_loader.control_meta_reg*/D}]
set_false_path -to [get_pins -hierarchical -filter {NAME =~ *g_loader.status_meta_reg*/D}]
set_max_delay -datapath_only 10.000 -from [get_cells -hierarchical -filter {NAME =~ *g_loader.debug_data_cpu_reg*}] -to [get_pins -hierarchical -filter {NAME =~ *g_loader.debug_data_meta_reg*/D}]
# Bound the snapshot bus to one PS clock period; DONE is delayed past synchronization.
set_max_delay -datapath_only 10.000 -from [get_cells -hierarchical -filter {NAME =~ *g_loader.cpu_cycles_reg*}] -to [get_pins -hierarchical -filter {NAME =~ *g_loader.cycles_meta_reg*/D}]
}]
close $loader_xdc
add_files -fileset constrs_1 -norecurse $xdc
update_compile_order -fileset sources_1

set init_file [file join $out_dir project loader.gen sources_1 bd loader_ps ip loader_ps_ps_0 ps7_init.tcl]
if {$project_only} {
    set out_init [file join $out_dir ps7_init.tcl]
    if {![file exists $out_init]} {file copy $init_file $out_init}
    puts "Project generated in $out_dir (no synthesis or implementation)"
    return
}

set impl [get_runs impl_1]
set_property -dict {
    STEPS.PLACE_DESIGN.ARGS.DIRECTIVE Explore
    STEPS.PHYS_OPT_DESIGN.IS_ENABLED true
    STEPS.PHYS_OPT_DESIGN.ARGS.DIRECTIVE Explore
    STEPS.ROUTE_DESIGN.ARGS.DIRECTIVE Explore
} $impl
launch_runs $impl -to_step write_bitstream -jobs 4
wait_on_run $impl
set status [get_property STATUS $impl]
if {![string match {write_bitstream Complete!*} $status]} {
    error "Loader implementation failed: $status (see [get_property DIRECTORY $impl])"
}
open_run impl_1
report_timing_summary -file [file join $out_dir timing.rpt]
report_utilization -file [file join $out_dir utilization.rpt]
report_drc -file [file join $out_dir drc.rpt]
file copy -force $init_file [file join $out_dir ps7_init.tcl]
file copy -force [file join [get_property DIRECTORY $impl] loader_top.bit] [file join $out_dir loader.bit]
puts "Loader build complete: [file join $out_dir loader.bit]"
