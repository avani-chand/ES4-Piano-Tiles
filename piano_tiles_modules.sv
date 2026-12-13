// Randomizer Module (16-bit Galois LFSR -> 4-bit One-Hot)
module random_note2 (
    input  logic       clk,
    input  logic       reset,
    input  logic       sample_tick,
    output logic [3:0] out
);
    logic [15:0] lfsr;

    always_ff @(posedge clk) begin
        if (reset) begin
            out  <= 4'b0001;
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

// Button Debouncer (~10.9 ms at 24 MHz)
module debouncer (
    input  logic clk,
    input  logic reset,
    input  logic btn_in,
    output logic btn_out
);
    logic [17:0] counter;
    logic        sync_0, sync_1;

    always_ff @(posedge clk) begin
        if (reset) begin
            sync_0  <= 1'b0;
            sync_1  <= 1'b0;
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

// Core Game State: 4x4 One-Hot Shift Register
module piano_tiles_core (
    input  logic            clk,
    input  logic            reset,
    input  logic [3:0]      btn,
    input  logic [3:0]      rand_one_hot,
    output logic [3:0][3:0] row_grid,
    output logic            game_over
);
    logic [3:0] btn_prev, btn_pulse;

    always_ff @(posedge clk) begin
        if (reset) btn_prev <= 4'b0000;
        else       btn_prev <= btn;
    end
    assign btn_pulse = btn & ~btn_prev;

    always_ff @(posedge clk) begin
        if (reset) begin
            row_grid[0] <= 4'b0001; // Bottom target row (Col 0)
            row_grid[1] <= 4'b0100; // Col 2
            row_grid[2] <= 4'b0010; // Col 1
            row_grid[3] <= 4'b1000; // Top spawn row (Col 3)
            game_over   <= 1'b0;
        end 
        else if (game_over) begin
            // Pressing any button after a misclick resets the game immediately
            if (btn_pulse != 4'b0000) begin
                row_grid[0] <= 4'b0001;
                row_grid[1] <= 4'b0100;
                row_grid[2] <= 4'b0010;
                row_grid[3] <= 4'b1000;
                game_over   <= 1'b0;
            end
        end
        else if (btn_pulse != 4'b0000) begin
            if (btn_pulse == row_grid[0]) begin
                row_grid[0] <= row_grid[1];
                row_grid[1] <= row_grid[2];
                row_grid[2] <= row_grid[3];
                row_grid[3] <= rand_one_hot;
            end else begin
                game_over <= 1'b1;
            end
        end
    end
endmodule

// VGA Sync Controller: 640x480 @ 60Hz
module vga_sync (
    input  logic       clk_24mhz,
    input  logic       reset,
    output logic       hsync,
    output logic       vsync,
    output logic       video_on,
    output logic [9:0] draw_x,
    output logic [9:0] draw_y
);
    localparam H_VISIBLE = 640, H_FRONT = 16, H_SYNC = 96, H_BACK = 48, H_TOTAL = 800;
    localparam V_VISIBLE = 480, V_FRONT = 10, V_SYNC = 2,  V_BACK = 33, V_TOTAL = 525;

    logic [9:0] h_count, v_count;

    always_ff @(posedge clk_24mhz) begin
        if (reset) begin
            h_count <= 10'd0;
            v_count <= 10'd0;
        end else begin
            if (h_count == H_TOTAL - 1) begin
                h_count <= 10'd0;
                v_count <= (v_count == V_TOTAL - 1) ? 10'd0 : v_count + 10'd1;
            end else begin
                h_count <= h_count + 10'd1;
            end
        end
    end

    assign hsync    = ~((h_count >= H_VISIBLE + H_FRONT) && (h_count < H_VISIBLE + H_FRONT + H_SYNC));
    assign vsync    = ~((v_count >= V_VISIBLE + V_FRONT) && (v_count < V_VISIBLE + V_FRONT + V_SYNC));
    assign video_on = (h_count < H_VISIBLE) && (v_count < V_VISIBLE);
    assign draw_x   = h_count;
    assign draw_y   = v_count;
endmodule

// VGA Pixel Renderer: 6-bit RGB + Score Sprite ROM
module piano_tiles_vga (
    input  logic            clk_24mhz,
    input  logic            video_on,
    input  logic [9:0]      draw_x,
    input  logic [9:0]      draw_y,
    input  logic [3:0][3:0] row_grid,
    input  logic            game_over,
    output logic [5:0]      vga_rgb
);
    localparam X_START = 120;
    localparam X_END   = 520;

    localparam SCORE_X = 10'd10;
    localparam SCORE_Y = 10'd20;
    localparam SCORE_W = 10'd100;
    localparam SCORE_H = 10'd20;

    logic [9:0]  next_x;
    logic [10:0] score_addr;
    logic [5:0]  score_data;
    logic        in_score_box;

    assign next_x = draw_x + 10'd1;

    always_comb begin
        if ((next_x >= SCORE_X) && (next_x < SCORE_X + SCORE_W) &&
            (draw_y >= SCORE_Y) && (draw_y < SCORE_Y + SCORE_H)) begin
            score_addr = (draw_y - SCORE_Y) * 11'd100 + (next_x - SCORE_X);
        end else begin
            score_addr = 11'd0;
        end
    end

    assign in_score_box = (draw_x >= SCORE_X) && (draw_x < SCORE_X + SCORE_W) &&
                          (draw_y >= SCORE_Y) && (draw_y < SCORE_Y + SCORE_H);

    // Instantiates score.sv ROM module
    score u_score_rom (
        .clk  (clk_24mhz),
        .addr (score_addr),
        .data (score_data)
    );

    logic [9:0] rel_x;
    logic [1:0] cur_col, cur_row;
    logic       is_grid_line, is_active_tile;

    assign rel_x = draw_x - X_START;

    always_comb begin
        if      (rel_x < 10'd100) cur_col = 2'd0;
        else if (rel_x < 10'd200) cur_col = 2'd1;
        else if (rel_x < 10'd300) cur_col = 2'd2;
        else                      cur_col = 2'd3;

        if      (draw_y < 10'd120) cur_row = 2'd3;
        else if (draw_y < 10'd240) cur_row = 2'd2;
        else if (draw_y < 10'd360) cur_row = 2'd1;
        else                       cur_row = 2'd0;
    end

    assign is_grid_line   = (rel_x == 10'd0)   || (rel_x == 10'd100) ||
                            (rel_x == 10'd200) || (rel_x == 10'd300) || (rel_x == 10'd399) ||
                            (draw_y == 10'd120)|| (draw_y == 10'd240)|| (draw_y == 10'd360);

    assign is_active_tile = row_grid[cur_row][cur_col];

    always_comb begin
        if (!video_on) begin
            vga_rgb = 6'b00_00_00;
        end 
        else if (in_score_box) begin
            vga_rgb = (score_data == 6'b000000) ? 6'b00_00_01 : score_data;
        end
        else if (draw_x < X_START || draw_x >= X_END) begin
            vga_rgb = 6'b00_00_01;
        end 
        else if (is_grid_line) begin
            vga_rgb = 6'b10_10_10;
        end 
        else if (is_active_tile) begin
            vga_rgb = game_over ? 6'b11_00_00 : 6'b00_00_00;
        end 
        else begin
            vga_rgb = (cur_row == 2'd0) ? 6'b10_11_11 : 6'b11_11_11;
        end
    end
endmodule


module nes (
  input logic data,
  output logic latch,
  output logic controller_clk,
  output logic [3:0] btn
  );
  
  logic [7:0] register;
  logic clk;
  logic [20:0] counter;

  logic NESclk;
  logic [7:0] NEScount;  
  
  SB_HFOSC #(
	.CLKHF_DIV("0b00")
  ) osc (
	.CLKHFPU(1'b1), // Power up
	.CLKHFEN(1'b1), // Enable
	.CLKHF(clk) // Clock output
  );

   always_ff @(posedge clk) begin
            counter <= counter + 1'b1;
    end


    assign NESclk = counter[8];
    assign NEScount = counter[16:9];


always_comb begin
     if(NEScount == 8'b1) begin
      latch = 1'b1;
     end else begin
      latch = 1'b0;
     end
      controller_clk = NEScount < 8'b00001000 ? counter[8] : 1'b0;
end

always_ff @(posedge controller_clk) begin
    if (!latch) begin
        register <= {register[6:0], data};
    end
end

	assign btn[3:0] = ~register[3:0];

endmodule

