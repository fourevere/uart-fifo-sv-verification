`timescale 1ns / 1ps

module ascii_decoder (
    input            clk,
    input            rst,
    input            i_valid,
    input      [7:0] i_ascii_decoder,

    output reg [7:0] ascii_char,
    output reg       printable,
    output reg       decode_valid,
    output reg       char_valid,
    output reg       command_valid,

    output reg       signal_U,
    output reg       signal_D,
    output reg       signal_R,
    output reg       signal_L,
    output reg       signal_T,
    output reg       signal_S,
    output reg       signal_C,
    output reg       signal_M
);

    wire w_printable;

    assign w_printable = (i_ascii_decoder >= 8'h20) && (i_ascii_decoder <= 8'h7E);

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            ascii_char    <= 8'h00;
            printable     <= 1'b0;
            decode_valid  <= 1'b0;
            char_valid    <= 1'b0;
            command_valid <= 1'b0;
            signal_U      <= 1'b0;
            signal_D      <= 1'b0;
            signal_R      <= 1'b0;
            signal_L      <= 1'b0;
            signal_T      <= 1'b0;
            signal_S      <= 1'b0;
            signal_C      <= 1'b0;
            signal_M      <= 1'b0;
        end else begin
            ascii_char    <= 8'h00;
            printable     <= 1'b0;
            decode_valid  <= 1'b0;
            char_valid    <= 1'b0;
            command_valid <= 1'b0;
            signal_U      <= 1'b0;
            signal_D      <= 1'b0;
            signal_R      <= 1'b0;
            signal_L      <= 1'b0;
            signal_T      <= 1'b0;
            signal_S      <= 1'b0;
            signal_C      <= 1'b0;
            signal_M      <= 1'b0;

            if (i_valid) begin
                decode_valid <= 1'b1;
                printable    <= w_printable;
                char_valid   <= w_printable;
                ascii_char   <= (w_printable) ? i_ascii_decoder : 8'h3F; 

                case (i_ascii_decoder)
                    8'h55, 8'h75: begin // U / u
                        signal_U      <= 1'b1;
                        command_valid <= 1'b1;
                    end
                    8'h44, 8'h64: begin // D / d
                        signal_D      <= 1'b1;
                        command_valid <= 1'b1;
                    end
                    8'h52, 8'h72: begin // R / r
                        signal_R      <= 1'b1;
                        command_valid <= 1'b1;
                    end
                    8'h4C, 8'h6C: begin // L / l
                        signal_L      <= 1'b1;
                        command_valid <= 1'b1;
                    end
                    8'h54, 8'h74: begin // T / t
                        signal_T      <= 1'b1;
                        command_valid <= 1'b1;
                    end
                    8'h53, 8'h73: begin // S / s
                        signal_S      <= 1'b1;
                        command_valid <= 1'b1;
                    end
                    8'h43, 8'h63: begin // C / c
                        signal_C      <= 1'b1;
                        command_valid <= 1'b1;
                    end
                    8'h4D, 8'h6D: begin // M / m
                        signal_M      <= 1'b1;
                        command_valid <= 1'b1;
                    end
                    default: begin
                        command_valid <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule
