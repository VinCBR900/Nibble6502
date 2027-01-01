# Makefile -- build the 2716 images and the Verilog ROM, 2148 / 6502A board
# Version : 3.0
# Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
# https://github.com/VinCBR900/Nibble6502
# Usage   : make          pbasic.bin, test.bin, ../verilog_2148/rom_init.vh
#           make test     also run the checks (needs py65 and Icarus Verilog)
#           asm65c02.c is fetched from the 65c02-Tiny-BASIC repository once.
# History : 1.0  2026-12-30  First release.
#           1.1  2026-12-31  Copyright, licence and repository URL added.
#           3.0  2027-01-01  Copy for the 2148 / 6502A board.
CC      ?= cc
ASM      = tools/asm65c02
ASM_URL  = https://raw.githubusercontent.com/VinCBR900/65c02-Tiny-BASIC/main/tools/asm65c02.c
RANGE    = -r '$$F800-$$FFFF' -NoList

all: pbasic.bin test.bin ../verilog_2148/rom_init.vh

tools/asm65c02.c:
	mkdir -p tools
	curl -fsSL -o $@ $(ASM_URL)

$(ASM): tools/asm65c02.c
	$(CC) -O2 -w -DASM65C02_MAIN -o $@ $<

pbasic.bin: pBASIC65c02.asm board.asm serial.asm demo.asm $(ASM)
	$(ASM) pBASIC65c02.asm -o $@ $(RANGE)

test.bin: test.asm serial.asm $(ASM)
	$(ASM) test.asm -o $@ $(RANGE)

../verilog_2148/rom_init.vh: pbasic.bin ../verilog_2148/mkrom.py
	python3 ../verilog_2148/mkrom.py pbasic.bin $@

test: all
	python3 verify.py
	python3 test_basic.py
	python3 ../verilog_2148/test/test_board.py

.PHONY: all test
