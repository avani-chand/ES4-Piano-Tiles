// Plays one melody note (Fur Elise theme) each time a correct tile is hit.
// Notes advance only on correct presses; wrong presses / penalty / menus are silent.
module note_player (
    input  wire       clk,         // 24 MHz
    input  wire       reset,
    input  wire       hit,         // 1-cycle pulse: correct tile pressed
    input  wire [1:0] game_state,
    output wire       audio
);
    localparam STATE_START = 2'd0;
    localparam STATE_PLAY  = 2'd1;

    localparam [5:0]  SONG_LEN    = 6'd35;
    localparam [22:0] NOTE_CYCLES = 23'd5_280_000;   // 220 ms at 24 MHz

    reg  [5:0]  note_idx;      // next note to play
    reg  [15:0] half;          // half-period of current note (24 MHz cycles)
    reg  [15:0] tone_cnt;
    reg  [22:0] len_cnt;       // remaining note time, 0 = silent
    reg         sq;
    reg  [15:0] rom_half;

    // Note ROM: half-period = 24 MHz / (2 * frequency)
    always @(*) begin
        case (note_idx)
            6'd0: rom_half = 16'd18202;  // E5
            6'd1: rom_half = 16'd19285;  // D#5
            6'd2: rom_half = 16'd18202;  // E5
            6'd3: rom_half = 16'd19285;  // D#5
            6'd4: rom_half = 16'd18202;  // E5
            6'd5: rom_half = 16'd24297;  // B4
            6'd6: rom_half = 16'd20431;  // D5
            6'd7: rom_half = 16'd22934;  // C5
            6'd8: rom_half = 16'd27273;  // A4
            6'd9: rom_half = 16'd45867;  // C4
            6'd10: rom_half = 16'd36405;  // E4
            6'd11: rom_half = 16'd27273;  // A4
            6'd12: rom_half = 16'd24297;  // B4
            6'd13: rom_half = 16'd36405;  // E4
            6'd14: rom_half = 16'd28894;  // G#4
            6'd15: rom_half = 16'd24297;  // B4
            6'd16: rom_half = 16'd22934;  // C5
            6'd17: rom_half = 16'd36405;  // E4
            6'd18: rom_half = 16'd18202;  // E5
            6'd19: rom_half = 16'd19285;  // D#5
            6'd20: rom_half = 16'd18202;  // E5
            6'd21: rom_half = 16'd19285;  // D#5
            6'd22: rom_half = 16'd18202;  // E5
            6'd23: rom_half = 16'd24297;  // B4
            6'd24: rom_half = 16'd20431;  // D5
            6'd25: rom_half = 16'd22934;  // C5
            6'd26: rom_half = 16'd27273;  // A4
            6'd27: rom_half = 16'd45867;  // C4
            6'd28: rom_half = 16'd36405;  // E4
            6'd29: rom_half = 16'd27273;  // A4
            6'd30: rom_half = 16'd24297;  // B4
            6'd31: rom_half = 16'd36405;  // E4
            6'd32: rom_half = 16'd22934;  // C5
            6'd33: rom_half = 16'd24297;  // B4
            6'd34: rom_half = 16'd27273;  // A4
            default: rom_half = 16'd0;
        endcase
    end

    // Sequencing and note length
    always @(posedge clk) begin
        if (reset || game_state == STATE_START) begin
            note_idx <= 6'd0;                    // melody restarts every game
            len_cnt  <= 23'd0;
            half     <= 16'd0;
        end else if (game_state != STATE_PLAY) begin
            len_cnt  <= 23'd0;                   // penalty / end: silence
        end else if (hit) begin
            half     <= rom_half;
            len_cnt  <= NOTE_CYCLES;
            note_idx <= (note_idx == SONG_LEN - 6'd1) ? 6'd0 : note_idx + 6'd1;
        end else if (len_cnt != 23'd0) begin
            len_cnt  <= len_cnt - 23'd1;
        end
    end

    // Square wave generator
    always @(posedge clk) begin
        if (hit) begin
            tone_cnt <= 16'd0;
            sq       <= 1'b0;
        end else if (tone_cnt >= half - 16'd1) begin
            tone_cnt <= 16'd0;
            sq       <= ~sq;
        end else begin
            tone_cnt <= tone_cnt + 16'd1;
        end
    end

    assign audio = sq & (len_cnt != 23'd0) & (game_state == STATE_PLAY);
endmodule
