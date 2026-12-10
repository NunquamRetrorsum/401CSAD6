// ============================================================================
// spi_tx - передавач SPI Master, Mode 0 (CPOL = 0, CPHA = 0), 8 біт, MSB першим.
//
// Формує SS_n, SCK і MOSI. Дані на MOSI змінюються по спаду SCK, а пристрій на
// іншому кінці лінії читає їх по наростанню.
// Частота: F_sck = F_clk / (2 * CLK_DIV). Для 50 МГц і CLK_DIV = 25 це 1 МГц.
// ============================================================================
`default_nettype none

module spi_tx #(
    parameter CLK_DIV = 25          // тактів clk на пів періоду SCK (>= 1)
) (
    input  wire       clk,          // системний такт
    input  wire       rst,          // синхронне скидання, активний рівень 1
    input  wire       start,        // запуск передачі; діє лише при busy = 0
    input  wire [7:0] data_in,      // байт для передачі, фіксується за start
    output wire       busy,         // 1 - йде обмін, start ігнорується
    output reg        done,         // імпульс в 1 такт: обмін завершено
    output wire       frame_start,  // імпульс в 1 такт: кадр почався (для spi_rx)
    output wire       sample,       // імпульс в 1 такт: момент читання MISO (для spi_rx)
    output reg        sck,          // такт SPI, у простої 0
    output wire       mosi,         // дані Master -> Slave
    output reg        ss_n          // вибір пристрою, активний рівень 0
);

    // --- Стани FSM ----------------------------------------------------------
    localparam [1:0] IDLE     = 2'd0,   // чекаємо start, SS_n = 1
                     TRANSFER = 2'd1,   // SS_n = 0, 8 тактів SCK
                     DONE     = 2'd2;   // SS_n = 1, пауза пів періоду SCK

    // Кадр складається з 17 пів періодів SCK: 8 пар "низький + високий" і ще один
    // низький, щоб SS_n піднявся не одночасно з останнім спадом SCK.
    localparam [4:0] LAST_HALF = 5'd16;

    // Розрядність дільника; для CLK_DIV = 1 $clog2 дає 0, тому беремо мінімум 1.
    localparam DIV_W = (CLK_DIV > 1) ? $clog2(CLK_DIV) : 1;
    localparam [DIV_W-1:0] DIV_MAX = CLK_DIV - 1;

    // --- Регістри -----------------------------------------------------------
    reg [1:0]       state;      // поточний стан FSM
    reg [DIV_W-1:0] div_cnt;    // дільник частоти: 0 .. CLK_DIV-1
    reg [4:0]       half_cnt;   // номер пів періоду SCK: 0 .. 16
    reg [7:0]       shift;      // зсувний регістр, старший біт іде на MOSI

    // Кінець поточного пів періоду SCK
    wire tick = (div_cnt == DIV_MAX);

    assign busy        = (state != IDLE);
    assign mosi        = shift[7];
    assign frame_start = (state == IDLE) && start;
    // Парний пів період - низький, у його кінці SCK наростає: тут читаємо MISO.
    assign sample      = (state == TRANSFER) && tick && !half_cnt[0]
                         && (half_cnt != LAST_HALF);

    always @(posedge clk) begin
        if (rst) begin
            state    <= IDLE;
            div_cnt  <= 0;
            half_cnt <= 0;
            shift    <= 8'h00;
            sck      <= 1'b0;
            ss_n     <= 1'b1;
            done     <= 1'b0;
        end else begin
            done <= 1'b0;                       // done триває рівно один такт

            case (state)
                // IDLE -> TRANSFER: за start фіксуємо байт і активуємо SS_n
                IDLE: begin
                    div_cnt  <= 0;
                    half_cnt <= 0;
                    if (start) begin
                        shift <= data_in;       // MSB одразу з'являється на MOSI
                        ss_n  <= 1'b0;
                        state <= TRANSFER;
                    end
                end

                // TRANSFER -> DONE: після 17 пів періодів SCK
                TRANSFER: begin
                    if (tick) begin
                        div_cnt <= 0;
                        if (half_cnt == LAST_HALF) begin
                            ss_n  <= 1'b1;
                            state <= DONE;
                        end else begin
                            half_cnt <= half_cnt + 1'b1;
                            sck      <= ~sck;
                            // Непарний пів період - високий, у його кінці SCK
                            // спадає: виставляємо наступний біт (крім останнього).
                            if (half_cnt[0] && half_cnt != LAST_HALF - 1'b1)
                                shift <= {shift[6:0], 1'b0};
                        end
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end

                // DONE -> IDLE: мінімальна пауза SS_n = 1 між кадрами
                DONE: begin
                    if (tick) begin
                        div_cnt <= 0;
                        done    <= 1'b1;
                        state   <= IDLE;
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end

                // Недосяжний код стану: безпечно повертаємося в простій
                default: begin
                    sck   <= 1'b0;
                    ss_n  <= 1'b1;
                    state <= IDLE;
                end
            endcase
        end
    end

endmodule

`default_nettype wire
