`timescale 1ns / 1ps

module uart_ascii_top (
    input        clk,
    input        rst,
    input        rx,

    output [7:0] rx_data,
    output       rx_done,
    output       fifo_empty,
    output       fifo_full,

    output [7:0] ascii_char,
    output       printable,
    output       decode_valid,
    output       char_valid,
    output       command_valid,

    output       signal_U,
    output       signal_D,
    output       signal_R,
    output       signal_L,
    output       signal_T,
    output       signal_S,
    output       signal_C,
    output       signal_M
);

    wire       w_b_tick;
    wire [7:0] w_fifo_pop_data;
    wire       w_fifo_pop;

    assign w_fifo_pop = ~fifo_empty;

    baud_tick_gen U_BAUD_TICK_GEN (
        .clk     (clk),
        .rst     (rst),
        .o_b_tick(w_b_tick)
    );

    uart_rx U_UART_RX (
        .clk    (clk),
        .rst    (rst),
        .b_tick (w_b_tick),
        .rx     (rx),
        .rx_data(rx_data),
        .rx_done(rx_done)
    );

    fifo_sv U_RX_FIFO (
        .clk      (clk),
        .rst      (rst),
        .push_data(rx_data),
        .push     (rx_done),
        .pop      (w_fifo_pop),
        .pop_data (w_fifo_pop_data),
        .full     (fifo_full),
        .empty    (fifo_empty)
    );

    ascii_decoder U_ASCII_DECODER (
        .clk            (clk),
        .rst            (rst),
        .i_valid        (w_fifo_pop),
        .i_ascii_decoder(w_fifo_pop_data),
        .ascii_char     (ascii_char),
        .printable      (printable),
        .decode_valid   (decode_valid),
        .char_valid     (char_valid),
        .command_valid  (command_valid),
        .signal_U       (signal_U),
        .signal_D       (signal_D),
        .signal_R       (signal_R),
        .signal_L       (signal_L),
        .signal_T       (signal_T),
        .signal_S       (signal_S),
        .signal_C       (signal_C),
        .signal_M       (signal_M)
    );

endmodule
