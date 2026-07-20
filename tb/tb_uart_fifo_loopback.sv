`timescale 1ns / 1ps

interface uart_fifo_interface;
    logic clk;
    logic rst;
    logic rx;
    logic tx;
endinterface

class transaction;
    rand bit [7:0] send_data;
    rand bit       rx;
    bit            tx;
    bit      [7:0] compare_data;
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
            //tr.debug_print("GEN");
            gen2scb_mailbox.put(tr.send_data);
            @event_gen_next;
        end
    endtask
endclass

class driver;
    transaction tr;
    mailbox #(transaction) gen2drv_mailbox;
    virtual uart_fifo_interface uart_fifo_vif;


    parameter BAUD_PERIOD = (100_000_000 / 9600) * 10;
    int i;

    function new(mailbox#(transaction) gen2drv_mailbox,
                 virtual uart_fifo_interface uart_fifo_vif);
        this.gen2drv_mailbox = gen2drv_mailbox;
        this.uart_fifo_vif   = uart_fifo_vif;
    endfunction

    task preset();
        uart_fifo_vif.rst = 1;
        uart_fifo_vif.rx  = 1;
        @(posedge uart_fifo_vif.clk);
        @(posedge uart_fifo_vif.clk);
        uart_fifo_vif.rst = 0;
    endtask

    task SENDER_UART(bit [7:0] send_data);
        begin
            uart_fifo_vif.rx = 0;
            //start bit
            #(BAUD_PERIOD);
            //data bit
            for (i = 0; i < 8; i = i + 1) begin
                //rx, send_data[0]~[7]
                uart_fifo_vif.rx = send_data[i];
                #(BAUD_PERIOD);
            end
            //stop bit
            uart_fifo_vif.rx = 1;
            #(BAUD_PERIOD);
        end
    endtask

    task run();
        forever begin
            gen2drv_mailbox.get(tr);
            //tr.debug_print("DRV");
            SENDER_UART(tr.send_data);
        end
    endtask
endclass

class monitor;
    transaction tr;
    mailbox #(transaction) mon2scb_mailbox;
    virtual uart_fifo_interface uart_fifo_vif;
    parameter BAUD_PERIOD = (100_000_000 / 9600) * 10;
    int i;

    function new(mailbox#(transaction) mon2scb_mailbox,
                 virtual uart_fifo_interface uart_fifo_vif);
        this.mon2scb_mailbox = mon2scb_mailbox;
        this.uart_fifo_vif   = uart_fifo_vif;
    endfunction

    task run();
        forever begin
            @(negedge uart_fifo_vif.tx);
            tr = new();
            tr.rx = uart_fifo_vif.rx;
            tr.tx = uart_fifo_vif.tx;
            //#(BAUD_PERIOD);   여긴가?
            #(BAUD_PERIOD + BAUD_PERIOD / 2);
            for (int i = 0; i < 8; i++) begin
                tr.compare_data[i] = uart_fifo_vif.tx;
                #(BAUD_PERIOD);
            end
            //#(BAUD_PERIOD);   여긴가? 둘중하나인듯

            mon2scb_mailbox.put(tr);
            //tr.debug_print("MON");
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
            gen2scb_mailbox.get(tr.send_data);
            total_cnt++;
            //tr.debug_print("SCB");
            if (tr.compare_data == tr.send_data) begin
                pass_cnt++;
                $display("%t : [SCB] PASS ! compare data = %d, send_data = %d",
                         $time, tr.compare_data, tr.send_data);
            end else begin
                fail_cnt++;
                $display("%t : [SCB] FAIL ! compare data = %d, send_data = %d",
                         $time, tr.compare_data, tr.send_data);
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
    virtual uart_fifo_interface uart_fifo_vif;
    int run_count;

    function new(virtual uart_fifo_interface uart_fifo_vif);
        gen2drv_mailbox = new();
        mon2scb_mailbox = new();
        gen2scb_mailbox = new();
        gen = new(gen2drv_mailbox, gen2scb_mailbox, event_gen_next);
        drv = new(gen2drv_mailbox, uart_fifo_vif);
        mon = new(mon2scb_mailbox, uart_fifo_vif);
        scb = new(mon2scb_mailbox, gen2scb_mailbox, event_gen_next);

        this.uart_fifo_vif = uart_fifo_vif;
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
        #3_000_000;
        $display("env run task end");
        $display("________________________");
        $display("**UART_FIFO_LOOPBACK Verification**");
        $display("** total test num =%3d**", scb.total_cnt);
        $display("** Pass test num = %2d**", scb.pass_cnt);
        $display("** Fail test num = %2d**", scb.fail_cnt);
        $display("________________________");
        $stop;
    endtask
endclass


module tb_uart_fifo_loopback ();

    uart_fifo_interface uart_fifo_if ();
    environment env;

    uart_fifo_loopback U_UART_FIFO (
        .clk(uart_fifo_if.clk),
        .rst(uart_fifo_if.rst),
        .rx (uart_fifo_if.rx),
        .tx (uart_fifo_if.tx)
    );

    always #5 uart_fifo_if.clk = ~uart_fifo_if.clk;
    initial begin
        uart_fifo_if.clk = 0;
        env = new(uart_fifo_if);
        env.run();
    end

endmodule
