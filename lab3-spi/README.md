# Лабораторна № 3. SPI Master на Verilog (варіант 6)

Повнодуплексний SPI Master: Mode 0 (CPOL = 0, CPHA = 0), 8 біт, MSB першим.
`F_sck = F_clk / (2 * CLK_DIV)`; за замовчуванням 50 МГц і `CLK_DIV = 25`, тобто 1 МГц.

| Файл | Призначення |
|---|---|
| `rtl/spi_tx.v` | передавач: FSM, дільник частоти, SCK, MOSI, SS_n |
| `rtl/spi_rx.v` | приймач: збирає байт із MISO |
| `rtl/spi_master.v` | верхній рівень |
| `tb/spi_master_tb.v` | самоперевірний тестбенч із моделлю SPI Slave |

## FSM передавача

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> TRANSFER: start = 1
    TRANSFER --> TRANSFER: tick і half_cnt < 16 / перемкнути SCK
    TRANSFER --> DONE: tick і half_cnt = 16
    DONE --> IDLE: tick / done = 1
```

Приймач окремого FSM не має: за імпульсом `sample` (наростання SCK) він зсуває MISO
у регістр і рахує біти; після восьмого оновлює `data_out` і піднімає `valid`.

## Запуск

Потрібен [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) (або Icarus Verilog).

```bash
./scripts/sim.sh                              # симуляція
python3 scripts/waves.py                      # осцилограми (потрібен matplotlib)
gtkwave build/spi_master.vcd tb/waves.gtkw    # перегляд у GTKWave
```

## Осцилограми

![GTKWave](docs/wave-gtkwave.png)
![Один кадр](docs/wave-frame.png)
![Чотири обміни](docs/wave-overview.png)
![Початок кадру](docs/wave-start.png)
