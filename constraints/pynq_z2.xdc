# PYNQ-Z2 reference manual v1.0, sections 5 and 14; Xilinx board pin map.
set_property -dict {PACKAGE_PIN H16 IOSTANDARD LVCMOS33} [get_ports i_clk_125mhz]
set_property -dict {PACKAGE_PIN D19 IOSTANDARD LVCMOS33} [get_ports i_reset_button]
set_property -dict {PACKAGE_PIN M20 IOSTANDARD LVCMOS33} [get_ports i_mode_switch]
set_property -dict {PACKAGE_PIN R14 IOSTANDARD LVCMOS33} [get_ports o_led_done]
set_property -dict {PACKAGE_PIN P14 IOSTANDARD LVCMOS33} [get_ports o_led_passed]
set_property -dict {PACKAGE_PIN N16 IOSTANDARD LVCMOS33} [get_ports o_led_rv32]
set_property -dict {PACKAGE_PIN N15 IOSTANDARD LVCMOS33} [get_ports o_led_fault]

create_clock -name clk_125mhz -period 8.000 [get_ports i_clk_125mhz]

# Only the asynchronous reset bridge presets are exempt; CPU paths remain timed.
set_false_path -to [get_pins -hierarchical -filter {NAME =~ *reset_sync_reg*/PRE}]

# SW0 is asynchronous only up to the first synchronizer stage.
set_false_path -from [get_ports i_mode_switch] -to [get_pins sw0_meta_reg/D]

# LEDs have no external clocked receiver or setup/hold requirement.
set_false_path -to [get_ports {o_led_done o_led_passed o_led_rv32 o_led_fault}]
