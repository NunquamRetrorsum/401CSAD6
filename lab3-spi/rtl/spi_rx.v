// ============================================================================
// spi_rx - приймач SPI Master: збирає байт із лінії MISO, MSB першим.
//
// Власного такту SCK не має: моменти читання (наростання SCK) вказує spi_tx
// імпульсами sample, тому обидва модулі працюють на одному clk.
// ============================================================================
`default_nettype none

module spi_rx (
    input  wire       clk,          // системний такт
    input  wire       rst,          // синхронне скидання, активний рівень 1
    input  wire       frame_start,  // початок кадру: обнулити лічильник бітів
    input  wire       sample,       // прочитати MISO у цьому такті
    input  wire       miso,         // дані Slave -> Master
    output reg  [7:0] data_out,     // останній прийнятий байт
    output reg        valid         // імпульс в 1 такт: data_out оновлено
);

    reg [2:0] bit_cnt;   // номер біта в кадрі: 0 .. 7
    reg [6:0] shift;     // перші 7 прийнятих бітів; восьмий іде одразу в data_out

    always @(posedge clk) begin
        if (rst) begin
            bit_cnt  <= 3'd0;
            shift    <= 7'd0;
            data_out <= 8'h00;
            valid    <= 1'b0;
        end else begin
            valid <= 1'b0;                      // valid триває рівно один такт

            if (frame_start) begin
                bit_cnt <= 3'd0;
            end else if (sample) begin
                shift   <= {shift[5:0], miso};
                bit_cnt <= bit_cnt + 1'b1;
                if (bit_cnt == 3'd7) begin      // восьмий біт - байт готовий
                    data_out <= {shift, miso};
                    valid    <= 1'b1;
                end
            end
        end
    end

endmodule

`default_nettype wire
