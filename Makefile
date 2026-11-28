IVERILOG ?= iverilog
VVP ?= vvp
PYTHON ?= python3

V1 := rtl/v1
EXAMPLE := examples/factorial
SOURCES := $(sort $(wildcard $(V1)/*.v)) rtl/sim/sram.v $(EXAMPLE)/tb.sv
SIM := build/factorial.vvp

# The post-tapeout build replaces only the modules present in rtl/v1-revised.
REVISED_RTL := $(addprefix rtl/v1-revised/,ControlStack.v CtrlUnit.v WASM_TOP.v)
REVISED_SOURCES := $(filter-out $(addprefix $(V1)/,$(notdir $(REVISED_RTL))),$(SOURCES)) $(REVISED_RTL)
REVISED_SIM := build/v1-corrected.vvp
RETURN_MONITOR := evidence/v1-corrections/return_monitor.sv

.PHONY: demo demo-v2 check-v1-corrected original rewritten verify-images clean
demo: original rewritten

check-v1-corrected: $(REVISED_SIM)
	$(PYTHON) evidence/v1-corrections/check_returns.py --rtl $(REVISED_SIM)
	$(PYTHON) evidence/v1-corrections/check_unsigned_ge.py --rtl $(REVISED_SIM)

$(REVISED_SIM): $(V1)/wasm_defines.vh $(REVISED_SOURCES) $(RETURN_MONITOR) | build
	$(IVERILOG) -g2012 -DASIC -I$(V1) -s tb_v1_corrected -o $@ $(V1)/wasm_defines.vh $(REVISED_SOURCES) $(RETURN_MONITOR)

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
