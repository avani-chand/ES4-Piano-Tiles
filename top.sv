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
      out  <= 4'b0000;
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
  input  logic       button,
  output logic [3:0] out
);
  logic       clk;
  logic [1:0] button_sync;
  logic       button_prev;
  logic       button_pressed;
  logic [3:0] note_value;

  // Synchronize the asynchronous button input and detect its rising edge.
  always_ff @(posedge clk) begin
    if (reset) begin
      button_sync   <= 2'b00;
      button_prev   <= 1'b0;
      button_pressed <= 1'b0;
    end else begin
      button_sync   <= {button_sync[0], button};
      button_prev   <= button_sync[1];
      button_pressed <= button_sync[1] && !button_prev;
    end
  end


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
    .sample_tick (button_pressed),
    .out         (note_value)
  );

  assign out = ~note_value;
endmodule
