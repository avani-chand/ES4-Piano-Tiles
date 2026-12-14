// Plays one melody note per correct tile hit: the full Fur Elise
// (A theme, B section, trill, A theme, C section, final A theme), then it loops.
// Notes advance only on correct presses; wrong presses / penalty / menus are silent.
// To change the song: edit the case table and set SONG_LEN to the number of entries.
module note_player (
    input  wire       clk,         // 24 MHz
    input  wire       reset,
    input  wire       hit,         // 1-cycle pulse: correct tile pressed
    input  wire [1:0] game_state,
    output wire       audio
);
    localparam STATE_START = 2'd0;
    localparam STATE_PLAY  = 2'd1;

    localparam [7:0]  SONG_LEN    = 8'd239;          // up to 255 notes
    localparam [22:0] NOTE_CYCLES = 23'd5_280_000;   // 220 ms at 24 MHz

    reg  [7:0]  note_idx;      // next note to play
    reg  [15:0] half;          // half-period of current note (24 MHz cycles)
    reg  [15:0] tone_cnt;
    reg  [22:0] len_cnt;       // remaining note time, 0 = silent
    reg         sq;
    reg  [15:0] rom_half;

    // Note ROM: half-period = 24 MHz / (2 * frequency)
    always @(*) begin
        case (note_idx)
            // ---- A theme ----
            8'd0: rom_half = 16'd18202;  // E5
            8'd1: rom_half = 16'd19285;  // D#5
            8'd2: rom_half = 16'd18202;  // E5
            8'd3: rom_half = 16'd19285;  // D#5
            8'd4: rom_half = 16'd18202;  // E5
            8'd5: rom_half = 16'd24297;  // B4
            8'd6: rom_half = 16'd20431;  // D5
            8'd7: rom_half = 16'd22934;  // C5
            8'd8: rom_half = 16'd27273;  // A4
            8'd9: rom_half = 16'd45867;  // C4
            8'd10: rom_half = 16'd36405;  // E4
            8'd11: rom_half = 16'd27273;  // A4
            8'd12: rom_half = 16'd24297;  // B4
            8'd13: rom_half = 16'd36405;  // E4
            8'd14: rom_half = 16'd28894;  // G#4
            8'd15: rom_half = 16'd24297;  // B4
            8'd16: rom_half = 16'd22934;  // C5
            8'd17: rom_half = 16'd36405;  // E4
            8'd18: rom_half = 16'd18202;  // E5
            8'd19: rom_half = 16'd19285;  // D#5
            8'd20: rom_half = 16'd18202;  // E5
            8'd21: rom_half = 16'd19285;  // D#5
            8'd22: rom_half = 16'd18202;  // E5
            8'd23: rom_half = 16'd24297;  // B4
            8'd24: rom_half = 16'd20431;  // D5
            8'd25: rom_half = 16'd22934;  // C5
            8'd26: rom_half = 16'd27273;  // A4
            8'd27: rom_half = 16'd45867;  // C4
            8'd28: rom_half = 16'd36405;  // E4
            8'd29: rom_half = 16'd27273;  // A4
            8'd30: rom_half = 16'd24297;  // B4
            8'd31: rom_half = 16'd36405;  // E4
            8'd32: rom_half = 16'd22934;  // C5
            8'd33: rom_half = 16'd24297;  // B4
            8'd34: rom_half = 16'd27273;  // A4
            // ---- lead-in ----
            8'd35: rom_half = 16'd24297;  // B4
            8'd36: rom_half = 16'd22934;  // C5
            8'd37: rom_half = 16'd20431;  // D5
            // ---- B section ----
            8'd38: rom_half = 16'd18202;  // E5
            8'd39: rom_half = 16'd30613;  // G4
            8'd40: rom_half = 16'd17181;  // F5
            8'd41: rom_half = 16'd18202;  // E5
            8'd42: rom_half = 16'd20431;  // D5
            8'd43: rom_half = 16'd34361;  // F4
            8'd44: rom_half = 16'd18202;  // E5
            8'd45: rom_half = 16'd20431;  // D5
            8'd46: rom_half = 16'd22934;  // C5
            8'd47: rom_half = 16'd36405;  // E4
            8'd48: rom_half = 16'd20431;  // D5
            8'd49: rom_half = 16'd22934;  // C5
            8'd50: rom_half = 16'd24297;  // B4
            8'd51: rom_half = 16'd36405;  // E4
            8'd52: rom_half = 16'd18202;  // E5
            8'd53: rom_half = 16'd36405;  // E4
            8'd54: rom_half = 16'd18202;  // E5
            8'd55: rom_half = 16'd9101;  // E6
            // ---- trill ----
            8'd56: rom_half = 16'd18202;  // E5
            8'd57: rom_half = 16'd19285;  // D#5
            8'd58: rom_half = 16'd18202;  // E5
            8'd59: rom_half = 16'd19285;  // D#5
            8'd60: rom_half = 16'd18202;  // E5
            8'd61: rom_half = 16'd19285;  // D#5
            8'd62: rom_half = 16'd18202;  // E5
            8'd63: rom_half = 16'd19285;  // D#5
            8'd64: rom_half = 16'd18202;  // E5
            8'd65: rom_half = 16'd19285;  // D#5
            // ---- A theme (return) ----
            8'd66: rom_half = 16'd18202;  // E5
            8'd67: rom_half = 16'd19285;  // D#5
            8'd68: rom_half = 16'd18202;  // E5
            8'd69: rom_half = 16'd24297;  // B4
            8'd70: rom_half = 16'd20431;  // D5
            8'd71: rom_half = 16'd22934;  // C5
            8'd72: rom_half = 16'd27273;  // A4
            8'd73: rom_half = 16'd45867;  // C4
            8'd74: rom_half = 16'd36405;  // E4
            8'd75: rom_half = 16'd27273;  // A4
            8'd76: rom_half = 16'd24297;  // B4
            8'd77: rom_half = 16'd36405;  // E4
            8'd78: rom_half = 16'd28894;  // G#4
            8'd79: rom_half = 16'd24297;  // B4
            8'd80: rom_half = 16'd22934;  // C5
            8'd81: rom_half = 16'd36405;  // E4
            8'd82: rom_half = 16'd18202;  // E5
            8'd83: rom_half = 16'd19285;  // D#5
            8'd84: rom_half = 16'd18202;  // E5
            8'd85: rom_half = 16'd19285;  // D#5
            8'd86: rom_half = 16'd18202;  // E5
            8'd87: rom_half = 16'd24297;  // B4
            8'd88: rom_half = 16'd20431;  // D5
            8'd89: rom_half = 16'd22934;  // C5
            8'd90: rom_half = 16'd27273;  // A4
            8'd91: rom_half = 16'd45867;  // C4
            8'd92: rom_half = 16'd36405;  // E4
            8'd93: rom_half = 16'd27273;  // A4
            8'd94: rom_half = 16'd24297;  // B4
            8'd95: rom_half = 16'd36405;  // E4
            8'd96: rom_half = 16'd22934;  // C5
            8'd97: rom_half = 16'd24297;  // B4
            8'd98: rom_half = 16'd27273;  // A4
            // ---- C section: chords ----
            8'd99: rom_half = 16'd22934;  // C5
            8'd100: rom_half = 16'd22934;  // C5
            8'd101: rom_half = 16'd22934;  // C5
            // ---- C section: F major ----
            8'd102: rom_half = 16'd34361;  // F4
            8'd103: rom_half = 16'd27273;  // A4
            8'd104: rom_half = 16'd22934;  // C5
            8'd105: rom_half = 16'd17181;  // F5
            8'd106: rom_half = 16'd18202;  // E5
            8'd107: rom_half = 16'd20431;  // D5
            8'd108: rom_half = 16'd12871;  // A#5
            8'd109: rom_half = 16'd13636;  // A5
            8'd110: rom_half = 16'd15306;  // G5
            8'd111: rom_half = 16'd17181;  // F5
            8'd112: rom_half = 16'd18202;  // E5
            8'd113: rom_half = 16'd20431;  // D5
            8'd114: rom_half = 16'd22934;  // C5
            8'd115: rom_half = 16'd25742;  // A#4
            8'd116: rom_half = 16'd27273;  // A4
            8'd117: rom_half = 16'd25742;  // A#4
            8'd118: rom_half = 16'd27273;  // A4
            8'd119: rom_half = 16'd30613;  // G4
            8'd120: rom_half = 16'd27273;  // A4
            8'd121: rom_half = 16'd25742;  // A#4
            8'd122: rom_half = 16'd22934;  // C5
            8'd123: rom_half = 16'd20431;  // D5
            8'd124: rom_half = 16'd19285;  // D#5
            8'd125: rom_half = 16'd18202;  // E5
            8'd126: rom_half = 16'd18202;  // E5
            8'd127: rom_half = 16'd17181;  // F5
            8'd128: rom_half = 16'd27273;  // A4
            // ---- C section: G pedal ----
            8'd129: rom_half = 16'd22934;  // C5
            8'd130: rom_half = 16'd20431;  // D5
            8'd131: rom_half = 16'd22934;  // C5
            8'd132: rom_half = 16'd24297;  // B4
            8'd133: rom_half = 16'd22934;  // C5
            8'd134: rom_half = 16'd20431;  // D5
            8'd135: rom_half = 16'd24297;  // B4
            8'd136: rom_half = 16'd22934;  // C5
            8'd137: rom_half = 16'd15306;  // G5
            8'd138: rom_half = 16'd30613;  // G4
            8'd139: rom_half = 16'd15306;  // G5
            8'd140: rom_half = 16'd27273;  // A4
            8'd141: rom_half = 16'd15306;  // G5
            8'd142: rom_half = 16'd24297;  // B4
            8'd143: rom_half = 16'd15306;  // G5
            8'd144: rom_half = 16'd30613;  // G4
            8'd145: rom_half = 16'd15306;  // G5
            8'd146: rom_half = 16'd30613;  // G4
            8'd147: rom_half = 16'd15306;  // G5
            8'd148: rom_half = 16'd18202;  // E5
            8'd149: rom_half = 16'd15306;  // G5
            8'd150: rom_half = 16'd11467;  // C6
            8'd151: rom_half = 16'd12149;  // B5
            8'd152: rom_half = 16'd13636;  // A5
            8'd153: rom_half = 16'd15306;  // G5
            8'd154: rom_half = 16'd17181;  // F5
            8'd155: rom_half = 16'd18202;  // E5
            8'd156: rom_half = 16'd20431;  // D5
            8'd157: rom_half = 16'd15306;  // G5
            8'd158: rom_half = 16'd17181;  // F5
            8'd159: rom_half = 16'd20431;  // D5
            8'd160: rom_half = 16'd22934;  // C5
            8'd161: rom_half = 16'd15306;  // G5
            8'd162: rom_half = 16'd30613;  // G4
            8'd163: rom_half = 16'd15306;  // G5
            8'd164: rom_half = 16'd27273;  // A4
            8'd165: rom_half = 16'd15306;  // G5
            8'd166: rom_half = 16'd24297;  // B4
            8'd167: rom_half = 16'd15306;  // G5
            8'd168: rom_half = 16'd30613;  // G4
            8'd169: rom_half = 16'd15306;  // G5
            8'd170: rom_half = 16'd30613;  // G4
            8'd171: rom_half = 16'd15306;  // G5
            8'd172: rom_half = 16'd18202;  // E5
            8'd173: rom_half = 16'd15306;  // G5
            8'd174: rom_half = 16'd11467;  // C6
            8'd175: rom_half = 16'd12149;  // B5
            8'd176: rom_half = 16'd13636;  // A5
            8'd177: rom_half = 16'd15306;  // G5
            8'd178: rom_half = 16'd17181;  // F5
            8'd179: rom_half = 16'd18202;  // E5
            8'd180: rom_half = 16'd20431;  // D5
            8'd181: rom_half = 16'd15306;  // G5
            8'd182: rom_half = 16'd17181;  // F5
            8'd183: rom_half = 16'd20431;  // D5
            8'd184: rom_half = 16'd18202;  // E5
            8'd185: rom_half = 16'd17181;  // F5
            8'd186: rom_half = 16'd18202;  // E5
            8'd187: rom_half = 16'd19285;  // D#5
            8'd188: rom_half = 16'd18202;  // E5
            8'd189: rom_half = 16'd24297;  // B4
            8'd190: rom_half = 16'd18202;  // E5
            8'd191: rom_half = 16'd19285;  // D#5
            8'd192: rom_half = 16'd18202;  // E5
            8'd193: rom_half = 16'd24297;  // B4
            8'd194: rom_half = 16'd18202;  // E5
            8'd195: rom_half = 16'd19285;  // D#5
            8'd196: rom_half = 16'd18202;  // E5
            8'd197: rom_half = 16'd24297;  // B4
            8'd198: rom_half = 16'd18202;  // E5
            8'd199: rom_half = 16'd19285;  // D#5
            8'd200: rom_half = 16'd18202;  // E5
            8'd201: rom_half = 16'd24297;  // B4
            8'd202: rom_half = 16'd18202;  // E5
            8'd203: rom_half = 16'd19285;  // D#5
            8'd204: rom_half = 16'd18202;  // E5
            // ---- A theme (final) ----
            8'd205: rom_half = 16'd19285;  // D#5
            8'd206: rom_half = 16'd18202;  // E5
            8'd207: rom_half = 16'd19285;  // D#5
            8'd208: rom_half = 16'd18202;  // E5
            8'd209: rom_half = 16'd24297;  // B4
            8'd210: rom_half = 16'd20431;  // D5
            8'd211: rom_half = 16'd22934;  // C5
            8'd212: rom_half = 16'd27273;  // A4
            8'd213: rom_half = 16'd45867;  // C4
            8'd214: rom_half = 16'd36405;  // E4
            8'd215: rom_half = 16'd27273;  // A4
            8'd216: rom_half = 16'd24297;  // B4
            8'd217: rom_half = 16'd36405;  // E4
            8'd218: rom_half = 16'd28894;  // G#4
            8'd219: rom_half = 16'd24297;  // B4
            8'd220: rom_half = 16'd22934;  // C5
            8'd221: rom_half = 16'd36405;  // E4
            8'd222: rom_half = 16'd18202;  // E5
            8'd223: rom_half = 16'd19285;  // D#5
            8'd224: rom_half = 16'd18202;  // E5
            8'd225: rom_half = 16'd19285;  // D#5
            8'd226: rom_half = 16'd18202;  // E5
            8'd227: rom_half = 16'd24297;  // B4
            8'd228: rom_half = 16'd20431;  // D5
            8'd229: rom_half = 16'd22934;  // C5
            8'd230: rom_half = 16'd27273;  // A4
            8'd231: rom_half = 16'd45867;  // C4
            8'd232: rom_half = 16'd36405;  // E4
            8'd233: rom_half = 16'd27273;  // A4
            8'd234: rom_half = 16'd24297;  // B4
            8'd235: rom_half = 16'd36405;  // E4
            8'd236: rom_half = 16'd22934;  // C5
            8'd237: rom_half = 16'd24297;  // B4
            8'd238: rom_half = 16'd27273;  // A4
            default: rom_half = 16'd0;
        endcase
    end

    // Sequencing and note length
    always @(posedge clk) begin
        if (reset || game_state == STATE_START) begin
            note_idx <= 8'd0;                    // melody restarts every game
            len_cnt  <= 23'd0;
            half     <= 16'd0;
        end else if (game_state != STATE_PLAY) begin
            len_cnt  <= 23'd0;                   // penalty / end: silence
        end else if (hit) begin
            half     <= rom_half;
            len_cnt  <= NOTE_CYCLES;
            note_idx <= (note_idx == SONG_LEN - 8'd1) ? 8'd0 : note_idx + 8'd1;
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
