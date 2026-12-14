// 16-bit LFSR that picks one random column (one-hot) for each new tile row
module random_note2 (
    input wire clk,
    input wire reset,
    input wire sample_tick,
    output reg [3:0] out
);
    reg [15:0] lfsr;

    always @(posedge clk) begin
        if (reset) begin
            out <= 4'b0001;
            lfsr <= 16'hACE1;
        end else if (sample_tick) begin
            lfsr <= (lfsr >> 1) ^ (lfsr[0] ? 16'hB400 : 16'h0000);
            case (lfsr[1:0])
                2'd0: out <= 4'b1000;
                2'd1: out <= 4'b0100;
                2'd2: out <= 4'b0010;
                2'd3: out <= 4'b0001;
            endcase
        end
    end
endmodule

// 2-FF synchronizer and ~11 ms switch debouncer
module debouncer (
    input wire clk,
    input wire reset,
    input wire btn_in,
    output reg btn_out
);
    reg [17:0] counter;
    reg sync_0;
    reg sync_1;

    always @(posedge clk) begin
        if (reset) begin
            sync_0 <= 1'b0;
            sync_1 <= 1'b0;
            counter <= 18'd0;
            btn_out <= 1'b0;
        end else begin
            sync_0 <= btn_in;
            sync_1 <= sync_0;
            if (sync_1 == btn_out) begin
                counter <= 18'd0;
            end else begin
                counter <= counter + 18'd1;
                if (counter == 18'h3FFFF) begin
                    btn_out <= sync_1;
                    counter <= 18'd0;
                end
            end
        end
    end
endmodule

// Game FSM: handles start/end screens, 60s countdown, tile shifting, and 2s misclick penalty
module piano_tiles_core (
    input wire clk,
    input wire reset,
    input wire [3:0] btn,
    input wire [3:0] rand_one_hot,
    output reg [15:0] row_grid,
    output reg [1:0] game_state,
    output reg [11:0] score,
    output reg [11:0] high_score,
    output reg [5:0] time_left,
    output reg is_new_high,
    output reg correct_hit
);
    localparam STATE_START = 2'd0;
    localparam STATE_PLAY = 2'd1;
    localparam STATE_PENALTY = 2'd2;
    localparam STATE_END = 2'd3;

    localparam ONE_SEC_CYCLES = 25'd24_000_000;
    localparam TWO_SEC_CYCLES = 26'd48_000_000;

    reg [3:0] btn_prev;
    wire [3:0] btn_pulse;
    reg [24:0] sec_cnt;
    reg [25:0] penalty_cnt;
    reg [11:0] prev_high_score;

    // Rising-edge detector so holding a button counts as one tap
    always @(posedge clk) begin
        if (reset)
            btn_prev <= 4'b0000;
        else
            btn_prev <= btn;
    end
    assign btn_pulse = btn & ~btn_prev;

    always @(posedge clk) begin
        if (reset) begin
            game_state <= STATE_START;
            row_grid <= {4'b1000, 4'b0010, 4'b0100, 4'b0001};
            score <= 12'd0;
            high_score <= 12'd0;
            prev_high_score <= 12'd0;
            time_left <= 6'd60;
            sec_cnt <= 25'd0;
            penalty_cnt <= 26'd0;
            is_new_high <= 1'b0;
            correct_hit <= 1'b0;
        end else begin
            correct_hit <= 1'b0;
            case (game_state)
                // Wait for any button press to start a new 60s round
                STATE_START: begin
                    if (btn_pulse != 4'b0000) begin
                        row_grid <= {4'b1000, 4'b0010, 4'b0100, 4'b0001};
                        score <= 12'd0;
                        prev_high_score <= high_score;
                        is_new_high <= 1'b0;
                        time_left <= 6'd60;
                        sec_cnt <= 25'd0;
                        penalty_cnt <= 26'd0;
                        game_state <= STATE_PLAY;
                    end
                end
                // Active gameplay and misclick lockout
                STATE_PLAY, STATE_PENALTY: begin
                    // 1-second timer tick
                    if (sec_cnt == ONE_SEC_CYCLES - 25'd1) begin
                        sec_cnt <= 25'd0;
                        if (time_left <= 6'd1) begin
                            time_left <= 6'd0;
                            game_state <= STATE_END;
                        end else begin
                            time_left <= time_left - 6'd1;
                        end
                    end else begin
                        sec_cnt <= sec_cnt + 25'd1;
                    end

                    if (!(sec_cnt == ONE_SEC_CYCLES - 25'd1 && time_left <= 6'd1)) begin
                        if (game_state == STATE_PENALTY) begin
                            // Lock out inputs for 2 seconds on a wrong press
                            if (penalty_cnt >= TWO_SEC_CYCLES - 26'd1) begin
                                penalty_cnt <= 26'd0;
                                game_state <= STATE_PLAY;
                            end else begin
                                penalty_cnt <= penalty_cnt + 26'd1;
                            end
                        end else begin
                            // Check button tap against bottom row (row_grid[3:0])
                            if (btn_pulse != 4'b0000) begin
                                if (btn_pulse == row_grid[3:0]) begin
                                    row_grid <= {rand_one_hot, row_grid[15:4]};
                                    correct_hit <= 1'b1;
                                    if (score < 12'd999) begin
                                        score <= score + 12'd1;
                                        if ((score + 12'd1) > high_score) begin
                                            high_score <= score + 12'd1;
                                        end
                                        if ((score + 12'd1) > prev_high_score) begin
                                            is_new_high <= 1'b1;
                                        end
                                    end
                                end else begin
                                    penalty_cnt <= 26'd0;
                                    game_state <= STATE_PENALTY;
                                end
                            end
                        end
                    end
                end
                // Game over screen: press any button to return to title
                STATE_END: begin
                    if (btn_pulse != 4'b0000) begin
                        game_state <= STATE_START;
                    end
                end
                default: game_state <= STATE_START;
            endcase
        end
    end
endmodule

// 640x480 @ 60 Hz VGA sync and pixel coordinate generator
module vga_sync (
    input wire clk_24mhz,
    input wire reset,
    output wire hsync,
    output wire vsync,
    output wire video_on,
    output wire [9:0] draw_x,
    output wire [9:0] draw_y
);
    localparam H_VISIBLE = 640;
    localparam H_FRONT = 16;
    localparam H_SYNC = 96;
    localparam H_BACK = 48;
    localparam H_TOTAL = 800;

    localparam V_VISIBLE = 480;
    localparam V_FRONT = 10;
    localparam V_SYNC = 2;
    localparam V_BACK = 33;
    localparam V_TOTAL = 525;

    reg [9:0] h_count;
    reg [9:0] v_count;

    always @(posedge clk_24mhz) begin
        if (reset) begin
            h_count <= 10'd0;
            v_count <= 10'd0;
        end else begin
            if (h_count == H_TOTAL - 1) begin
                h_count <= 10'd0;
                if (v_count == V_TOTAL - 1)
                    v_count <= 10'd0;
                else
                    v_count <= v_count + 10'd1;
            end else begin
                h_count <= h_count + 10'd1;
            end
        end
    end

    assign hsync = ~((h_count >= H_VISIBLE + H_FRONT) && (h_count < H_VISIBLE + H_FRONT + H_SYNC));
    assign vsync = ~((v_count >= V_VISIBLE + V_FRONT) && (v_count < V_VISIBLE + V_FRONT + V_SYNC));
    assign video_on = (h_count < H_VISIBLE) && (v_count < V_VISIBLE);
    assign draw_x = h_count;
    assign draw_y = v_count;
endmodule

// Converts a 12-bit binary number (0-999) into 3 BCD digits for display
module bin_to_bcd (
    input wire clk,
    input wire [11:0] bin,
    output reg [3:0] hundreds,
    output reg [3:0] tens,
    output reg [3:0] ones
);
    reg [11:0] rem_h;
    reg [7:0] rem_t;

    always @(posedge clk) begin
        if (bin >= 12'd900) begin hundreds <= 4'd9; rem_h <= bin - 12'd900; end
        else if (bin >= 12'd800) begin hundreds <= 4'd8; rem_h <= bin - 12'd800; end
        else if (bin >= 12'd700) begin hundreds <= 4'd7; rem_h <= bin - 12'd700; end
        else if (bin >= 12'd600) begin hundreds <= 4'd6; rem_h <= bin - 12'd600; end
        else if (bin >= 12'd500) begin hundreds <= 4'd5; rem_h <= bin - 12'd500; end
        else if (bin >= 12'd400) begin hundreds <= 4'd4; rem_h <= bin - 12'd400; end
        else if (bin >= 12'd300) begin hundreds <= 4'd3; rem_h <= bin - 12'd300; end
        else if (bin >= 12'd200) begin hundreds <= 4'd2; rem_h <= bin - 12'd200; end
        else if (bin >= 12'd100) begin hundreds <= 4'd1; rem_h <= bin - 12'd100; end
        else begin hundreds <= 4'd0; rem_h <= bin; end

        if (rem_h >= 12'd90) begin tens <= 4'd9; rem_t <= rem_h[7:0] - 8'd90; end
        else if (rem_h >= 12'd80) begin tens <= 4'd8; rem_t <= rem_h[7:0] - 8'd80; end
        else if (rem_h >= 12'd70) begin tens <= 4'd7; rem_t <= rem_h[7:0] - 8'd70; end
        else if (rem_h >= 12'd60) begin tens <= 4'd6; rem_t <= rem_h[7:0] - 8'd60; end
        else if (rem_h >= 12'd50) begin tens <= 4'd5; rem_t <= rem_h[7:0] - 8'd50; end
        else if (rem_h >= 12'd40) begin tens <= 4'd4; rem_t <= rem_h[7:0] - 8'd40; end
        else if (rem_h >= 12'd30) begin tens <= 4'd3; rem_t <= rem_h[7:0] - 8'd30; end
        else if (rem_h >= 12'd20) begin tens <= 4'd2; rem_t <= rem_h[7:0] - 8'd20; end
        else if (rem_h >= 12'd10) begin tens <= 4'd1; rem_t <= rem_h[7:0] - 8'd10; end
        else begin tens <= 4'd0; rem_t <= rem_h[7:0]; end

        ones <= rem_t[3:0];
    end
endmodule

// 8x8 bitmap font ROM for digits 0-9 and HUD/menu letters
module font_rom_8x8 (
    input wire clk,
    input wire [4:0] char_code,
    input wire [2:0] row,
    output reg [7:0] pixels
);
    reg [63:0] glyph;

    always @(*) begin
        case (char_code)
            5'd0: glyph = 64'h3C_66_6E_76_66_66_3C_00; // 0
            5'd1: glyph = 64'h18_38_18_18_18_18_7E_00; // 1 
            5'd2: glyph = 64'h3C_66_06_0C_30_60_7E_00; // 2
            5'd3: glyph = 64'h3C_66_06_1C_06_66_3C_00; // 3
            5'd4: glyph = 64'h0C_1C_2C_4C_7E_0C_0C_00; // 4
            5'd5: glyph = 64'h7E_60_7C_06_06_66_3C_00; // 5
            5'd6: glyph = 64'h1C_30_60_7C_66_66_3C_00; // 6
            5'd7: glyph = 64'h7E_66_0C_18_18_18_18_00; // 7
            5'd8: glyph = 64'h3C_66_66_3C_66_66_3C_00; // 8
            5'd9: glyph = 64'h3C_66_66_3E_06_0C_38_00; // 9
            5'd10: glyph = 64'h18_3C_66_7E_66_66_66_00; // A
            5'd11: glyph = 64'h7C_66_66_7C_66_66_7C_00; // B
            5'd12: glyph = 64'h3C_66_60_60_60_66_3C_00; // C
            5'd13: glyph = 64'h7E_60_60_78_60_60_7E_00; // E
            5'd14: glyph = 64'h3C_66_60_6E_66_66_3E_00; // G
            5'd15: glyph = 64'h66_66_66_7E_66_66_66_00; // H
            5'd16: glyph = 64'h3C_18_18_18_18_18_3C_00; // I
            5'd17: glyph = 64'h66_6C_78_70_78_6C_66_00; // K
            5'd18: glyph = 64'h60_60_60_60_60_60_7E_00; // L
            5'd19: glyph = 64'h63_77_7F_6B_63_63_63_00; // M
            5'd20: glyph = 64'h66_76_7E_7E_6E_66_66_00; // N
            5'd21: glyph = 64'h3C_66_66_66_66_66_3C_00; // O
            5'd22: glyph = 64'h7C_66_66_7C_60_60_60_00; // P
            5'd23: glyph = 64'h7C_66_66_7C_78_6C_66_00; // R
            5'd24: glyph = 64'h3C_66_60_3C_06_66_3C_00; // S
            5'd25: glyph = 64'h7E_18_18_18_18_18_18_00; // T
            5'd26: glyph = 64'h66_66_66_66_66_66_3C_00; // U
            5'd27: glyph = 64'h63_63_63_6B_7F_77_63_00; // W
            5'd28: glyph = 64'h66_66_3C_18_18_18_18_00; // Y
            default: glyph = 64'h00_00_00_00_00_00_00_00; // " "
        endcase
    end

    always @(posedge clk) begin
        case (row)
            3'd0: pixels <= glyph[63:56];
            3'd1: pixels <= glyph[55:48];
            3'd2: pixels <= glyph[47:40];
            3'd3: pixels <= glyph[39:32];
            3'd4: pixels <= glyph[31:24];
            3'd5: pixels <= glyph[23:16];
            3'd6: pixels <= glyph[15:8];
            3'd7: pixels <= glyph[7:0];
        endcase
    end
endmodule

// VGA pixel shader: draws HUD text, 4x4 tile grid, directional arrows, and menus
module piano_tiles_vga (
    input wire clk_24mhz,
    input wire video_on,
    input wire [9:0] draw_x,
    input wire [9:0] draw_y,
    input wire [15:0] row_grid,
    input wire [1:0] game_state,
    input wire [11:0] score,
    input wire [11:0] high_score,
    input wire [5:0] time_left,
    input wire is_new_high,
    output reg [5:0] vga_rgb
);
    localparam STATE_START = 2'd0;
    localparam STATE_PLAY = 2'd1;
    localparam STATE_PENALTY = 2'd2;
    localparam STATE_END = 2'd3;

    localparam C_A = 5'd10, C_B = 5'd11, C_C = 5'd12, C_E = 5'd13;
    localparam C_G = 5'd14, C_H = 5'd15, C_I = 5'd16, C_K = 5'd17;
    localparam C_L = 5'd18, C_M = 5'd19, C_N = 5'd20, C_O = 5'd21;
    localparam C_P = 5'd22, C_R = 5'd23, C_S = 5'd24, C_T = 5'd25;
    localparam C_U = 5'd26, C_W = 5'd27, C_Y = 5'd28, C_SP = 5'd31;

    localparam X_START = 10'd120;
    localparam X_END = 10'd520;

    wire [3:0] sc_h, sc_t, sc_o;
    wire [3:0] hi_h, hi_t, hi_o;
    wire [3:0] tm_h, tm_t, tm_o;

    // Convert score, high score, and remaining time to BCD digits
    bin_to_bcd u_bcd_sc (.clk(clk_24mhz), .bin(score), .hundreds(sc_h), .tens(sc_t), .ones(sc_o));
    bin_to_bcd u_bcd_hi (.clk(clk_24mhz), .bin(high_score), .hundreds(hi_h), .tens(hi_t), .ones(hi_o));
    bin_to_bcd u_bcd_tm (.clk(clk_24mhz), .bin({6'd0, time_left}), .hundreds(tm_h), .tens(tm_t), .ones(tm_o));

    reg [4:0] char_code;
    reg [2:0] font_row;
    reg [2:0] font_col;
    reg [2:0] font_col_d1;
    wire [7:0] font_pixels;
    wire text_pixel_on;
    reg [5:0] text_color;
    reg [5:0] text_color_d1;

    font_rom_8x8 u_font (
        .clk(clk_24mhz),
        .char_code(char_code),
        .row(font_row),
        .pixels(font_pixels)
    );

    // Delay column and color by 1 cycle to match registered font ROM output
    always @(posedge clk_24mhz) begin
        font_col_d1 <= font_col;
        text_color_d1 <= text_color;
    end

    assign text_pixel_on = font_pixels[3'd7 - font_col_d1];

    // Map screen coordinates to HUD and menu text characters
    always @(*) begin
        char_code = C_SP;
        font_row = draw_y[2:0];
        font_col = draw_x[2:0];
        text_color = 6'b11_11_11;

        if (draw_y[9:3] == 7'd4 && draw_x[9:3] >= 7'd2 && draw_x[9:3] <= 7'd11) begin
            font_col = draw_x[2:0];
            font_row = draw_y[2:0];
            text_color = 6'b11_11_00;
            case (draw_x[6:3])
                4'd2: char_code = C_H;
                4'd3: char_code = C_I;
                4'd4: char_code = C_G;
                4'd5: char_code = C_H;
                4'd6: char_code = C_SP;
                4'd7: char_code = C_S;
                4'd8: char_code = C_C;
                4'd9: char_code = C_O;
                4'd10: char_code = C_R;
                4'd11: char_code = C_E;
                default: char_code = C_SP;
            endcase
        end
        else if (draw_y[9:4] == 6'd3 && draw_x[9:4] >= 6'd2 && draw_x[9:4] <= 6'd4) begin
            font_col = draw_x[3:1];
            font_row = draw_y[3:1];
            text_color = 6'b11_11_11;
            case (draw_x[5:4])
                2'd2: char_code = {1'd0, hi_h};
                2'd3: char_code = {1'd0, hi_t};
                2'd0: char_code = {1'd0, hi_o};
                default: char_code = C_SP;
            endcase
        end
        else if (draw_y[9:3] == 7'd11 && draw_x[9:3] >= 7'd4 && draw_x[9:3] <= 7'd8) begin
            font_col = draw_x[2:0];
            font_row = draw_y[2:0];
            text_color = 6'b00_11_11;
            case (draw_x[6:3])
                4'd4: char_code = C_S;
                4'd5: char_code = C_C;
                4'd6: char_code = C_O;
                4'd7: char_code = C_R;
                4'd8: char_code = C_E;
                default: char_code = C_SP;
            endcase
        end
        else if (draw_y[9:4] == 6'd7 && draw_x[9:4] >= 6'd2 && draw_x[9:4] <= 6'd4) begin
            font_col = draw_x[3:1];
            font_row = draw_y[3:1];
            text_color = 6'b11_11_11;
            case (draw_x[5:4])
                2'd2: char_code = {1'd0, sc_h};
                2'd3: char_code = {1'd0, sc_t};
                2'd0: char_code = {1'd0, sc_o};
                default: char_code = C_SP;
            endcase
        end
        else if ((game_state == STATE_PLAY || game_state == STATE_PENALTY) &&
                 draw_y[9:3] == 7'd4 && draw_x[9:3] >= 7'd70 && draw_x[9:3] <= 7'd73) begin
            font_col = draw_x[2:0];
            font_row = draw_y[2:0];
            text_color = 6'b11_10_00;
            case (draw_x[4:3])
                2'd2: char_code = C_T;
                2'd3: char_code = C_I;
                2'd0: char_code = C_M;
                2'd1: char_code = C_E;
            endcase
        end
        else if ((game_state == STATE_PLAY || game_state == STATE_PENALTY) &&
                 draw_y[9:4] == 6'd3 && (draw_x[9:4] == 6'd35 || draw_x[9:4] == 6'd36)) begin
            font_col = draw_x[3:1];
            font_row = draw_y[3:1];
            text_color = (time_left <= 6'd10) ? 6'b11_00_00 : 6'b11_11_11;
            case (draw_x[4])
                1'b1: char_code = {1'd0, tm_t};
                1'b0: char_code = {1'd0, tm_o};
            endcase
        end
        else if (game_state == STATE_START &&
                 draw_y[9:5] == 5'd5 && draw_x[9:5] >= 5'd5 && draw_x[9:5] <= 5'd15) begin
            font_col = draw_x[4:2];
            font_row = draw_y[4:2];
            text_color = 6'b11_11_11;
            case (draw_x[8:5])
                4'd5: char_code = C_P;
                4'd6: char_code = C_I;
                4'd7: char_code = C_A;
                4'd8: char_code = C_N;
                4'd9: char_code = C_O;
                4'd10: char_code = C_SP;
                4'd11: char_code = C_T;
                4'd12: char_code = C_I;
                4'd13: char_code = C_L;
                4'd14: char_code = C_E;
                4'd15: char_code = C_S;
                default: char_code = C_SP;
            endcase
        end
        else if (game_state == STATE_START &&
                 draw_y[9:3] == 7'd30 && draw_x[9:3] >= 7'd28 && draw_x[9:3] <= 7'd52) begin
            font_col = draw_x[2:0];
            font_row = draw_y[2:0];
            text_color = 6'b00_11_11;
            case (draw_x[8:3])
                6'd28: char_code = C_P;
                6'd29: char_code = C_R;
                6'd30: char_code = C_E;
                6'd31: char_code = C_S;
                6'd32: char_code = C_S;
                6'd33: char_code = C_SP;
                6'd34: char_code = C_A;
                6'd35: char_code = C_N;
                6'd36: char_code = C_Y;
                6'd37: char_code = C_SP;
                6'd38: char_code = C_B;
                6'd39: char_code = C_U;
                6'd40: char_code = C_T;
                6'd41: char_code = C_T;
                6'd42: char_code = C_O;
                6'd43: char_code = C_N;
                6'd44: char_code = C_SP;
                6'd45: char_code = C_T;
                6'd46: char_code = C_O;
                6'd47: char_code = C_SP;
                6'd48: char_code = C_S;
                6'd49: char_code = C_T;
                6'd50: char_code = C_A;
                6'd51: char_code = C_R;
                6'd52: char_code = C_T;
                default: char_code = C_SP;
            endcase
        end
        else if (game_state == STATE_END && is_new_high &&
                 draw_y[9:4] == 6'd10 && draw_x[9:4] >= 6'd14 && draw_x[9:4] <= 6'd26) begin
            font_col = draw_x[3:1];
            font_row = draw_y[3:1];
            text_color = 6'b11_11_00;
            case (draw_x[8:4])
                5'd14: char_code = C_N;
                5'd15: char_code = C_E;
                5'd16: char_code = C_W;
                5'd17: char_code = C_SP;
                5'd18: char_code = C_H;
                5'd19: char_code = C_I;
                5'd20: char_code = C_G;
                5'd21: char_code = C_H;
                5'd22: char_code = C_S;
                5'd23: char_code = C_C;
                5'd24: char_code = C_O;
                5'd25: char_code = C_R;
                5'd26: char_code = C_E;
                default: char_code = C_SP;
            endcase
        end
        else if (game_state == STATE_END && !is_new_high &&
                 draw_y[9:4] == 6'd10 && draw_x[9:4] >= 6'd18 && draw_x[9:4] <= 6'd22) begin
            font_col = draw_x[3:1];
            font_row = draw_y[3:1];
            text_color = 6'b11_11_11;
            case (draw_x[8:4])
                5'd18: char_code = C_S;
                5'd19: char_code = C_C;
                5'd20: char_code = C_O;
                5'd21: char_code = C_R;
                5'd22: char_code = C_E;
                default: char_code = C_SP;
            endcase
        end
        else if (game_state == STATE_END &&
                 draw_y[9:5] == 5'd6 && draw_x[9:5] >= 5'd9 && draw_x[9:5] <= 5'd11) begin
            font_col = draw_x[4:2];
            font_row = draw_y[4:2];
            text_color = is_new_high ? 6'b00_11_00 : 6'b11_11_11;
            case (draw_x[8:5])
                4'd9: char_code = {1'd0, sc_h};
                4'd10: char_code = {1'd0, sc_t};
                4'd11: char_code = {1'd0, sc_o};
                default: char_code = C_SP;
            endcase
        end
        else if (game_state == STATE_END &&
                 draw_y[9:3] == 7'd32 && draw_x[9:3] >= 7'd27 && draw_x[9:3] <= 7'd53) begin
            font_col = draw_x[2:0];
            font_row = draw_y[2:0];
            text_color = 6'b00_11_11;
            case (draw_x[8:3])
                6'd27: char_code = C_P;
                6'd28: char_code = C_R;
                6'd29: char_code = C_E;
                6'd30: char_code = C_S;
                6'd31: char_code = C_S;
                6'd32: char_code = C_SP;
                6'd33: char_code = C_A;
                6'd34: char_code = C_N;
                6'd35: char_code = C_Y;
                6'd36: char_code = C_SP;
                6'd37: char_code = C_B;
                6'd38: char_code = C_U;
                6'd39: char_code = C_T;
                6'd40: char_code = C_T;
                6'd41: char_code = C_O;
                6'd42: char_code = C_N;
                6'd43: char_code = C_SP;
                6'd44: char_code = C_T;
                6'd45: char_code = C_O;
                6'd46: char_code = C_SP;
                6'd47: char_code = C_G;
                6'd48: char_code = C_O;
                6'd49: char_code = C_SP;
                6'd50: char_code = C_B;
                6'd51: char_code = C_A;
                6'd52: char_code = C_C;
                6'd53: char_code = C_K;
                default: char_code = C_SP;
            endcase
        end
    end

    wire [9:0] rel_x;
    reg [1:0] cur_col;
    reg [1:0] cur_row;
    reg [6:0] tile_x;
    reg [6:0] tile_y;
    reg [3:0] active_row_bits;
    wire is_grid_line;
    wire is_active_tile;
    reg is_arrow_pixel;

    assign rel_x = draw_x - X_START;

    // Determine current 4x4 grid cell and local (tile_x, tile_y) pixel offset
    always @(*) begin
        if (rel_x < 10'd100) begin cur_col = 2'd0; tile_x = rel_x[6:0]; end
        else if (rel_x < 10'd200) begin cur_col = 2'd1; tile_x = rel_x - 10'd100; end
        else if (rel_x < 10'd300) begin cur_col = 2'd2; tile_x = rel_x - 10'd200; end
        else begin cur_col = 2'd3; tile_x = rel_x - 10'd300; end

        if (draw_y < 10'd120) begin cur_row = 2'd3; tile_y = draw_y[6:0]; end
        else if (draw_y < 10'd240) begin cur_row = 2'd2; tile_y = draw_y - 10'd120; end
        else if (draw_y < 10'd360) begin cur_row = 2'd1; tile_y = draw_y - 10'd240; end
        else begin cur_row = 2'd0; tile_y = draw_y - 10'd360; end

        case (cur_row)
            2'd0: active_row_bits = row_grid[3:0];
            2'd1: active_row_bits = row_grid[7:4];
            2'd2: active_row_bits = row_grid[11:8];
            2'd3: active_row_bits = row_grid[15:12];
        endcase
    end

    // Draw directional arrows inside tiles: Col 0=Left, Col 1=Down, Col 2=Up, Col 3=Right
    always @(*) begin
        is_arrow_pixel = 1'b0;
        case (cur_col)
            2'd0: begin
                if ((tile_x >= 7'd52 && tile_x <= 7'd74 && tile_y >= 7'd54 && tile_y <= 7'd66) ||
                    (tile_x >= 7'd26 && tile_x < 7'd52 &&
                     tile_y >= (7'd60 - (tile_x - 7'd26)) && tile_y <= (7'd60 + (tile_x - 7'd26))))
                    is_arrow_pixel = 1'b1;
            end
            2'd1: begin
                if ((tile_x >= 7'd44 && tile_x <= 7'd56 && tile_y >= 7'd32 && tile_y <= 7'd62) ||
                    (tile_y > 7'd62 && tile_y <= 7'd88 &&
                     tile_x >= (7'd50 - (7'd88 - tile_y)) && tile_x <= (7'd50 + (7'd88 - tile_y))))
                    is_arrow_pixel = 1'b1;
            end
            2'd2: begin
                if ((tile_x >= 7'd44 && tile_x <= 7'd56 && tile_y >= 7'd58 && tile_y <= 7'd88) ||
                    (tile_y >= 7'd32 && tile_y < 7'd58 &&
                     tile_x >= (7'd50 - (tile_y - 7'd32)) && tile_x <= (7'd50 + (tile_y - 7'd32))))
                    is_arrow_pixel = 1'b1;
            end
            2'd3: begin
                if ((tile_x >= 7'd26 && tile_x <= 7'd48 && tile_y >= 7'd54 && tile_y <= 7'd66) ||
                    (tile_x > 7'd48 && tile_x <= 7'd74 &&
                     tile_y >= (7'd60 - (7'd74 - tile_x)) && tile_y <= (7'd60 + (7'd74 - tile_x))))
                    is_arrow_pixel = 1'b1;
            end
        endcase
    end

    assign is_grid_line = (rel_x == 10'd0) || (rel_x == 10'd100) ||
                          (rel_x == 10'd200) || (rel_x == 10'd300) || (rel_x == 10'd399) ||
                          (draw_y == 10'd120) || (draw_y == 10'd240) || (draw_y == 10'd360);

    assign is_active_tile = active_row_bits[cur_col];

    // Final RGB pixel color priority mux
    always @(*) begin
        if (!video_on) begin
            vga_rgb = 6'b00_00_00;
        end
        else if (text_pixel_on) begin
            vga_rgb = text_color_d1;
        end
        else if (draw_x < X_START || draw_x >= X_END) begin
            vga_rgb = 6'b00_00_01;
        end
        else if (game_state == STATE_START || game_state == STATE_END) begin
            vga_rgb = 6'b00_00_01;
        end
        else if (is_grid_line) begin
            vga_rgb = 6'b10_10_10;
        end
        else if (is_active_tile) begin
            if (is_arrow_pixel)
                vga_rgb = 6'b11_11_11;
            else
                vga_rgb = (game_state == STATE_PENALTY) ? 6'b11_00_00 : 6'b00_00_00;
        end
        else begin
            vga_rgb = (cur_row == 2'd0) ? 6'b10_11_11 : 6'b11_11_11;
        end
    end
endmodule

// Synchronous NES controller reader: pulses latch, clocks 8 bits, and maps D-pad
module nes (
    input wire clk_48mhz,
    input wire data,
    output reg latch,
    output reg controller_clk,
    output reg [3:0] btn
);
    reg [7:0] shift_reg;
    reg [20:0] counter = 21'd0;
    wire [7:0] step;
    reg prev_clk_bit;
    wire rising_edge;
    wire falling_edge;

    always @(posedge clk_48mhz) begin
        counter <= counter + 21'd1;
        prev_clk_bit <= counter[9];
    end

    assign step = counter[17:10];
    assign rising_edge = counter[9] && !prev_clk_bit;
    assign falling_edge = !counter[9] && prev_clk_bit;

    always @(posedge clk_48mhz) begin
        if (step == 8'd0) begin
            // Load parallel button states into NES shift register
            latch <= 1'b1;
            controller_clk <= 1'b0;
        end else if (step >= 8'd1 && step <= 8'd8) begin
            // Shift out 8 button bits (A, B, Sel, Start, Up, Down, Left, Right)
            latch <= 1'b0;
            controller_clk <= counter[9];
            if (rising_edge) begin
                shift_reg <= {shift_reg[6:0], data};
            end
        end else begin
            latch <= 1'b0;
            controller_clk <= 1'b0;
            if (step == 8'd9 && rising_edge) begin
                // Map active-low D-pad bits to columns 0-3 (Left, Down, Up, Right)
                btn[0] <= ~shift_reg[1];
                btn[1] <= ~shift_reg[2];
                btn[2] <= ~shift_reg[3];
                btn[3] <= ~shift_reg[0];
            end
        end
    end
endmodule
