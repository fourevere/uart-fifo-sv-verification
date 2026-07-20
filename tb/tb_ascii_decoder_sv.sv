`timescale 1ns / 1ps

interface ascii_interface;
    logic       clk;
    logic       rst;
    logic       i_valid;
    logic [7:0] i_ascii_decoder;

    logic [7:0] ascii_char;
    logic       printable;
    logic       decode_valid;
    logic       char_valid;
    logic       command_valid;

    logic       signal_U;
    logic       signal_D;
    logic       signal_R;
    logic       signal_L;
    logic       signal_T;
    logic       signal_S;
    logic       signal_C;
    logic       signal_M;
endinterface

class transaction;
    rand bit [7:0] i_ascii_decoder;

    bit [7:0] ascii_char;
    bit       printable;
    bit       decode_valid;
    bit       char_valid;
    bit       command_valid;

    bit       signal_U;
    bit       signal_D;
    bit       signal_R;
    bit       signal_L;
    bit       signal_T;
    bit       signal_S;
    bit       signal_C;
    bit       signal_M;


    constraint c_ascii {
        i_ascii_decoder dist {
            [8'h20:8'h7E] := 70,  
            [8'h00:8'h1F] := 15,  
            8'h7F         :=  5,  
            [8'h80:8'hFF] := 10   
        };
    }

    function void debug_print(string tag);
        $display("%t : [%s] in=0x%02h char=0x%02h printable=%0d UDRLTSCM=%0d%0d%0d%0d%0d%0d%0d%0d",
                 $time, tag, i_ascii_decoder, ascii_char, printable,
                 signal_U, signal_D, signal_R, signal_L, signal_T, signal_S, signal_C, signal_M);
    endfunction
endclass

class generator;
    transaction tr;
    mailbox #(transaction) gen2drv_mailbox;
    mailbox #(transaction) gen2scb_mailbox;
    event event_gen_next;

    function new(mailbox #(transaction) gen2drv_mailbox,
                 mailbox #(transaction) gen2scb_mailbox,
                 event event_gen_next);
        this.gen2drv_mailbox = gen2drv_mailbox;
        this.gen2scb_mailbox = gen2scb_mailbox;
        this.event_gen_next  = event_gen_next;
    endfunction

    task send_directed(input bit [7:0] data);
        tr = new();
        tr.i_ascii_decoder = data;
        gen2drv_mailbox.put(tr);
        gen2scb_mailbox.put(tr);
        @event_gen_next;
    endtask

    task run(int count);
        int directed_cnt;
        directed_cnt = 0;


        send_directed(8'h55); directed_cnt++; // U
        send_directed(8'h75); directed_cnt++; // u
        send_directed(8'h44); directed_cnt++; // D
        send_directed(8'h64); directed_cnt++; // d
        send_directed(8'h52); directed_cnt++; // R
        send_directed(8'h72); directed_cnt++; // r
        send_directed(8'h4C); directed_cnt++; // L
        send_directed(8'h6C); directed_cnt++; // l
        send_directed(8'h54); directed_cnt++; // T
        send_directed(8'h74); directed_cnt++; // t
        send_directed(8'h53); directed_cnt++; // S
        send_directed(8'h73); directed_cnt++; // s
        send_directed(8'h43); directed_cnt++; // C
        send_directed(8'h63); directed_cnt++; // c
        send_directed(8'h4D); directed_cnt++; // M
        send_directed(8'h6D); directed_cnt++; // m

        
        send_directed(8'h20); directed_cnt++; // space
        send_directed(8'h7E); directed_cnt++; // '~'
        send_directed(8'h30); directed_cnt++; // '0'
        send_directed(8'h41); directed_cnt++; // 'A'
        send_directed(8'h0A); directed_cnt++; // LF 
        send_directed(8'h00); directed_cnt++; // NUL 
        send_directed(8'h1F); directed_cnt++; 
        send_directed(8'h7F); directed_cnt++; // DEL
        send_directed(8'h80); directed_cnt++; 
        send_directed(8'hFF); directed_cnt++; 

        repeat (count - directed_cnt) begin
            tr = new();
            tr.randomize();
            gen2drv_mailbox.put(tr);
            gen2scb_mailbox.put(tr);
            tr.debug_print("GEN");
            @event_gen_next;
        end
    endtask
endclass

class driver;
    transaction tr;
    mailbox #(transaction) gen2drv_mailbox;
    virtual ascii_interface ascii_vif;

    function new(mailbox #(transaction) gen2drv_mailbox,
                 virtual ascii_interface ascii_vif);
        this.gen2drv_mailbox = gen2drv_mailbox;
        this.ascii_vif       = ascii_vif;
    endfunction

    task preset();
        ascii_vif.rst             = 1'b1;
        ascii_vif.i_valid         = 1'b0;
        ascii_vif.i_ascii_decoder = 8'h00;
        repeat (3) @(posedge ascii_vif.clk);
        ascii_vif.rst = 1'b0;
        @(posedge ascii_vif.clk);
    endtask

    task run();
        forever begin
            gen2drv_mailbox.get(tr);
            @(negedge ascii_vif.clk);
            ascii_vif.i_ascii_decoder = tr.i_ascii_decoder;
            ascii_vif.i_valid         = 1'b1;

            
            @(negedge ascii_vif.clk);
            ascii_vif.i_valid         = 1'b0;
            ascii_vif.i_ascii_decoder = 8'h00;
        end
    endtask
endclass

class monitor;
    transaction tr;
    mailbox #(transaction) mon2scb_mailbox;
    virtual ascii_interface ascii_vif;

    function new(mailbox #(transaction) mon2scb_mailbox,
                 virtual ascii_interface ascii_vif);
        this.mon2scb_mailbox = mon2scb_mailbox;
        this.ascii_vif       = ascii_vif;
    endfunction

    task run();
        forever begin
            @(posedge ascii_vif.decode_valid);
            #1;
            tr = new();
            tr.i_ascii_decoder = ascii_vif.i_ascii_decoder;
            tr.ascii_char      = ascii_vif.ascii_char;
            tr.printable       = ascii_vif.printable;
            tr.decode_valid    = ascii_vif.decode_valid;
            tr.char_valid      = ascii_vif.char_valid;
            tr.command_valid   = ascii_vif.command_valid;
            tr.signal_U        = ascii_vif.signal_U;
            tr.signal_D        = ascii_vif.signal_D;
            tr.signal_R        = ascii_vif.signal_R;
            tr.signal_L        = ascii_vif.signal_L;
            tr.signal_T        = ascii_vif.signal_T;
            tr.signal_S        = ascii_vif.signal_S;
            tr.signal_C        = ascii_vif.signal_C;
            tr.signal_M        = ascii_vif.signal_M;
            mon2scb_mailbox.put(tr);
            tr.debug_print("MON");
        end
    endtask
endclass

class scoreboard;
    transaction act_tr;
    transaction exp_tr;
    mailbox #(transaction) mon2scb_mailbox;
    mailbox #(transaction) gen2scb_mailbox;
    event event_gen_next;

    int total_cnt = 0;
    int pass_cnt  = 0;
    int fail_cnt  = 0;

    int printable_cnt = 0;
    int control_cnt   = 0;
    int extended_cnt  = 0;
    int command_cnt   = 0;

    function new(mailbox #(transaction) mon2scb_mailbox,
                 mailbox #(transaction) gen2scb_mailbox,
                 event event_gen_next);
        this.mon2scb_mailbox = mon2scb_mailbox;
        this.gen2scb_mailbox = gen2scb_mailbox;
        this.event_gen_next  = event_gen_next;
    endfunction

    task run();
        bit       exp_printable;
        bit [7:0] exp_ascii_char;
        bit       exp_command_valid;
        bit       exp_U, exp_D, exp_R, exp_L, exp_T, exp_S, exp_C, exp_M;
        bit       is_pass;

        forever begin
            mon2scb_mailbox.get(act_tr);
            gen2scb_mailbox.get(exp_tr);

            exp_U = 0; exp_D = 0; exp_R = 0; exp_L = 0;
            exp_T = 0; exp_S = 0; exp_C = 0; exp_M = 0;
            exp_command_valid = 0;
            exp_printable = (exp_tr.i_ascii_decoder >= 8'h20) && (exp_tr.i_ascii_decoder <= 8'h7E);
            exp_ascii_char = exp_printable ? exp_tr.i_ascii_decoder : 8'h3F;

            case (exp_tr.i_ascii_decoder)
                8'h55, 8'h75: begin exp_U = 1; exp_command_valid = 1; end
                8'h44, 8'h64: begin exp_D = 1; exp_command_valid = 1; end
                8'h52, 8'h72: begin exp_R = 1; exp_command_valid = 1; end
                8'h4C, 8'h6C: begin exp_L = 1; exp_command_valid = 1; end
                8'h54, 8'h74: begin exp_T = 1; exp_command_valid = 1; end
                8'h53, 8'h73: begin exp_S = 1; exp_command_valid = 1; end
                8'h43, 8'h63: begin exp_C = 1; exp_command_valid = 1; end
                8'h4D, 8'h6D: begin exp_M = 1; exp_command_valid = 1; end
            endcase

            is_pass = 1'b1;
            is_pass &= (act_tr.decode_valid  == 1'b1);
            is_pass &= (act_tr.printable     == exp_printable);
            is_pass &= (act_tr.char_valid    == exp_printable);
            is_pass &= (act_tr.ascii_char    == exp_ascii_char);
            is_pass &= (act_tr.command_valid == exp_command_valid);
            is_pass &= (act_tr.signal_U      == exp_U);
            is_pass &= (act_tr.signal_D      == exp_D);
            is_pass &= (act_tr.signal_R      == exp_R);
            is_pass &= (act_tr.signal_L      == exp_L);
            is_pass &= (act_tr.signal_T      == exp_T);
            is_pass &= (act_tr.signal_S      == exp_S);
            is_pass &= (act_tr.signal_C      == exp_C);
            is_pass &= (act_tr.signal_M      == exp_M);

            total_cnt++;
            if (exp_printable) printable_cnt++;
            else if (exp_tr.i_ascii_decoder <= 8'h1F || exp_tr.i_ascii_decoder == 8'h7F) control_cnt++;
            else extended_cnt++;
            if (exp_command_valid) command_cnt++;

            if (is_pass) begin
                pass_cnt++;
                $display("%t : [SCB] PASS data=0x%02h char=0x%02h printable=%0d",
                         $time, exp_tr.i_ascii_decoder, act_tr.ascii_char, act_tr.printable);
            end else begin
                fail_cnt++;
                $display("%t : [SCB] FAIL data=0x%02h exp_char=0x%02h act_char=0x%02h exp_printable=%0d act_printable=%0d exp_cmd=%0d act_cmd=%0d",
                         $time, exp_tr.i_ascii_decoder, exp_ascii_char, act_tr.ascii_char,
                         exp_printable, act_tr.printable, exp_command_valid, act_tr.command_valid);
            end

            ->event_gen_next;
        end
    endtask
endclass

class environment;
    generator  gen;
    driver     drv;
    monitor    mon;
    scoreboard scb;

    mailbox #(transaction) gen2drv_mailbox;
    mailbox #(transaction) gen2scb_mailbox;
    mailbox #(transaction) mon2scb_mailbox;
    event event_gen_next;

    virtual ascii_interface ascii_vif;
    int run_count;

    function new(virtual ascii_interface ascii_vif);
        this.ascii_vif = ascii_vif;
        gen2drv_mailbox = new();
        gen2scb_mailbox = new();
        mon2scb_mailbox = new();
        gen = new(gen2drv_mailbox, gen2scb_mailbox, event_gen_next);
        drv = new(gen2drv_mailbox, ascii_vif);
        mon = new(mon2scb_mailbox, ascii_vif);
        scb = new(mon2scb_mailbox, gen2scb_mailbox, event_gen_next);
    endfunction

    task run();
        run_count = 100;
        drv.preset();

        fork
            drv.run();
            mon.run();
            scb.run();
        join_none

        gen.run(run_count);
        wait (scb.total_cnt == run_count);
        #100;
        $display("________________________");
        $display("** ASCII Decoder Verification **");
        $display("** total     = %0d", scb.total_cnt);
        $display("** pass      = %0d", scb.pass_cnt);
        $display("** fail      = %0d", scb.fail_cnt);
        //$display("** printable = %0d", scb.printable_cnt);
        //$display("** control   = %0d", scb.control_cnt);
        //$display("** extended  = %0d", scb.extended_cnt);
        //$display("** command   = %0d", scb.command_cnt);
        $display("________________________");
        $finish;
    endtask
endclass

module tb_ascii_decoder_sv;
    ascii_interface ascii_if();
    environment env;

    ascii_decoder U_ASCII_DECODER (
        .clk            (ascii_if.clk),
        .rst            (ascii_if.rst),
        .i_valid        (ascii_if.i_valid),
        .i_ascii_decoder(ascii_if.i_ascii_decoder),
        .ascii_char     (ascii_if.ascii_char),
        .printable      (ascii_if.printable),
        .decode_valid   (ascii_if.decode_valid),
        .char_valid     (ascii_if.char_valid),
        .command_valid  (ascii_if.command_valid),
        .signal_U       (ascii_if.signal_U),
        .signal_D       (ascii_if.signal_D),
        .signal_R       (ascii_if.signal_R),
        .signal_L       (ascii_if.signal_L),
        .signal_T       (ascii_if.signal_T),
        .signal_S       (ascii_if.signal_S),
        .signal_C       (ascii_if.signal_C),
        .signal_M       (ascii_if.signal_M)
    );

    always #5 ascii_if.clk = ~ascii_if.clk;

    initial begin
        ascii_if.clk = 1'b0;
        env = new(ascii_if);
        env.run();
    end
endmodule
