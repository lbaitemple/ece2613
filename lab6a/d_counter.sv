`timescale 1ns / 1ps

module #(parameter BIT_SIZE=18) d_counter (output logic [1:0] ms_bits, input logic clk, input logic rst);

	// signals for 17 bit counter
	logic [BIT_SIZE-1:0] count, next_count;

	// assign the most significant bits
	assign ms_bits = count[BIT_SIZE-1:BIT_SIZE-2];

	// synchronous logic


	// combinational logic

endmodule
