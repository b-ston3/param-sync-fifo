RTL       := rtl/sync_fifo.sv
TB        := tb/tb_sync_fifo.sv
TOP_RTL   := sync_fifo
TOP_TB    := tb_sync_fifo
BUILD_DIR := build

SEED   ?= 464367618
CYCLES ?= 1000
CONFIGS := 2:1 4:3 16:8 32:12

.PHONY: all lint synth test test-verilator test-icarus wave clean

all: lint synth test

lint:
	verilator --lint-only -Wall --top-module $(TOP_RTL) $(RTL)
	verible-verilog-lint $(RTL) $(TB)

synth:
	yosys -q -p "read_verilog -sv $(RTL); hierarchy -check -top $(TOP_RTL); proc; opt; check -assert"

test: test-verilator test-icarus

test-verilator:
	@set -eu; \
	for cfg in $(CONFIGS); do \
		depth=$${cfg%%:*}; width=$${cfg##*:}; \
		dir="$(BUILD_DIR)/verilator_$${depth}_$${width}"; \
		mkdir -p "$$dir"; \
		echo "[Verilator] FIFO_DEPTH=$$depth DATA_WIDTH=$$width"; \
		verilator --binary --timing --assert -Wall -Wno-fatal \
			-GFIFO_DEPTH=$$depth -GDATA_WIDTH=$$width \
			--top-module $(TOP_TB) -Mdir "$$dir" $(RTL) $(TB) >/dev/null; \
		"$$dir/V$(TOP_TB)" +seed=$(SEED) +cycles=$(CYCLES); \
	done

test-icarus:
	@set -eu; \
	mkdir -p $(BUILD_DIR)/icarus; \
	for cfg in $(CONFIGS); do \
		depth=$${cfg%%:*}; width=$${cfg##*:}; \
		echo "[Icarus] FIFO_DEPTH=$$depth DATA_WIDTH=$$width"; \
		iverilog -g2012 -s $(TOP_TB) \
			-P$(TOP_TB).FIFO_DEPTH=$$depth -P$(TOP_TB).DATA_WIDTH=$$width \
			-o "$(BUILD_DIR)/icarus/tb.vvp" $(RTL) $(TB); \
		vvp "$(BUILD_DIR)/icarus/tb.vvp" +seed=$(SEED) +cycles=$(CYCLES); \
	done

wave:
	mkdir -p $(BUILD_DIR)/wave
	verilator --binary --timing --assert --trace -Wno-fatal \
		--top-module $(TOP_TB) -Mdir $(BUILD_DIR)/wave $(RTL) $(TB) >/dev/null
	cd $(BUILD_DIR)/wave && ./V$(TOP_TB) +dump=1 +seed=$(SEED) +cycles=100
	GDK_BACKEND=x11 gtkwave $(BUILD_DIR)/wave/fifo.vcd &

clean:
	rm -rf $(BUILD_DIR) *.vcd
