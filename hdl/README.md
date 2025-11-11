# HDL Source Files

This directory contains the Verilog HDL source files for the Emergency Vehicle Detection FPGA system.

## Directory Structure

```
hdl/
├── rtl/                    # RTL design files
│   └── pingpong_buffer.v   # Ping-pong buffer module
├── tb/                     # Testbenches
│   └── tb_pingpong_buffer.v
└── README.md               # This file
```

## Modules

### pingpong_buffer.v

Dual-buffer RAM module for real-time audio sample buffering.

**Key Features:**
- 256 samples per buffer
- 24-bit sample width
- Automatic buffer switching
- Write side controls buffer selection
- BYPASS mode for low-latency reads
- Gowin SP RAM primitives

**Documentation**: See [docs/pingpong_buffer.md](../docs/pingpong_buffer.md)

## Design Flow

### 1. Simulation

```bash
# Compile with Icarus Verilog
iverilog -o sim_output rtl/pingpong_buffer.v tb/tb_pingpong_buffer.v

# Run simulation
vvp sim_output

# View waveforms
gtkwave tb_pingpong_buffer.vcd
```

### 2. Synthesis (Gowin EDA)

1. Open Gowin IDE
2. Create new project for GW2AR-LV18QN88C8/I7
3. Add `rtl/pingpong_buffer.v` to project
4. Set top module to `pingpong_buffer`
5. Run synthesis

### 3. Implementation

1. Run Place & Route
2. Check timing reports
3. Verify resource utilization
4. Generate bitstream

## Hardware Requirements

- **FPGA**: Tang Nano 20K (Gowin GW2AR-LV18QN88C8/I7)
- **Clock**: 27 MHz system clock
- **Reset**: Active-low synchronous reset

## Interface Specifications

### Write Interface (I²S Input)
- **Data Width**: 24 bits
- **Protocol**: Valid-ready handshake
- **Rate**: Variable (I²S dependent)

### Read Interface (FFT Output)
- **Address Width**: 8 bits (0-255)
- **Protocol**: Address + Enable
- **Latency**: Single cycle (BYPASS mode)

## Tool Versions

- **Gowin EDA**: v1.9.8 or later
- **Icarus Verilog**: v11.0 or later (for simulation)
- **GTKWave**: v3.3.100 or later (for waveform viewing)

## Quick Start

1. **Clone the repository**
   ```bash
   git clone <repository-url>
   cd Tomato-Chip/hdl
   ```

2. **Run testbench**
   ```bash
   iverilog -o test rtl/pingpong_buffer.v tb/tb_pingpong_buffer.v
   vvp test
   ```

3. **Expected output**
   ```
   ==============================================================================
   Ping-Pong Buffer Testbench
   ==============================================================================
   [TEST 1] Writing 256 samples to first buffer...
   PASS: buffer_ready asserted correctly
   [TEST 2] Reading from first buffer while writing to second...
   PASS: All 256 samples read correctly from first buffer
   ...
   ALL TESTS PASSED!
   ```

## Integration

To integrate the ping-pong buffer into your system:

```verilog
pingpong_buffer #(
    .WIDTH      (24),
    .DEPTH      (256),
    .ADDR_WIDTH (8)
) audio_buffer (
    .clk_i          (clk_27mhz),
    .rst_ni         (rst_n),
    .write_data_i   (i2s_sample),
    .write_valid_i  (i2s_valid),
    .write_ready_o  (i2s_ready),
    .read_addr_i    (fft_addr),
    .read_en_i      (fft_enable),
    .read_data_o    (fft_data),
    .buffer_ready_o (fft_buffer_ready)
);
```

## Common Issues

### Simulation

**Issue**: Module not found
**Solution**: Ensure all files are in the correct directories and paths are correct

**Issue**: X values in simulation
**Solution**: Check reset is properly applied and all signals are initialized

### Synthesis

**Issue**: RAM primitive not recognized
**Solution**: Verify Gowin EDA version supports SP primitives

**Issue**: Timing violations
**Solution**: System runs at 27 MHz, should have plenty of margin. Check clock constraints.

## Contributing

When adding new modules:
1. Place RTL in `rtl/` directory
2. Create corresponding testbench in `tb/`
3. Add documentation in `../docs/`
4. Update this README

## Support

For questions or issues:
- Review documentation in `docs/` directory
- Check testbench examples in `tb/` directory
- Consult Gowin SP RAM documentation

---

**Project**: Emergency Vehicle Detection System
**FPGA**: Tang Nano 20K (Gowin)
**Author**: Tomato Chip Hardware Development
