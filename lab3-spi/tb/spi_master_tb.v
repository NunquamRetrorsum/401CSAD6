// ============================================================================
// spi_master_tb - самоперевірний тестбенч для spi_master (не синтезується).
//
// Містить незалежну модель зовнішнього SPI Slave (Mode 0) і перевіряє:
//   * Tx - байт, який slave зібрав із MOSI; Rx - байт, який master прочитав з MISO;
//   * 8 імпульсів SCK на кадр, період SCK, рівні в простої, стабільність MOSI;
//   * start під час busy ігнорується; скидання посеред кадру; прапорці в 1 такт.
// CLK_DIV можна змінити: iverilog -P spi_master_tb.CLK_DIV=1
// ============================================================================
`timescale 1ns / 1ps

module spi_master_tb;
    parameter CLK_DIV = 25;                 // 50 МГц / (2*25) = 1 МГц
    localparam real CLK_NS = 20.0;          // 50 МГц
    localparam real SCK_NS = CLK_NS * 2 * CLK_DIV;

    // --- Сигнали DUT ---
    reg        clk = 0, rst = 1, start = 0;
    reg  [7:0] tx_data = 8'h00;
    wire [7:0] rx_data;
    wire       rx_valid, busy, done, sck, mosi, ss_n;

    // --- Модель зовнішнього пристрою (SPI Slave, Mode 0) ---
    reg  [7:0] slave_tx = 8'h00;            // що slave поверне
    reg  [7:0] slave_rx = 8'h00;            // що slave прийняв
    reg  [7:0] slave_sh = 8'h00;
    wire       miso = ss_n ? 1'bz : slave_sh[7];

    always @(negedge ss_n) slave_sh = slave_tx;
    always @(posedge sck) if (!ss_n) slave_rx = {slave_rx[6:0], mosi};
    always @(negedge sck) if (!ss_n) slave_sh = {slave_sh[6:0], 1'b0};

    spi_master #(.CLK_DIV(CLK_DIV)) dut (
        .clk(clk), .rst(rst), .start(start), .tx_data(tx_data),
        .rx_data(rx_data), .rx_valid(rx_valid), .busy(busy), .done(done),
        .sck(sck), .mosi(mosi), .miso(miso), .ss_n(ss_n)
    );

    always #(CLK_NS / 2) clk = ~clk;

    // --- Облік результатів ---
    integer checks = 0, errors = 0;
    task check(input ok, input [8*36-1:0] what);
        begin
            checks = checks + 1;
            if (ok !== 1'b1) begin
                errors = errors + 1;
                $display("  FAIL: %0s (t = %0t)", what, $time);
            end
        end
    endtask

    // --- Монітори протоколу, працюють протягом усієї симуляції ---
    integer sck_edges = 0, valid_cnt = 0, done_cnt = 0;
    realtime last_rise = 0;
    always @(posedge sck) begin
        if (sck_edges > 0)
            check($realtime - last_rise == SCK_NS, "SCK period");
        last_rise = $realtime;
        sck_edges = sck_edges + 1;
    end
    // Останній біт має читатися рівно на восьмому наростанні SCK, а не пізніше
    always @(posedge rx_valid) begin
        #0.1 check(sck_edges == 8 && $realtime - last_rise < 1.0,
                   "MISO sampled on SCK rise");
    end
    always @(mosi) if (sck === 1'b1) check(1'b0, "MOSI changed while SCK = 1");
    always @(sck)  if (ss_n === 1'b1 && !rst) check(1'b0, "SCK toggled while SS_n = 1");
    always @(posedge clk) begin             // лічимо такти, а не фронти прапорців
        if (rx_valid) valid_cnt = valid_cnt + 1;
        if (done)     done_cnt  = done_cnt + 1;
    end

    // Один обмін: master шле m, slave водночас відповідає s.
    task transfer(input [7:0] m, input [7:0] s);
        integer e0;
        begin
            e0 = errors;
            sck_edges = 0; valid_cnt = 0; done_cnt = 0;
            slave_tx = s;
            @(negedge clk); tx_data = m; start = 1;
            @(negedge clk); start = 0;
            check(busy && !ss_n, "busy / SS_n after start");
            wait (!busy);
            @(negedge clk); @(negedge clk);
            check(slave_rx === m,          "Tx: byte on MOSI");
            check(rx_data  === s,          "Rx: byte from MISO");
            check(sck_edges == 8,          "8 SCK pulses");
            check(valid_cnt == 1,          "rx_valid is 1 clk");
            check(done_cnt == 1,           "done is 1 clk");
            check(ss_n && !sck,            "idle levels");
            $display("%0s  Tx: 0x%02h -> slave got 0x%02h | Rx: slave sent 0x%02h -> master got 0x%02h",
                     (errors == e0) ? "PASS" : "FAIL", m, slave_rx, s, rx_data);
        end
    endtask

    integer i;
    initial begin
        $timeformat(-6, 2, " us", 10);
        $dumpfile("build/spi_master.vcd");
        $dumpvars(0, spi_master_tb);
        $display("=== SPI Master, Mode 0, CLK_DIV = %0d, T_sck = %0.0f ns ===", CLK_DIV, SCK_NS);

        // 1. Скидання
        repeat (5) @(negedge clk);
        check(ss_n && !sck && !busy && !done && !rx_valid, "reset state");
        rst = 0;
        repeat (5) @(negedge clk);

        // 2. Основні байти (вони на осцилограмах)
        transfer(8'h55, 8'hA3);
        transfer(8'hA3, 8'h55);
        transfer(8'h00, 8'hFF);
        transfer(8'hFF, 8'h00);

        // 3. start посеред кадру не має зіпсувати обмін
        fork
            transfer(8'h3C, 8'hC5);
            begin
                repeat (4 * CLK_DIV) @(negedge clk);
                tx_data = 8'hFF;            // і нові дані теж ігноруються
                start = 1; @(negedge clk); start = 0;
            end
        join
        repeat (4 * CLK_DIV) @(negedge clk);
        check(!busy, "start ignored while busy");

        // 4. Скидання посеред кадру, далі звичайний обмін
        sck_edges = 0;                      // новий кадр для монітора періоду SCK
        @(negedge clk); tx_data = 8'hF0; start = 1;
        @(negedge clk); start = 0;
        repeat (7 * CLK_DIV) @(negedge clk);
        rst = 1; @(negedge clk);
        check(ss_n && !sck && !busy, "reset during frame");
        rst = 0;
        $display("%0s  reset during frame", (ss_n && !sck && !busy) ? "PASS" : "FAIL");
        repeat (2) @(negedge clk);
        transfer(8'h96, 8'h69);

        // 5. Псевдовипадкові байти
        for (i = 0; i < 20; i = i + 1) transfer($random, $random);

        $display("=== %0d checks, %0d errors: %0s ===", checks, errors,
                 (errors == 0) ? "ALL TESTS PASSED" : "TESTS FAILED");
        if (errors != 0) $fatal(1);
        $finish;
    end

    // Захист від зависання
    initial begin
        #5_000_000;
        $display("FAIL: timeout");
        $fatal(1);
    end
endmodule
