# Run with XSDB 2020.2 (Tcl 8.5). INIT is volatile; RUN uses the
# already configured loader and does not initialize the PS again.
namespace eval ::rv_loader {
    variable repo_root [file dirname [file dirname [file normalize [info script]]]]
    variable connected 0
    variable imem 0x40000000
    variable dmem 0x40001000
    variable control 0x40002000
    variable status_addr 0x40002008
    variable cycles_addr 0x40003000
    variable bank_bytes 4096
}

proc ::rv_loader::connect_target {} {
    variable connected
    connect
    set connected 1
}

proc ::rv_loader::init {build_dir} {
    set bitstream [file join $build_dir loader.bit]
    set ps_init [file join $build_dir ps7_init.tcl]
    foreach path [list $bitstream $ps_init] {
        if {![file isfile $path] || ![file readable $path]} {
            error "missing or unreadable build artifact: $path"
        }
    }
    connect_target
    targets -set -filter {name == "xc7z020"}
    fpga -file $bitstream
    targets -set -filter {name == "APU"}
    uplevel #0 [list source $ps_init]
    ::ps7_init
    ::ps7_post_config
    puts "Loader configured and PS initialized; no application started."
}

proc ::rv_loader::read_binary {path} {
    variable bank_bytes
    set fd [open $path rb]
    set code [catch {read $fd [expr {$bank_bytes + 1}]} bytes options]
    close $fd
    if {$code} {return -options $options $bytes}
    return $bytes
}

proc ::rv_loader::input_image {path} {
    if {![file isfile $path]} {error "not a regular input file: $path"}
    return [read_binary $path]
}

proc ::rv_loader::check_new_output {path} {
    # file type also detects dangling symlinks; do not replace existing assets.
    if {![catch {file type $path}]} {error "output already exists: $path"}
}

proc ::rv_loader::reserve_temp {dir tag} {
    # Stage beside the output for a same-filesystem rename.
    set path [file join $dir .rv64-xsdb-[pid]-[clock clicks]-$tag.bin]
    set fd [open $path {WRONLY CREAT EXCL} 0600]
    close $fd
    return $path
}

proc ::rv_loader::load_bank {label base image tx rx} {
    variable bank_bytes
    set words [expr {$bank_bytes / 4}]
    set fd [open $tx wb]
    set code [catch {puts -nonewline $fd $image} message options]
    close $fd
    if {$code} {return -options $options $message}
    mwr -size w -bin -file $tx $base $words
    mrd -size w -bin -file $rx $base $words
    if {[read_binary $rx] ne $image} {
        error "$label bank readback mismatch at base $base"
    }
}

proc ::rv_loader::wait_status {description mask bits timeout_ms} {
    variable status_addr
    set start [clock clicks -milliseconds]
    set previous -1
    # Require the relevant GPIO bits to agree on two consecutive samples. In
    # particular, do not interpret a lone DONE read before PASSED has settled.
    for {set elapsed 0} {$elapsed < $timeout_ms} {incr elapsed 10} {
        set values [mrd -size w -value $status_addr]
        if {[llength $values] != 1 || ![string is wideinteger -strict [lindex $values 0]]} {
            error "invalid GPIO status read: $values"
        }
        set status [expr {[lindex $values 0] & 0x1f}]
        if {[clock clicks -milliseconds] - $start >= $timeout_ms} {break}
        if {$status == $previous && ($status & $mask) == $bits} {return $status}
        set previous $status
        after 10
    }
    error "timed out waiting for $description (last status [format 0x%x $status])"
}

proc ::rv_loader::request_hold {} {
    variable control
    mwr -size w $control 0
    # Reset clears DONE and PASSED; don't carry stale completion into RUN.
    return [wait_status {CPU HOLD acknowledgement} 0x7 0x1 5000]
}

proc ::rv_loader::check_mode {status expected_mode} {
    set latched_mode [expr {($status & 0x8) ? "rv32" : "rv64"}]
    if {$latched_mode ne $expected_mode} {
        error "requested $expected_mode but the CPU latched $latched_mode; check SW0"
    }
}

