/*
module random_note (
  input  logic        clk,
  input  logic        reset,
  input  logic        sample_tick,
  output logic [15:0] out
);
  logic [15:0] lfsr;

  always_ff @(posedge clk) begin
    if (reset) begin
      out  <= 16'b0;
      lfsr <= 16'hACE1;
    end else if (sample_tick) begin
      // A 16-bit Galois LFSR provides a synthesizable pseudo-random sequence.
      lfsr <= (lfsr >> 1) ^ (lfsr[0] ? 16'hB400 : 16'h0000);

      case (lfsr[1:0])
        2'd0: out <= {out[11:0], 4'b1000};
        2'd1: out <= {out[11:0], 4'b0100};
        2'd2: out <= {out[11:0], 4'b0010};
        2'd3: out <= {out[11:0], 4'b0001};
      endcase
    end
  end
endmodule
*/

module random_note2 (
  input  logic       clk,
  input  logic       reset,
  input  logic       sample_tick,
  output logic [3:0] out
);
  logic [15:0] lfsr;

  always_ff @(posedge clk) begin
    if (reset) begin
      // Start with a valid target so the first button press can be checked.
      out  <= 4'b1000;
      lfsr <= 16'hACE1;
    end else if (sample_tick) begin
      // A 16-bit Galois LFSR provides a synthesizable pseudo-random sequence.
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

module top (
  input  logic       reset,
  input  logic       b1,
  input  logic       b2,
  input  logic       b3,
  input  logic       b4,
  output logic [3:0] out
);
  logic       clk;
  logic [3:0] button_meta;
  logic [3:0] button_sync;
  logic [3:0] button_prev;
  logic [3:0] button_pressed;
  logic [3:0] note_value;
  logic       correct_press;

  // The board buttons have pull-ups, so a press is a falling edge.
  // Vector bit order matches the note encoding: b1=1000 through b4=0001.
  always_ff @(posedge clk) begin
    if (reset) begin
      button_meta    <= 4'b1111;
      button_sync    <= 4'b1111;
      button_prev    <= 4'b1111;
      button_pressed <= 4'b0000;
    end else begin
      button_meta    <= {b1, b2, b3, b4};
      button_sync    <= button_meta;
      button_prev    <= button_sync;
      button_pressed <= button_prev & ~button_sync;
    end
  end

  assign correct_press = |(button_pressed & note_value);

  SB_HFOSC #(
    .CLKHF_DIV("0b00")
  ) osc (
    .CLKHFPU (1'b1),
    .CLKHFEN (1'b1),
    .CLKHF   (clk),
    .TRIM0   (1'b0),
    .TRIM1   (1'b0),
    .TRIM2   (1'b0),
    .TRIM3   (1'b0),
    .TRIM4   (1'b0),
    .TRIM5   (1'b0),
    .TRIM6   (1'b0),
    .TRIM7   (1'b0),
    .TRIM8   (1'b0),
    .TRIM9   (1'b0)
  );

  random_note2 note_generator (
    .clk         (clk),
    .reset       (reset),
    .sample_tick (correct_press),
    .out         (note_value)
  );

  assign out = ~note_value;
endmodule
