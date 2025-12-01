module fifo #(
	parameter DATA_WIDTH = 8,
	parameter DEPTH = 16,
	parameter PTR_WIDTH = 4
	)(
	
	input logic clk,
	input logic rst_n,
	input logic wr_en,
	input logic rd_en,
	input logic [DATA_WIDTH-1: 0] data_in,
	output logic [DATA_WIDTH-1:0] data_out,
	output logic full,
	output logic empty,
	output logic [PTR_WIDTH:0] used_count);
	
	//memory array
	logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];
	
	//pointers and counters
	logic [PTR_WIDTH-1:0] wr_ptr, rd_ptr;
	logic [PTR_WIDTH:0] wr_cnt, rd_cnt;
	
	//write process
	
	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			wr_ptr <= '0;
			wr_cnt <= '0;
		end else begin
			if (wr_en && !full) begin
				mem[wr_ptr] <= data_in;
				wr_ptr <= wr_ptr + 1'b1;
				wr_cnt <= wr_cnt + 1'b1;
			end
		end
	end
	
	// read process
	logic [DATA_WIDTH-1:0] data_out_reg;
	
	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			rd_ptr <='0;
			rd_cnt <='0;
			data_out_reg <='0;
		end else begin
			if (rd_en && !empty) begin
				data_out_reg <=mem[rd_ptr];
				rd_ptr<= rd_ptr+1'b1;
				rd_cnt<= rd_cnt+1'b1;
			end
		end
	end
	
	
	assign data_out = data_out_reg;
	
	//comput used count and empty signals
	
	always_comb begin
		used_count = wr_cnt - rd_cnt;
		full = (used_count == DEPTH);
		empty = (used_count == 0);
	end
endmodule