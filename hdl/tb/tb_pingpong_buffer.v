//==============================================================================
// Testbench: tb_pingpong_buffer
//==============================================================================
// Description:
//   Comprehensive testbench for ping-pong buffer module.
//   Tests buffer switching, read/write operations, and data integrity.
//
// Test Scenarios:
//   1. Reset behavior
//   2. Writing 256 samples to first buffer
//   3. Automatic buffer switching
//   4. Reading from one buffer while writing to another
//   5. Data integrity verification
//   6. Multiple buffer switches
//
// Author: Claude (Anthropic)
// Date: 2025-11-11
//==============================================================================

`timescale 1ns / 1ps

module tb_pingpong_buffer;

    //==========================================================================
    // Parameters
    //==========================================================================
    parameter WIDTH = 24;
    parameter DEPTH = 256;
    parameter ADDR_WIDTH = 8;
    parameter CLK_PERIOD = 37;  // 27 MHz = 37.037 ns period

    //==========================================================================
    // DUT Signals
    //==========================================================================
    reg                     clk;
    reg                     rst_n;
    reg  [WIDTH-1:0]        write_data;
    reg                     write_valid;
    wire                    write_ready;
    reg  [ADDR_WIDTH-1:0]   read_addr;
    reg                     read_en;
    wire [WIDTH-1:0]        read_data;
    wire                    buffer_ready;

    //==========================================================================
    // Test Variables
    //==========================================================================
    integer                 i;
    integer                 errors;
    reg  [WIDTH-1:0]        expected_data;
    reg  [WIDTH-1:0]        test_pattern [0:DEPTH-1];

    //==========================================================================
    // DUT Instantiation
    //==========================================================================
    pingpong_buffer #(
        .WIDTH      (WIDTH),
        .DEPTH      (DEPTH),
        .ADDR_WIDTH (ADDR_WIDTH)
    ) dut (
        .clk_i              (clk),
        .rst_ni             (rst_n),
        .write_data_i       (write_data),
        .write_valid_i      (write_valid),
        .write_ready_o      (write_ready),
        .read_addr_i        (read_addr),
        .read_en_i          (read_en),
        .read_data_o        (read_data),
        .buffer_ready_o     (buffer_ready)
    );

    //==========================================================================
    // Clock Generation
    //==========================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //==========================================================================
    // Test Stimulus
    //==========================================================================
    initial begin
        // Initialize signals
        rst_n = 0;
        write_data = 0;
        write_valid = 0;
        read_addr = 0;
        read_en = 0;
        errors = 0;

        // Generate test pattern
        for (i = 0; i < DEPTH; i = i + 1) begin
            test_pattern[i] = i + 24'h100;  // Simple incrementing pattern
        end

        // Display test start
        $display("==============================================================================");
        $display("Ping-Pong Buffer Testbench");
        $display("==============================================================================");
        $display("Time: %0t - Starting test...", $time);

        // Apply reset
        $display("Time: %0t - Applying reset...", $time);
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        //======================================================================
        // Test 1: Write 256 samples to first buffer
        //======================================================================
        $display("\n[TEST 1] Writing 256 samples to first buffer...");
        for (i = 0; i < DEPTH; i = i + 1) begin
            @(posedge clk);
            write_data = test_pattern[i];
            write_valid = 1;
            if (!write_ready) begin
                $display("ERROR: write_ready deasserted at sample %0d", i);
                errors = errors + 1;
            end
        end
        @(posedge clk);
        write_valid = 0;

        // Check buffer_ready signal
        repeat(2) @(posedge clk);
        if (!buffer_ready) begin
            $display("ERROR: buffer_ready not asserted after 256 samples");
            errors = errors + 1;
        end else begin
            $display("PASS: buffer_ready asserted correctly");
        end

        //======================================================================
        // Test 2: Read from first buffer while writing to second
        //======================================================================
        $display("\n[TEST 2] Reading from first buffer while writing to second...");

        // Fork read and write operations
        fork
            // Write second buffer
            begin
                repeat(3) @(posedge clk);
                for (i = 0; i < DEPTH; i = i + 1) begin
                    @(posedge clk);
                    write_data = test_pattern[i] + 24'h1000;  // Different pattern
                    write_valid = 1;
                end
                @(posedge clk);
                write_valid = 0;
            end

            // Read first buffer
            begin
                read_en = 1;
                for (i = 0; i < DEPTH; i = i + 1) begin
                    @(posedge clk);
                    read_addr = i;
                    @(posedge clk);  // Wait one cycle for data (bypass mode)
                    #1;  // Small delay for signal propagation
                    expected_data = test_pattern[i];
                    if (read_data !== expected_data) begin
                        $display("ERROR: Read mismatch at addr %0d - Expected: 0x%h, Got: 0x%h",
                                 i, expected_data, read_data);
                        errors = errors + 1;
                    end
                end
                read_en = 0;
                if (errors == 0) begin
                    $display("PASS: All 256 samples read correctly from first buffer");
                end
            end
        join

        //======================================================================
        // Test 3: Verify second buffer switch
        //======================================================================
        $display("\n[TEST 3] Verifying second buffer switch...");
        repeat(2) @(posedge clk);
        if (!buffer_ready) begin
            $display("ERROR: buffer_ready not asserted after second buffer fill");
            errors = errors + 1;
        end else begin
            $display("PASS: Second buffer switch successful");
        end

        //======================================================================
        // Test 4: Read from second buffer
        //======================================================================
        $display("\n[TEST 4] Reading from second buffer...");
        read_en = 1;
        for (i = 0; i < DEPTH; i = i + 1) begin
            @(posedge clk);
            read_addr = i;
            @(posedge clk);  // Wait one cycle for data
            #1;
            expected_data = test_pattern[i] + 24'h1000;
            if (read_data !== expected_data) begin
                $display("ERROR: Read mismatch at addr %0d - Expected: 0x%h, Got: 0x%h",
                         i, expected_data, read_data);
                errors = errors + 1;
            end
        end
        read_en = 0;

        if (errors == 0) begin
            $display("PASS: All 256 samples read correctly from second buffer");
        end

        //======================================================================
        // Test 5: Write third buffer (verify continuous operation)
        //======================================================================
        $display("\n[TEST 5] Testing continuous operation with third buffer...");
        for (i = 0; i < DEPTH; i = i + 1) begin
            @(posedge clk);
            write_data = 24'hABCDEF - i;  // Different pattern
            write_valid = 1;
        end
        @(posedge clk);
        write_valid = 0;

        repeat(2) @(posedge clk);
        if (!buffer_ready) begin
            $display("ERROR: buffer_ready not asserted after third buffer fill");
            errors = errors + 1;
        end else begin
            $display("PASS: Third buffer switch successful");
        end

        //======================================================================
        // Test Summary
        //======================================================================
        repeat(10) @(posedge clk);
        $display("\n==============================================================================");
        $display("Test Summary");
        $display("==============================================================================");
        if (errors == 0) begin
            $display("ALL TESTS PASSED!");
        end else begin
            $display("TESTS FAILED - %0d errors detected", errors);
        end
        $display("==============================================================================\n");

        // Finish simulation
        $finish;
    end

    //==========================================================================
    // Waveform Dump (for GTKWave or similar)
    //==========================================================================
    initial begin
        $dumpfile("tb_pingpong_buffer.vcd");
        $dumpvars(0, tb_pingpong_buffer);
    end

    //==========================================================================
    // Timeout Watchdog
    //==========================================================================
    initial begin
        #100000;  // 100 us timeout
        $display("\nERROR: Simulation timeout!");
        $finish;
    end

endmodule
