//==============================================================================
// Module: pingpong_buffer
//==============================================================================
// Description:
//   Dual-buffer ping-pong RAM module for real-time audio sample buffering.
//   Implements a ping-pong buffering scheme where one buffer is written to
//   while the other is read from, then they swap roles when the write buffer
//   is full.
//
// Operation:
//   - Captures 24-bit audio samples from I²S microphone interface
//   - Stores 256 samples in one buffer while FFT reads from the other
//   - Automatically switches buffers when 256 samples are collected
//   - Write side controls buffer switching
//   - Provides buffer-ready signal to FFT module
//
// Target Device: Tang Nano 20K (Gowin GW2AR-LV18QN88C8/I7)
// Clock: 27 MHz system clock
// Reset: Active-low synchronous reset
//
// Author: Claude (Anthropic)
// Date: 2025-11-11
//==============================================================================

module pingpong_buffer #(
    parameter WIDTH = 24,           // Data width (24-bit audio samples)
    parameter DEPTH = 256,          // Buffer depth (256 samples)
    parameter ADDR_WIDTH = 8        // Address width (log2(256) = 8)
) (
    //==========================================================================
    // Clock and Reset
    //==========================================================================
    input  wire                     clk_i,          // System clock (27 MHz)
    input  wire                     rst_ni,         // Active-low synchronous reset

    //==========================================================================
    // Write Interface (from I²S Microphone Sampler)
    //==========================================================================
    input  wire [WIDTH-1:0]         write_data_i,   // Audio sample data
    input  wire                     write_valid_i,  // Write data valid
    output wire                     write_ready_o,  // Ready to accept data

    //==========================================================================
    // Read Interface (to FFT Module)
    //==========================================================================
    input  wire [ADDR_WIDTH-1:0]    read_addr_i,    // Read address (0-255)
    input  wire                     read_en_i,      // Read enable
    output wire [WIDTH-1:0]         read_data_o,    // Read data output
    output wire                     buffer_ready_o  // Buffer ready for FFT
);

    //==========================================================================
    // Internal Signals
    //==========================================================================

    // Buffer control
    reg                             write_buffer_select;    // 0=RAM0, 1=RAM1
    reg  [ADDR_WIDTH-1:0]           write_addr;             // Write address counter
    reg                             buffer_full;            // Current buffer full flag
    reg                             buffer_ready;           // Buffer ready for reading

    // RAM control signals
    wire                            ram0_we;                // RAM0 write enable
    wire                            ram1_we;                // RAM1 write enable
    wire [13:0]                     ram0_addr;              // RAM0 address (14-bit)
    wire [13:0]                     ram1_addr;              // RAM1 address (14-bit)
    wire [WIDTH-1:0]                ram0_dout;              // RAM0 data output
    wire [WIDTH-1:0]                ram1_dout;              // RAM1 data output

    //==========================================================================
    // Write Control Logic
    //==========================================================================

    // Write address counter
    // Counts from 0 to 255, then wraps and switches buffers
    always @(posedge clk_i) begin
        if (!rst_ni) begin
            write_addr <= {ADDR_WIDTH{1'b0}};
            buffer_full <= 1'b0;
        end else begin
            if (write_valid_i && write_ready_o) begin
                if (write_addr == (DEPTH - 1)) begin
                    write_addr <= {ADDR_WIDTH{1'b0}};
                    buffer_full <= 1'b1;            // Signal buffer is full
                end else begin
                    write_addr <= write_addr + 1'b1;
                    buffer_full <= 1'b0;
                end
            end else begin
                buffer_full <= 1'b0;
            end
        end
    end

    // Buffer select control
    // Switches between buffers when current buffer is full
    always @(posedge clk_i) begin
        if (!rst_ni) begin
            write_buffer_select <= 1'b0;        // Start with RAM0 for writing
            buffer_ready <= 1'b0;
        end else begin
            if (buffer_full) begin
                write_buffer_select <= ~write_buffer_select;    // Toggle buffer
                buffer_ready <= 1'b1;                           // Signal buffer ready
            end else if (buffer_ready && read_en_i) begin
                // Clear buffer_ready when FFT starts reading
                buffer_ready <= 1'b1;   // Keep high until next switch
            end
        end
    end

    // Write ready signal
    // Always ready to accept data (buffers switch automatically)
    assign write_ready_o = 1'b1;

    //==========================================================================
    // RAM Write Enable Control
    //==========================================================================

    // Generate write enables based on buffer select
    assign ram0_we = write_valid_i && !write_buffer_select;    // Write to RAM0
    assign ram1_we = write_valid_i &&  write_buffer_select;    // Write to RAM1

    //==========================================================================
    // RAM Address Multiplexing
    //==========================================================================

    // RAM0 address: write_addr when writing to RAM0, read_addr when reading
    assign ram0_addr = write_buffer_select ?
                       {{(14-ADDR_WIDTH){1'b0}}, read_addr_i} :    // Reading from RAM0
                       {{(14-ADDR_WIDTH){1'b0}}, write_addr};      // Writing to RAM0

    // RAM1 address: write_addr when writing to RAM1, read_addr when reading
    assign ram1_addr = write_buffer_select ?
                       {{(14-ADDR_WIDTH){1'b0}}, write_addr} :     // Writing to RAM1
                       {{(14-ADDR_WIDTH){1'b0}}, read_addr_i};     // Reading from RAM1

    //==========================================================================
    // Read Data Multiplexing
    //==========================================================================

    // Read from the buffer that's NOT being written to
    assign read_data_o = write_buffer_select ? ram0_dout : ram1_dout;

    // Buffer ready signal for FFT module
    assign buffer_ready_o = buffer_ready;

    //==========================================================================
    // RAM Instantiation - Buffer 0
    //
    // Gowin Single-Port RAM configured for ping-pong buffer operation.
    // Configuration:
    //   - BYPASS mode (READ_MODE=0): Data available same cycle (low latency)
    //   - NORMAL write mode (WRITE_MODE=00): Standard write operation
    //   - Clock enable (CE) always active for continuous operation
    //   - Output clock enable (OCE) disabled for bypass mode
    //==========================================================================
    SP pingpong_buffer_ram0 (
        .CLK    (clk_i),            // System clock
        .CE     (1'b1),             // Clock enable always on
        .OCE    (1'b0),             // Output clock enable (bypass mode)
        .RESET  (1'b0),             // Synchronous reset (using rst_ni instead)
        .WRE    (ram0_we),          // Write enable
        .BLKSEL (3'b000),           // Block select
        .AD     (ram0_addr),        // 14-bit address
        .DI     (write_data_i),     // Data input
        .DO     (ram0_dout)         // Data output
    );
    defparam pingpong_buffer_ram0.BIT_WIDTH  = WIDTH;   // Data width configuration
    defparam pingpong_buffer_ram0.READ_MODE  = 1'b0;    // BYPASS mode for low latency
    defparam pingpong_buffer_ram0.WRITE_MODE = 2'b00;   // NORMAL write mode
    defparam pingpong_buffer_ram0.BLK_SEL    = 3'b000;  // Block selection

    //==========================================================================
    // RAM Instantiation - Buffer 1
    //
    // Second Gowin Single-Port RAM for ping-pong buffer operation.
    // Configured identically to Buffer 0.
    //==========================================================================
    SP pingpong_buffer_ram1 (
        .CLK    (clk_i),            // System clock
        .CE     (1'b1),             // Clock enable always on
        .OCE    (1'b0),             // Output clock enable (bypass mode)
        .RESET  (1'b0),             // Synchronous reset (using rst_ni instead)
        .WRE    (ram1_we),          // Write enable
        .BLKSEL (3'b000),           // Block select
        .AD     (ram1_addr),        // 14-bit address
        .DI     (write_data_i),     // Data input
        .DO     (ram1_dout)         // Data output
    );
    defparam pingpong_buffer_ram1.BIT_WIDTH  = WIDTH;   // Data width configuration
    defparam pingpong_buffer_ram1.READ_MODE  = 1'b0;    // BYPASS mode for low latency
    defparam pingpong_buffer_ram1.WRITE_MODE = 2'b00;   // NORMAL write mode
    defparam pingpong_buffer_ram1.BLK_SEL    = 3'b000;  // Block selection

endmodule
