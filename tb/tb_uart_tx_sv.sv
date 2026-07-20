`timescale 1ns / 1ps

interface uart_tx_interface;
    logic       clk;
    logic       rst;
    logic       tx_start;
    logic [7:0] tx_data;
    logic       b_tick;
    logic       tx_busy;
    logic       tx;
endinterface

class transaction;
    rand bit       tx_start;
    rand bit [7:0] tx_data;
    bit            tx_busy;
    bit            tx;
    bit      [7:0] compare_data;

    function debug_print(string name);
        $display("%t : [%s] tx_data =%d, tx_start = %d, tx_busy = %d", $time,
                 name, tx_data, tx_start, tx_busy);
    endfunction

endclass

class generator;
    transaction tr;
    mailbox #(transaction) gen2drv_mailbox;
    mailbox #(bit [7:0]) gen2scb_mailbox;
    event event_gen_next;

    function new(mailbox#(transaction) gen2drv_mailbox,
                 mailbox#(bit [7:0]) gen2scb_mailbox, event event_gen_next);
        this.gen2drv_mailbox = gen2drv_mailbox;
        this.event_gen_next  = event_gen_next;
        this.gen2scb_mailbox = gen2scb_mailbox;
    endfunction

    task run(int count);
        repeat (count) begin
            tr = new();
            tr.randomize();
            gen2drv_mailbox.put(tr);
            tr.debug_print("GEN");
            gen2scb_mailbox.put(tr.tx_data);
            @event_gen_next;
        end
    endtask
endclass

class driver;
    transaction tr;
    mailbox #(transaction) gen2drv_mailbox;
    virtual uart_tx_interface uart_tx_vif;

    function new(mailbox#(transaction) gen2drv_mailbox,
                 virtual uart_tx_interface uart_tx_vif);
        this.gen2drv_mailbox = gen2drv_mailbox;
        this.uart_tx_vif = uart_tx_vif;
    endfunction

    task preset();
        uart_tx_vif.rst = 1;
        uart_tx_vif.tx_start = 0;
        @(posedge uart_tx_vif.clk);
        @(posedge uart_tx_vif.clk);
        uart_tx_vif.rst = 0;
    endtask

    task run();
        forever begin
            gen2drv_mailbox.get(tr);
            tr.debug_print("DRV");
            wait(uart_tx_vif.tx_busy == 1'b0);
            @(posedge uart_tx_vif.clk);
            @(posedge uart_tx_vif.clk);
            uart_tx_vif.tx_data  = tr.tx_data;
            uart_tx_vif.tx_start = 1;
            @(posedge uart_tx_vif.b_tick);
            uart_tx_vif.tx_start = 0;
        end
    endtask
endclass

class monitor;
    transaction tr;
    mailbox #(transaction) mon2scb_mailbox;
    virtual uart_tx_interface uart_tx_vif;
    int i;

    function new(mailbox#(transaction) mon2scb_mailbox,
                 virtual uart_tx_interface uart_tx_vif);
        this.mon2scb_mailbox = mon2scb_mailbox;
        this.uart_tx_vif = uart_tx_vif;
    endfunction

    task run();
        forever begin
            @(negedge uart_tx_vif.tx);
            tr = new();
            tr.tx_start = uart_tx_vif.tx_start;
            tr.tx_busy = uart_tx_vif.tx_busy;
            tr.tx_data = uart_tx_vif.tx_data;
            
            // start bit 구간(16틱)을 지나 첫 데이터 bit 구간에 진입한 뒤 샘플링한다.
            // DUT와 monitor가 동일한 b_tick을 공유하므로 bit 구간 내 어느 시점에서
            // 읽어도 값은 안정적이다. (16틱 이하로 줄이면 start bit 구간에서 샘플링되어 fail)
            repeat(17) @(posedge uart_tx_vif.b_tick);

            for (int i = 0; i < 8; i++) begin
                tr.compare_data[i] = uart_tx_vif.tx;
                repeat(16) @(posedge uart_tx_vif.b_tick);
            end

            mon2scb_mailbox.put(tr);
            tr.debug_print("MON");
        end
    endtask
endclass

class scoreboard;
    transaction tr;
    mailbox #(transaction) mon2scb_mailbox;
    mailbox #(bit [7:0]) gen2scb_mailbox;
    event event_gen_next;
    int total_cnt = 0, pass_cnt = 0, fail_cnt = 0;

    function new(mailbox#(transaction) mon2scb_mailbox,
                 mailbox#(bit [7:0]) gen2scb_mailbox, event event_gen_next);
        this.mon2scb_mailbox = mon2scb_mailbox;
        this.event_gen_next  = event_gen_next;
        this.gen2scb_mailbox = gen2scb_mailbox;
    endfunction

    task run();
        forever begin
            mon2scb_mailbox.get(tr);
            gen2scb_mailbox.get(tr.tx_data);
            total_cnt++;
            //tr.debug_print("SCB");
            if (tr.compare_data == tr.tx_data) begin
                pass_cnt++;
                $display("%t : [SCB] PASS ! tx_data =%d, tx_start=%d, compare data = %d", $time,
                         tr.tx_data, tr.tx_start, tr.compare_data);
            end else begin
                fail_cnt++;
                $display("%t : [SCB] FAIL ! tx_data =%d, tx_start=%d, compare data = %d", $time,
                         tr.tx_data, tr.tx_start, tr.compare_data);
            end
            ->event_gen_next;
        end
    endtask
endclass


class environment;

    generator gen;
    driver drv;
    monitor mon;
    scoreboard scb;

    mailbox #(transaction) gen2drv_mailbox;
    mailbox #(transaction) mon2scb_mailbox;
    mailbox #(bit [7:0]) gen2scb_mailbox;
    event event_gen_next;
    virtual uart_tx_interface uart_tx_vif;
    int run_count;

    function new(virtual uart_tx_interface uart_tx_vif);
        gen2drv_mailbox = new();
        mon2scb_mailbox = new();
        gen2scb_mailbox = new();
        gen = new(gen2drv_mailbox, gen2scb_mailbox, event_gen_next);
        drv = new(gen2drv_mailbox, uart_tx_vif);
        mon = new(mon2scb_mailbox, uart_tx_vif);
        scb = new(mon2scb_mailbox, gen2scb_mailbox, event_gen_next);

        this.uart_tx_vif = uart_tx_vif;
    endfunction

    task run();
        //reset test by assertion
        drv.preset();

        fork
            gen.run(100);
            drv.run();
            mon.run();
            scb.run();
        join_any
        //#20;
        //#3_000_000;
        $display("env run task end");
        $display("________________________");
        $display("**UART_TX Verification**");
        $display("** total test num =%3d**", scb.total_cnt);
        $display("** Pass test num = %2d**", scb.pass_cnt);
        $display("** Fail test num = %2d**", scb.fail_cnt);
        $display("________________________");
        $stop;
    endtask
endclass


module tb_uart_tx_sv ();

    uart_tx_interface uart_tx_if ();
    environment env;

    uart_tx U_UART_TX (
        .clk(uart_tx_if.clk),
        .rst(uart_tx_if.rst),
        .tx_start(uart_tx_if.tx_start),
        .tx_data(uart_tx_if.tx_data),
        .b_tick(uart_tx_if.b_tick),
        .tx_busy(uart_tx_if.tx_busy),
        .tx(uart_tx_if.tx)
    );

    baud_tick_gen U_BAUD_TICK_GEN (
        .clk(uart_tx_if.clk),
        .rst(uart_tx_if.rst),
        .o_b_tick(uart_tx_if.b_tick)
    );

    always #5 uart_tx_if.clk = ~uart_tx_if.clk;
    initial begin
        uart_tx_if.clk = 0;
        env = new(uart_tx_if);
        env.run();
    end

endmodule
