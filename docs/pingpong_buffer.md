# Ping-Pong Buffer Module Documentation

## Overview

The ping-pong buffer module implements a dual-buffer RAM system for real-time audio sample buffering in an emergency vehicle detection system. It enables simultaneous write and read operations by alternating between two RAM buffers.

## System Context

```
┌──────────────┐      ┌──────────────────┐      ┌─────────────┐
│ I²S          │      │   Ping-Pong      │      │   FFT       │
│ Microphone   ├─────>│   Buffer         ├─────>│   Module    │
│ Interface    │      │   (This Module)  │      │             │
└──────────────┘      └──────────────────┘      └─────────────┘
   24-bit samples         256 samples              Frequency
   @ 27 MHz               per buffer               Analysis
```

## Hardware Target

- **FPGA**: Tang Nano 20K (Gowin GW2AR-LV18QN88C8/I7)
- **Clock**: 27 MHz system clock
- **Microphone**: MSM261S4030H0 (MEMS I²S)
- **RAM**: Gowin Single-Port RAM (SP) primitives

## Module Parameters

| Parameter    | Default | Description                           |
|--------------|---------|---------------------------------------|
| WIDTH        | 24      | Data width in bits (audio sample)    |
| DEPTH        | 256     | Buffer depth (samples per buffer)    |
| ADDR_WIDTH   | 8       | Address width (log₂(DEPTH))          |

## Interface Signals

### Clock and Reset

| Signal   | Direction | Width | Description                    |
|----------|-----------|-------|--------------------------------|
| clk_i    | Input     | 1     | System clock (27 MHz)          |
| rst_ni   | Input     | 1     | Active-low synchronous reset   |

### Write Interface (from I²S)

| Signal         | Direction | Width         | Description                           |
|----------------|-----------|---------------|---------------------------------------|
| write_data_i   | Input     | WIDTH (24)    | Audio sample data                     |
| write_valid_i  | Input     | 1             | Write data valid signal               |
| write_ready_o  | Output    | 1             | Ready to accept data (always high)    |

### Read Interface (to FFT)

| Signal          | Direction | Width         | Description                           |
|-----------------|-----------|---------------|---------------------------------------|
| read_addr_i     | Input     | ADDR_WIDTH(8) | Read address (0-255)                  |
| read_en_i       | Input     | 1             | Read enable                           |
| read_data_o     | Output    | WIDTH (24)    | Read data output                      |
| buffer_ready_o  | Output    | 1             | Buffer ready for FFT processing       |

## Operation

### Ping-Pong Buffer Concept

The module uses two RAM buffers that alternate between write and read operations:

```
Time 0-255 samples:
  Buffer 0: [WRITING] ◄── I²S samples
  Buffer 1: [READING] ──► FFT module

Time 256-511 samples:
  Buffer 0: [READING] ──► FFT module
  Buffer 1: [WRITING] ◄── I²S samples

Time 512-767 samples:
  Buffer 0: [WRITING] ◄── I²S samples
  Buffer 1: [READING] ──► FFT module
  ...
```

### State Machine

```
┌─────────────┐
│   RESET     │
│write_addr=0 │
│buffer=0     │
└──────┬──────┘
       │
       v
┌─────────────────────────────┐
│  WRITING TO BUFFER N        │
│  - Accept samples           │
│  - Increment write_addr     │
│  - Other buffer available   │
│    for reading              │
└──────┬──────────────────────┘
       │
       │ write_addr == 255
       │
       v
┌─────────────────────────────┐
│  BUFFER SWITCH              │
│  - Set buffer_ready=1       │
│  - Toggle write buffer      │
│  - Reset write_addr=0       │
└──────┬──────────────────────┘
       │
       └──► (repeat)
```

### Write Operation

1. I²S interface provides `write_data_i` and asserts `write_valid_i`
2. Module writes data to current buffer at `write_addr`
3. `write_addr` increments from 0 to 255
4. When `write_addr` reaches 255:
   - `buffer_full` flag is set for one cycle
   - `write_buffer_select` toggles (switches buffers)
   - `buffer_ready_o` is asserted (signals FFT that buffer is ready)
   - `write_addr` resets to 0
5. Process repeats with the other buffer

### Read Operation

1. FFT module sets `read_addr_i` to desired address (0-255)
2. FFT module asserts `read_en_i`
3. Module returns data from the non-writing buffer via `read_data_o`
4. Data is available in the same cycle (BYPASS mode)

### Key Features

- **Simultaneous Read/Write**: One buffer is written while the other is read
- **Automatic Switching**: Write side controls buffer switching
- **Zero Wait States**: BYPASS mode provides single-cycle read latency
- **Flow Control**: `buffer_ready_o` indicates when a full buffer is available
- **Continuous Operation**: Buffers switch automatically every 256 samples

