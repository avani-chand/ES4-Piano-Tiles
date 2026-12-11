module piano_tiles_top (
    input logic data
    // input  logic [3:0] btn_raw,    // Pins 4, 44, 6, 9 (active-low: pulled up to 1, pressed = 0)
    output logic latch,
    output logic controller_clk,
    output logic       hsync,
    output logic       vsync,
    output logic [5:0] vga_rgb
);

    logic            clk_48mhz;
    logic            clk_24mhz;
    logic [3:0]      por_cnt = 4'd0;
    logic            por_reset;
    logic            rst;
    logic [3:0]      btn_inv;
    logic [3:0]      btn_clean;
    logic [3:0]      rand_one_hot;
    logic [3:0][3:0] row_grid;
    logic            game_over;
    logic            video_on;
    logic [9:0]      draw_x, draw_y;
    logic [3:0]      btn;

    // Internal 48 MHz Oscillator
    SB_HFOSC #(
        .CLKHF_DIV("0b00")
    ) osc (
        .CLKHFPU (1'b1),
        .CLKHFEN (1'b1),
        .CLKHF   (clk_48mhz),
        .TRIM0   (1'b0), .TRIM1(1'b0), .TRIM2(1'b0), .TRIM3(1'b0), .TRIM4(1'b0),
        .TRIM5   (1'b0), .TRIM6(1'b0), .TRIM7(1'b0), .TRIM8(1'b0), .TRIM9(1'b0)
    );

    // 24 MHz Pixel Clock
    always_ff @(posedge clk_48mhz) begin
        clk_24mhz <= ~clk_24mhz;
    end

    //Automatic Power-On Reset (holds rst=1 for 15 cycles after programming)
    always_ff @(posedge clk_24mhz) begin
        if (por_cnt != 4'hF)
            por_cnt <= por_cnt + 4'd1;
    end
    assign por_reset = (por_cnt != 4'hF);

    //Invert active-low physical buttons
    assign btn_inv = ~btn_raw;

    //Reset on power-up OR if you press all 4 buttons together to restart
    assign rst = por_reset || (&btn_clean);

    //Button Debouncers (only reset on power-on so they still read buttons)
    genvar i;
    generate
        for (i = 0; i < 4; i++) begin : gen_debouncers
            debouncer u_deb (
                .clk     (clk_24mhz),
                .reset   (por_reset),
                .btn_in  (btn_inv[i]),
                .btn_out (btn_clean[i])
            );
        end
    endgenerate

    //Randomizer
    random_note2 note_generator (
        .clk         (clk_24mhz),
        .reset       (por_reset),
        .sample_tick (1'b1),
        .out         (rand_one_hot)
    );

    //Core Game Logic
    piano_tiles_core u_core (
        .clk          (clk_24mhz),
        .reset        (rst),
        .btn          (btn_clean),
        .rand_one_hot (rand_one_hot),
        .row_grid     (row_grid),
        .game_over    (game_over)
    );

    //VGA Sync
    vga_sync u_vga_sync (
        .clk_24mhz (clk_24mhz),
        .reset     (por_reset),
        .hsync     (hsync),
        .vsync     (vsync),
        .video_on  (video_on),
        .draw_x    (draw_x),
        .draw_y    (draw_y)
    );

    //VGA Pixel Renderer
    piano_tiles_vga u_vga_draw (
        .clk_24mhz (clk_24mhz),
        .video_on  (video_on),
        .draw_x    (draw_x),
        .draw_y    (draw_y),
        .row_grid  (row_grid),
        .game_over (game_over),
        .vga_rgb   (vga_rgb)
    );

    //NES input
    nes (
        .data(data), 
        .btn(btn)
    
    );

endmodule
