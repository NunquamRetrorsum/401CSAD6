// ============================================================================
// spi_master - верхній рівень: повнодуплексний SPI Master (Mode 0, 8 біт).
// За один кадр передає tx_data через MOSI і водночас приймає rx_data з MISO.
// ============================================================================
`default_nettype none

module spi_master #(
    parameter CLK_DIV = 25          // F_sck = F_clk / (2 * CLK_DIV)
) (
    input  wire       clk,          // системний такт
    input  wire       rst,          // синхронне скидання, активний рівень 1
    input  wire       start,        // запуск обміну
    input  wire [7:0] tx_data,      // байт для передачі
    output wire [7:0] rx_data,      // прийнятий байт
    output wire       rx_valid,     // імпульс: rx_data оновлено
    output wire       busy,         // йде обмін
    output wire       done,         // імпульс: обмін завершено
    output wire       sck,          // такт SPI
    output wire       mosi,         // Master -> Slave
    input  wire       miso,         // Slave -> Master
    output wire       ss_n          // вибір пристрою, активний 0
);

    wire frame_start;   // spi_tx -> spi_rx: початок кадру
    wire sample;        // spi_tx -> spi_rx: момент читання MISO

    spi_tx #(.CLK_DIV(CLK_DIV)) u_tx (
        .clk(clk), .rst(rst), .start(start), .data_in(tx_data),
        .busy(busy), .done(done),
        .frame_start(frame_start), .sample(sample),
        .sck(sck), .mosi(mosi), .ss_n(ss_n)
    );

    spi_rx u_rx (
        .clk(clk), .rst(rst),
        .frame_start(frame_start), .sample(sample), .miso(miso),
        .data_out(rx_data), .valid(rx_valid)
    );

endmodule

`default_nettype wire
