set_device GW1NR-LV9QN88PC6/I5 -name GW1NR-9C

# find all source files and add them
set source_files [glob src/*.v]
foreach source_file $source_files {
    add_file $source_file
}

# find all constraint files and add them
set constraint_files [glob constraints/*]
foreach constraint_file $constraint_files {
    add_file $constraint_file
}

set_option -top_module top
set_option -output_base_name bitstream
set_option -gen_posp 1
set_option -bit_format txt
set_option -use_mspi_as_gpio 1
set_option -place_option 2
set_option -route_option 2
set_option -retiming 1

# set_option -h

run all
