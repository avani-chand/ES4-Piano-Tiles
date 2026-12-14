// Top-level module for FPGA Piano Tiles (VGA, NES + pushbutton input, and audio)
module piano_tiles_top (
    input wire [3:0] btn_raw,
    input wire data,
    output wire latch,
    output wire controller_clk,
    output wire hsync,
    output wire vsync,
    output wire [5:0] vga_rgb,
    output wire audio
);

    wire clk_48mhz;
    wire [3:0] nes_clean;
    reg clk_24mhz = 1'b0;
    reg [3:0] por_cnt = 4'd0;
    wire por_reset;
    wire rst;

    wire [3:0] btn_inv;
    wire [3:0] btn_clean;
    wire [3:0] nes_btn_raw;
    wire [3:0] nes_btn;
    wire [3:0] btn_combined;
    wire [3:0] rand_one_hot;
    wire [15:0] row_grid;

    wire [1:0] game_state;
    wire [11:0] score;
    wire [11:0] high_score;
    wire [5:0] time_left;
    wire is_new_high;
    wire correct_hit;

    wire video_on;
    wire [9:0] draw_x;
    wire [9:0] draw_y;

    // On-chip 48 MHz oscillator
    SB_HFOSC #(
        .CLKHF_DIV("0b00")
    ) osc (
        .CLKHFPU(1'b1),
        .CLKHFEN(1'b1),
        .CLKHF(clk_48mhz),
        .TRIM0(1'b0), .TRIM1(1'b0), .TRIM2(1'b0), .TRIM3(1'b0), .TRIM4(1'b0),
        .TRIM5(1'b0), .TRIM6(1'b0), .TRIM7(1'b0), .TRIM8(1'b0), .TRIM9(1'b0)
    );

    // Divide 48 MHz down to 24 MHz for VGA and game logic
    always @(posedge clk_48mhz) begin
        clk_24mhz <= ~clk_24mhz;
    end

    // Hold reset briefly on startup so registers initialize cleanly
    always @(posedge clk_24mhz) begin
        if (por_cnt != 4'hF)
            por_cnt <= por_cnt + 4'd1;
    end
    assign por_reset = (por_cnt != 4'hF);

    // Physical buttons are active-low; mask out NES if unplugged (all 1s)
    assign btn_inv = ~btn_raw;
    assign nes_btn = (nes_btn_raw == 4'b1111) ? 4'b0000 : nes_btn_raw;
    // Allow either physical buttons or NES D-pad to play
    assign btn_combined = btn_clean | nes_clean;
    // Reset on power-up or if all 4 physical buttons are held together
    assign rst = por_reset || (&btn_clean);

    // Synchronize and debounce physical pushbuttons
    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : gen_debouncers
            debouncer u_deb (
                .clk(clk_24mhz),
                .reset(por_reset),
                .btn_in(btn_inv[i]),
                .btn_out(btn_clean[i])
            );
        end
    endgenerate

    // Synchronize and debounce NES controller inputs into 24 MHz domain
    generate
        for (i = 0; i < 4; i = i + 1) begin : gen_nes_debouncers
            debouncer u_nes_deb (
                .clk(clk_24mhz),
                .reset(por_reset),
                .btn_in(nes_btn[i]),
                .btn_out(nes_clean[i])
            );
        end
    endgenerate

    // Poll NES controller shift register at 48 MHz
    nes u_nes (
        .clk_48mhz(clk_48mhz),
        .data(data),
        .latch(latch),
        .controller_clk(controller_clk),
        .btn(nes_btn_raw)
    );

    // Generate next random one-hot tile row
    random_note2 note_generator (
        .clk(clk_24mhz),
        .reset(por_reset),
        .sample_tick(1'b1),
        .out(rand_one_hot)
    );

    // Main game state machine, tile grid, timer, and score tracker
    piano_tiles_core u_core (
        .clk(clk_24mhz),
        .reset(rst),
        .btn(btn_combined),
        .rand_one_hot(rand_one_hot),
        .row_grid(row_grid),
        .game_state(game_state),
        .score(score),
        .high_score(high_score),
        .time_left(time_left),
        .is_new_high(is_new_high),
        .correct_hit(correct_hit)
    );

    // Play Fur Elise notes on each valid tile press
    note_player u_audio (
        .clk(clk_24mhz),
        .reset(rst),
        .hit(correct_hit),
        .game_state(game_state),
        .audio(audio)
    );

    // Generate 640x480 VGA sync pulses and pixel coordinates
    vga_sync u_vga_sync (
        .clk_24mhz(clk_24mhz),
        .reset(por_reset),
        .hsync(hsync),
        .vsync(vsync),
        .video_on(video_on),
        .draw_x(draw_x),
        .draw_y(draw_y)
    );

    // Render tiles, arrows, HUD text, and menu screens
    piano_tiles_vga u_vga_draw (
        .clk_24mhz(clk_24mhz),
        .video_on(video_on),
        .draw_x(draw_x),
        .draw_y(draw_y),
        .row_grid(row_grid),
        .game_state(game_state),
        .score(score),
        .high_score(high_score),
        .time_left(time_left),
        .is_new_high(is_new_high),
        .vga_rgb(vga_rgb)
    );

endmodule
