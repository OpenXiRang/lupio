# lupio

gem5 RISC-V LupIO reference I/O suite combining LupIO-SYS, LupIO-TTY, LupIO-TMR, LupIO-PIC, and LupIO-RNG.

## Registers

| Offset | Name | Description |
| :---: | :---: | :---: |
| 0x00..0x04 | `sys_halt` / `sys_reboot` | LupIO-SYS halt & reboot triggers |
| 0x10..0x18 | `tty_wr` / `tty_rd` / `tty_stat` | LupIO-TTY console port & TX/RX status |
| 0x20..0x28 | `tmr_time` / `tmr_load` / `tmr_ctrl` | LupIO-TMR free-running timer & reload/IRQ |
| 0x30..0x38 | `pic_pend` / `pic_mask` / `pic_en` | LupIO-PIC 32-source interrupt controller |
| 0x40 | `rng_data` | LupIO-RNG hardware PRNG word |