proc ::rv_loader::run {mode program data output} {
    variable imem
    variable dmem
    variable control
    variable cycles_addr
    variable bank_bytes
    set tx ""
    set rx ""
    set run_requested 0
    set code [catch {
        set tx [reserve_temp [file dirname $output] write]
        set rx [reserve_temp [file dirname $output] read]
        connect_target
        targets -set -filter {name == "APU"}
        foreach base [list $imem $dmem $control] {
            memmap -addr $base -size 0x1000 -flags 3
        }

        check_mode [request_hold] $mode
        load_bank instruction $imem $program $tx $rx
        load_bank data $dmem $data $tx $rx
        puts "Verified both 4 KiB banks while the CPU was held."
        check_mode [wait_status {CPU still held before RUN} 0x7 0x1 5000] $mode

        # A failed write can still have reached the GPIO, so arm cleanup first.
        set run_requested 1
        mwr -size w $control 1
        wait_status {CPU release from HOLD} 0x1 0x0 5000
        set completion [wait_status {CPU completion while not held} 0x3 0x2 30000]
        check_mode $completion $mode
        set cycles unavailable
        if {$completion & 0x10} {
            memmap -addr $cycles_addr -size 0x1000 -flags 1
            set values [mrd -size w -value $cycles_addr]
            if {[llength $values] != 1 || ![string is wideinteger -strict [lindex $values 0]]} {
                error "invalid CPU cycle count: $values"
            }
            set cycles [expr {[lindex $values 0] & 0xffffffff}]
            if {$cycles == 0} {error "CPU cycle count was not ready at completion"}
            if {$cycles == 0xffffffff} {append cycles " (counter limit)"}
        }
        request_hold
        set run_requested 0

        # HOLD clears completion, so use the captured status, not a new sample.
        mrd -size w -bin -file $rx $dmem [expr {$bank_bytes / 4}]
        if {[file size $rx] != $bank_bytes} {error "incomplete data bank readback"}
        check_new_output $output
        file rename -- $rx $output
        set rx ""
        puts "Saved $bank_bytes raw data bytes to $output."
        puts "CPU cycles: $cycles"
        if {($completion & 0x4) == 0} {error "CPU reported failure (completion value 2)"}
        puts "CPU reported PASS ($mode)."
    } message options]
    if {$run_requested && [catch {request_hold} hold_error]} {
        puts stderr "Warning: could not confirm CPU HOLD during cleanup: $hold_error"
    }
    foreach path [list $tx $rx] {
        if {$path ne ""} {catch {file delete -- $path}}
    }
    if {$code} {return -options $options $message}
}

proc ::rv_loader::main {args} {
    variable repo_root
    variable bank_bytes
    set count [llength $args]
    lassign $args build_dir action mode prog_path out_path data_path
    if {!(($action eq "init" && $count == 2) ||
          ($action eq "run" && $count in {5 6} && $mode in {rv32 rv64}))} {
        error "Usage: xsdb scripts/load_xsdb_program.tcl <build_dir> init\n       xsdb scripts/load_xsdb_program.tcl <build_dir> run <rv32|rv64> <prog.bin> <out.bin> ?data.bin?"
    }
    if {![file isdirectory $build_dir]} {error "not a build directory: $build_dir"}
    if {$action eq "init"} {
        init [file normalize $build_dir]
        return
    }

    set program [input_image $prog_path]
    set size [string length $program]
    if {$size == 0 || $size > $bank_bytes || $size % 4 != 0} {
        error "program must be a nonempty flat binary of at most $bank_bytes bytes, a multiple of four"
    }
    append program [string repeat "\x13\x00\x00\x00" [expr {($bank_bytes - $size) / 4}]]
    set data ""
    if {$count == 6} {set data [input_image $data_path]}
    set size [string length $data]
    if {$size > $bank_bytes} {error "data image must be at most $bank_bytes bytes"}
    append data [string repeat "\x00" [expr {$bank_bytes - $size}]]

    set output [file normalize $out_path]
    if {($output eq $repo_root || [string first "$repo_root/" $output] == 0)
        && [string first "$repo_root/outputs/" $output] != 0} {
        error "output must be under outputs/ or outside the repository: $output"
    }
    if {$output eq "" || ![file isdirectory [file dirname $output]]} {
        error "output parent directory does not exist: $out_path"
    }
    check_new_output $output
    run $mode $program $data $output
}

set loader_result [catch {::rv_loader::main {*}$argv} loader_message]
if {$::rv_loader::connected} {catch {disconnect}}
if {$loader_result} {puts stderr $loader_message}
exit [expr {$loader_result != 0}]
