IVERILOG ?= iverilog
VVP ?= vvp
PYTHON ?= python3

V1 := rtl/v1
EXAMPLE := examples/factorial
SOURCES := $(sort $(wildcard $(V1)/*.v)) rtl/sim/sram.v $(EXAMPLE)/tb.sv
SIM := build/factorial.vvp

.PHONY: demo demo-v2 original rewritten verify-images clean
demo: original rewritten

demo-v2:
	$(PYTHON) fpga-demo/run.py

original: $(SIM)
	$(VVP) $(SIM) +IMAGE=$(EXAMPLE)/original.hex +BYTES=$$(wc -w < $(EXAMPLE)/original.hex | tr -d ' ') +RESULT_GLOBAL=0

rewritten: $(SIM)
	$(VVP) $(SIM) +IMAGE=$(EXAMPLE)/rewritten.hex +BYTES=$$(wc -w < $(EXAMPLE)/rewritten.hex | tr -d ' ') +RESULT_GLOBAL=4

$(SIM): $(V1)/wasm_defines.vh $(SOURCES) | build
	$(IVERILOG) -g2012 -DASIC -I$(V1) -s tb_factorial -o $@ $(V1)/wasm_defines.vh $(SOURCES)

build:
	mkdir -p $@

verify-images:
	$(PYTHON) $(EXAMPLE)/check_images.py

clean:
	$(RM) -r build
