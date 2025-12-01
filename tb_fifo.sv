// tb_fifo.sv
`timescale 1ns/1ps
module tb_fifo;
    // Clock
    logic clk;
    initial clk = 0;
    always #5 clk = ~clk; // 10ns period -> 100MHz simulation clock

    // Interface instance
    fifo_if fifo_bus(clk);

    // DUT instance
    fifo #(.DATA_WIDTH(8), .DEPTH(16), .PTR_WIDTH(4)) dut (
        .clk(clk),
        .rst_n(fifo_bus.rst_n),
        .wr_en(fifo_bus.wr_en),
        .rd_en(fifo_bus.rd_en),
        .data_in(fifo_bus.data_in),
        .data_out(fifo_bus.data_out),
        .full(fifo_bus.full),
        .empty(fifo_bus.empty),
        .used_count(fifo_bus.used_count)
    );

    // ===== Transaction class =====
    class trans;
        rand bit [7:0] data;
        rand bit       do_write;
        function new(); endfunction
    endclass

    // ===== Driver =====
    class driver;
        // NOTE: use virtual interface type inside class
        virtual fifo_if vif;
        function new(virtual fifo_if vif_in);
            vif = vif_in;
        endfunction

        // write byte: assert wr_en for one cycle with data
        task write_byte(bit [7:0] b);
            @(posedge vif.clk);
            vif.data_in <= b;
            vif.wr_en <= 1'b1;
            @(posedge vif.clk);
            vif.wr_en <= 1'b0;
        endtask

        // issue read request: assert rd_en one cycle
        task read_req();
            @(posedge vif.clk);
            vif.rd_en <= 1'b1;
            @(posedge vif.clk);
            vif.rd_en <= 1'b0;
        endtask
    endclass

    // ===== Monitor =====
    class monitor;
        virtual fifo_if vif;
        mailbox mon_mbox;
        function new(virtual fifo_if vif_in, mailbox m);
            vif = vif_in;
            mon_mbox = m;
        endfunction

        task monitor_proc();
            forever begin
                @(posedge vif.clk);
                if (vif.wr_en && !vif.full) begin
                    mon_mbox.put({1'b1, vif.data_in}); // write event
                end
                if (vif.rd_en && !vif.empty) begin
                    @(posedge vif.clk); // read data available next cycle
                    mon_mbox.put({1'b0, vif.data_out}); // read event
                end
            end
        endtask
    endclass

    // ===== Scoreboard =====
    class scoreboard;
        mailbox sb_mbox;
        bit [7:0] ref_q[$]; // dynamic queue
        function new(mailbox m);
            sb_mbox = m;
        endfunction

        task sb_proc();
            forever begin
                bit [8:0] evt;
                sb_mbox.get(evt);
                if (evt[8] == 1'b1) begin
                    ref_q.push_back(evt[7:0]);
                end else begin
                    if (ref_q.size() == 0) begin
                        $error("Scoreboard: Read observed but reference queue empty");
                    end else begin
                        bit [7:0] expected = ref_q.pop_front();
                        if (expected !== evt[7:0]) begin
                            $error("Data mismatch! expected %0h got %0h", expected, evt[7:0]);
                        end
                    end
                end
            end
        endtask
    endclass

    // ===== Coverage =====
    covergroup cg @(posedge clk);
        option.per_instance = 1;
        coverpoint fifo_bus.full;
        coverpoint fifo_bus.empty;
        coverpoint fifo_bus.used_count {
            bins low = {0};
            bins half = {8};
            bins full = {16};
        }
        cross fifo_bus.full, fifo_bus.empty;
    endgroup

    // TB objects
    driver drv;
    monitor mon;
    scoreboard sb;
    mailbox mbox;
    cg cg_inst;

    // TB init
    initial begin
        mbox = new();
        // pass the interface instance as a virtual interface handle
        drv = new(fifo_bus);
        mon = new(fifo_bus, mbox);
        sb  = new(mbox);
        cg_inst = new();

        // reset
        fifo_bus.rst_n = 1'b0;
        fifo_bus.wr_en = 1'b0;
        fifo_bus.rd_en = 1'b0;
        fifo_bus.data_in = 8'h00;
        repeat (5) @(posedge clk);
        fifo_bus.rst_n = 1'b1;

        // start monitor and scoreboard
        fork
            mon.monitor_proc();
            sb.sb_proc();
        join_none

        // tests
        $display("Starting tests...");
        test_reset();
        test_basic_write_read();
        test_full_empty();
        test_random_stress(2000);

        #100;
        $display("All tests complete.");
        cg_inst.sample();
        $finish;
    end

    // ===== Testcases =====
    task test_reset();
        $display("TC: Reset test");
        assert (fifo_bus.empty) else $error("Reset test failed: FIFO not empty after reset");
        assert (!fifo_bus.full) else $error("Reset test failed: FIFO full after reset");
        #10;
    endtask

    task test_basic_write_read();
        $display("TC: Basic write/read");
        for (int i=0; i<5; i++) begin
            drv.write_byte(i + 8'h10);
            @(posedge clk);
        end
        for (int i=0; i<5; i++) begin
            drv.read_req();
            @(posedge clk);
        end
        #10;
    endtask

    task test_full_empty();
        $display("TC: Full/Empty behavior");
        for (int i=0; i<16; i++) begin
            drv.write_byte(8'hA0 + i);
            @(posedge clk);
        end
        @(posedge clk);
        assert (fifo_bus.full) else $error("Full test failed: FIFO not full after writes");
        drv.write_byte(8'hFF); // attempt write when full (DUT should ignore)
        @(posedge clk);
        for (int i=0; i<16; i++) begin
            drv.read_req();
            @(posedge clk);
        end
        #10;
    endtask

    task automatic test_random_stress(int cycles);
    $display("TC: Random stress for %0d cycles", cycles);
    for (int i=0; i<cycles; i++) begin
        bit do_wr = ($urandom_range(0,1) == 1);
        bit do_rd = ($urandom_range(0,1) == 1);
        if (do_wr && !fifo_bus.full) begin
            drv.write_byte($urandom_range(0,255));
        end
        if (do_rd && !fifo_bus.empty) begin
            drv.read_req();
            @(posedge clk);
        end
        @(posedge clk);
    end
    #10;
endtask


endmodule
