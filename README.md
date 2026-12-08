# lupio

Unified gem5 / QEMU RISC-V LupIO peripheral suite (`RegIf` APB4 slave).

## Features

- Baseline (`fullSuite: false`): `LupIO-SYS` (halt/reboot), `LupIO-TTY` (TX/RX loopback), `LupIO-TMR` (time & countdown IRQ), `LupIO-PIC` (32-source mask), `LupIO-RNG` (LFSR).
- Optional full gem5 LupIO suite (`fullSuite: true`): `LupIO-RTC` (`0x50..0x5C` calendar/counter), `LupIO-IPI` (`0x70..0x78` inter-processor interrupt), and `LupIO-BLK` (`0x80..0x94` block read/write + IRQ).