## Timing Diagrams

### Buffer Switch Timing

```
Clock    : __|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_
write_addr:  253  254  255   0    1    2    3    4
write_valid: ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
buffer_full: ______________|‾‾‾‾|___________________
buf_select:  ___0___________|______1________________
buf_ready:   ______________|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
                           ^
                      Switch occurs
```

### Read Operation Timing

```
Clock      : __|‾|_|‾|_|‾|_|‾|_
read_addr  :   5   6   7   8
read_en    : ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
read_data  :  D5  D6  D7  D8
             (same cycle, BYPASS mode)
```

## RAM Configuration

Both RAM buffers (RAM0 and RAM1) are configured identically:

| Parameter   | Value    | Description                          |
|-------------|----------|--------------------------------------|
| BIT_WIDTH   | 24       | Matches sample width                 |
| READ_MODE   | 0        | BYPASS mode (low latency)            |
| WRITE_MODE  | 00       | NORMAL write operation               |
| BLK_SEL     | 000      | Block selection                      |
| Address     | 14-bit   | Gowin RAM standard (using 8 bits)    |

### BYPASS Mode

- **Advantage**: Data available same cycle (zero wait states)
- **Requirement**: OCE (Output Clock Enable) must be disabled
- **Use Case**: Real-time audio processing requires minimal latency

## Resource Utilization

### Estimated Resources

- **RAM Blocks**: 2x Gowin SP (Single-Port RAM)
- **Logic Cells**: ~50-100 LUTs (for control logic)
- **Registers**: ~35 FFs (address counters, control signals)
- **Max Frequency**: >100 MHz (27 MHz requirement easily met)

## Integration Example

```verilog
// I²S Microphone Interface
wire [23:0] audio_sample;
wire        sample_valid;
wire        sample_ready;

// FFT Module Interface
wire [7:0]  fft_read_addr;
wire        fft_read_en;
wire [23:0] fft_read_data;
wire        fft_buffer_ready;

// Ping-Pong Buffer Instance
pingpong_buffer #(
    .WIDTH      (24),
    .DEPTH      (256),
    .ADDR_WIDTH (8)
) audio_buffer (
    .clk_i              (clk_27mhz),
    .rst_ni             (rst_n),

    // From I²S
    .write_data_i       (audio_sample),
    .write_valid_i      (sample_valid),
    .write_ready_o      (sample_ready),

    // To FFT
    .read_addr_i        (fft_read_addr),
    .read_en_i          (fft_read_en),
    .read_data_o        (fft_read_data),
    .buffer_ready_o     (fft_buffer_ready)
);
```

## Testbench

A comprehensive testbench is provided in `hdl/tb/tb_pingpong_buffer.v` that verifies:

1. Reset behavior
2. Writing 256 samples to first buffer
3. Automatic buffer switching
4. Simultaneous read/write operations
5. Data integrity across multiple buffer switches
6. Continuous operation

### Running the Testbench

```bash
# Using Icarus Verilog
iverilog -o tb_pingpong_buffer hdl/rtl/pingpong_buffer.v hdl/tb/tb_pingpong_buffer.v
vvp tb_pingpong_buffer

# View waveforms
gtkwave tb_pingpong_buffer.vcd
```

## Design Considerations

### Why Write Side Controls Switching?

- **Deterministic Timing**: I²S samples arrive at fixed intervals
- **Predictable Buffering**: Exactly 256 samples per buffer
- **Simpler FFT Control**: FFT module just waits for `buffer_ready_o`

### Why BYPASS Mode?

- **Low Latency**: Real-time audio processing requires minimal delay
- **Simplified Timing**: Same-cycle read access simplifies FFT state machine
- **Performance**: No pipeline stalls or wait states

### Why 256 Samples?

- **FFT Size**: Common FFT size (2⁸) for audio analysis
- **Frequency Resolution**: Good balance for emergency siren detection
- **Resource Efficient**: Fits well in FPGA RAM blocks

## Potential Enhancements

1. **Configurable Depth**: Make buffer size runtime-configurable
2. **Overflow Detection**: Add flag if write occurs before FFT completes
3. **Underflow Detection**: Flag if read occurs before buffer is ready
4. **Performance Counters**: Track buffer utilization and switch rate
5. **Dual-Port RAM**: Use dual-port RAM if available for true parallel access

## Revision History

| Version | Date       | Author          | Description          |
|---------|------------|-----------------|----------------------|
| 1.0     | 2025-11-11 | Claude          | Initial release      |

## References

- [Gowin SP RAM User Guide](https://www.gowinsemi.com)
- [MSM261S4030H0 Datasheet](https://www.mouser.com)
- Tang Nano 20K Documentation

---

**Author**: Claude (Anthropic)
**License**: Open Source
**Project**: Emergency Vehicle Detection System
