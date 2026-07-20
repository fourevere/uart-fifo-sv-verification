`timescale 1ns / 1ps

interface uart_interface;
    logic       clk;
    logic       rst;
    logic       rx;
    logic [7:0] rx_data;
    logic       rx_done;
    logic       b_tick;
endinterface

class transaction;
    rand bit [7:0] send_data;
    bit      [7:0] rx_data;
    bit            rx_done;

    function debug_print(string name);
        $display("%t : [%s] send_data = %d, rx_data =%d, rx_done = %d", $time, name, send_data, rx_data,
                 rx_done);
    endfunction

endclass

class generator;
    transaction tr;
    //transaction tr_send;
    mailbox #(transaction) gen2drv_mailbox;
    //mailbox #(bit [7:0]) gen2scb_mailbox;
    event event_gen_next;

    function new(mailbox#(transaction) gen2drv_mailbox,
                 event event_gen_next);
        this.gen2drv_mailbox = gen2drv_mailbox;
        this.event_gen_next  = event_gen_next;
        
    endfunction

    task run(int count);
        repeat (count) begin
            tr = new();
            tr.randomize();
            gen2drv_mailbox.put(tr);
            //tr_send = new();
            //tr_send.send_data = tr.send_data;
            
            tr.debug_print("GEN");
            @event_gen_next;
        end
    endtask
endclass

class driver;
    transaction tr;
    //transaction tr_send;
    mailbox #(transaction) gen2drv_mailbox;
    virtual uart_interface uart_vif;
    mailbox#(bit [7:0]) gen2scb_mailbox;
    int i;

    function new(mailbox#(transaction) gen2drv_mailbox,
                 mailbox#(bit [7:0]) gen2scb_mailbox, virtual uart_interface uart_vif);
        this.gen2drv_mailbox = gen2drv_mailbox;
        this.uart_vif = uart_vif;
        this.gen2scb_mailbox = gen2scb_mailbox;
    endfunction

    task preset();
        uart_vif.rst = 1;
        uart_vif.rx  = 1;
        @(posedge uart_vif.clk);
        @(posedge uart_vif.clk);
        uart_vif.rst = 0;
    endtask

    task SENDER_UART_RX(bit [7:0] send_data);
        begin
            uart_vif.rx = 0;
            repeat(16) @(posedge uart_vif.b_tick);
            //data bit
            for (i = 0; i < 8; i = i + 1) begin
                //rx, send_data[0]~[7]
                uart_vif.rx = send_data[i];
                repeat(16) @(posedge uart_vif.b_tick);
            end
            //stop bit
            uart_vif.rx = 1;
            repeat(16) @(posedge uart_vif.b_tick);
        end
    endtask

    task run();
        forever begin
            gen2drv_mailbox.get(tr);
            tr.debug_print("DRV");
            @(posedge uart_vif.b_tick);
            #1;
            //SENDER_UART_RX(tr_send.send_data);
            SENDER_UART_RX(tr.send_data);
            gen2scb_mailbox.put(tr.send_data);
            //uart_vif.rx = tr.rx;
        end
    endtask
endclass

class monitor;
    transaction tr;
    mailbox #(transaction) mon2scb_mailbox;
    virtual uart_interface uart_vif;
    function new(mailbox#(transaction) mon2scb_mailbox,
                 virtual uart_interface uart_vif);
        this.mon2scb_mailbox = mon2scb_mailbox;
        this.uart_vif = uart_vif;
    endfunction

    task run();
        forever begin
            @(negedge uart_vif.clk);
            @(uart_vif.rx_done);
            tr = new();
            //tr.rx = uart_vif.rx;
            tr.rx_data = uart_vif.rx_data;
            tr.rx_done = uart_vif.rx_done;
            mon2scb_mailbox.put(tr);
            tr.debug_print("MON");
            wait(uart_vif.rx_done == 1'b0);
        end
    endtask
endclass

class scoreboard;
    transaction tr;
    transaction tr_send;
    mailbox #(transaction) mon2scb_mailbox;
    mailbox #(bit [7:0]) gen2scb_mailbox;
    event event_gen_next;
    int total_cnt = 0, pass_cnt = 0, fail_cnt = 0;
    bit [7:0] compare_data;

    function new(mailbox#(transaction) mon2scb_mailbox,
                 mailbox#(bit [7:0]) gen2scb_mailbox, event event_gen_next);
        this.mon2scb_mailbox = mon2scb_mailbox;
        this.event_gen_next  = event_gen_next;
        this.gen2scb_mailbox = gen2scb_mailbox;
    endfunction

    task run();
        forever begin
            mon2scb_mailbox.get(tr);
            //gen2scb_mailbox.get(tr_send);
            gen2scb_mailbox.get(tr.send_data);
            total_cnt++;
            //tr.debug_print("SCB");
            if (tr.send_data == tr.rx_data) begin
                pass_cnt++;
                $display("%t : [SCB] PASS !", $time);
            end else begin
                fail_cnt++;
                $display("%t : [SCB] FAIL ! rx_data =%d, send_data=%d",
                 $time, tr.rx_data, tr.send_data);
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
    virtual uart_interface uart_vif;
    int run_count;

    function new(virtual uart_interface uart_vif);
        gen2drv_mailbox = new();
        mon2scb_mailbox = new();
        gen2scb_mailbox = new();
        //gen = new(gen2drv_mailbox, gen2scb_mailbox, event_gen_next);
        gen = new(gen2drv_mailbox,  event_gen_next);
        drv = new(gen2drv_mailbox, gen2scb_mailbox, uart_vif);
        mon = new(mon2scb_mailbox, uart_vif);
        //scb = new(mon2scb_mailbox, gen2scb_mailbox, event_gen_next);
        scb = new(mon2scb_mailbox, gen2scb_mailbox, event_gen_next);

        this.uart_vif = uart_vif;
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
        $display("**UART_RX Verification**");
        $display("** total test num =%3d**", scb.total_cnt);
        $display("** Pass test num = %2d**", scb.pass_cnt);
        $display("** Fail test num = %2d**", scb.fail_cnt);
        $display("________________________");
        $stop;
    endtask
endclass


module tb_uart_rx_sv ();

    uart_interface uart_if ();
    environment env;

    uart_rx U_UART_RX (
        .clk(uart_if.clk),
        .rst(uart_if.rst),
        .rx(uart_if.rx),
        .b_tick(uart_if.b_tick),
        .rx_data(uart_if.rx_data),
        .rx_done(uart_if.rx_done)
    );

    baud_tick_gen U_BAUD_TICK_GEN (
        .clk(uart_if.clk),
        .rst(uart_if.rst),
        .o_b_tick(uart_if.b_tick)
    );


    always #5 uart_if.clk = ~uart_if.clk;
    initial begin
        uart_if.clk = 0;
        env = new(uart_if);
        env.run();
    end

endmodule
