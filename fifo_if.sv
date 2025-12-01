interface fifo_if (input logic clk);
	logic rst_n;
	logic wr_en;
	logic rd_en;
	logic [7:0] data_in;
	logic [7:0] data_out;
	logic full;
	logic empty;
	logic [4:0] used_count;
endinterface