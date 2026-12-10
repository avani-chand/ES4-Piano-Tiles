module score (
    input  logic        clk,
    input  logic [10:0] addr,
    output logic [5:0]  data
);
    logic [5:0] data_comb;

    always_ff @(posedge clk) begin
        data <= data_comb;
    end

    always_comb begin
        case (addr)
            // Paste all 2000 "11'b...: data_comb = 6'b......;" lines here
            default: data_comb = 6'b000000;
        endcase
    end
endmodule