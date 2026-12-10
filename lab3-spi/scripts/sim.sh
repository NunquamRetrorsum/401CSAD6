#!/usr/bin/env bash
# Симуляція. Потрібен Icarus Verilog. Параметр: CLK_DIV (за замовчуванням 25).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
iverilog -g2012 -Wall -Wno-timescale -s spi_master_tb -P "spi_master_tb.CLK_DIV=${1:-25}" \
    -o build/spi_master_tb rtl/*.v tb/spi_master_tb.v
vvp build/spi_master_tb
