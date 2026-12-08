"""LupIO behavioral testbench: SYS halt/reboot, TTY, TMR countdown IRQ, PIC mask, and RNG."""
import pathlib
import sys

out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
out.mkdir(parents=True, exist_ok=True)

(out / "LupioTb.bsv").write_text('''package LupioTb;

import RegIf::*;
import Lupio::*;

(* synthesize *)
module mkLupioTb(Empty);
  LupioIfc#(8, 32) dut <- mkLupio(LupioCfg { reserved: 0 });
  Reg#(Bit#(8)) cyc <- mkReg(0);
  Reg#(Bool) bad <- mkReg(False);

  rule tick;
    cyc <= cyc + 1;
  endrule

  rule run (cyc >= 2 && cyc[0] == 0);
    case (cyc >> 1)
      1: begin
        let _ <- dut.regs.access(RegReq { addr: 8'h10, write: True, wdata: 32'h4C, wstrb: 4'hF });
      end
      2: begin
        let r1 <- dut.regs.access(RegReq { addr: 8'h40, write: False, wdata: 0, wstrb: 4'hF });
        if (r1.rdata == 0) begin $display("FAIL rng=0"); bad <= True; end
      end
      3: begin
        let _ <- dut.regs.access(RegReq { addr: 8'h34, write: True, wdata: 32'h0000_0004, wstrb: 4'hF });
      end
      4: begin
        let _ <- dut.regs.access(RegReq { addr: 8'h30, write: True, wdata: 32'h0000_0004, wstrb: 4'hF });
      end
      6: begin
        let rt <- dut.regs.access(RegReq { addr: 8'h14, write: False, wdata: 0, wstrb: 4'hF });
        if (rt.rdata[7:0] != 8'h4C || !dut.irq) begin $display("FAIL tty=%08h irq=%b", rt.rdata, dut.irq); bad <= True; end
      end
      7: begin
        let _ <- dut.regs.access(RegReq { addr: 8'h30, write: True, wdata: 0, wstrb: 4'hF });
      end
      8: begin
        let _ <- dut.regs.access(RegReq { addr: 8'h24, write: True, wdata: 3, wstrb: 4'hF });
      end
      9: begin
        let _ <- dut.regs.access(RegReq { addr: 8'h28, write: True, wdata: 1, wstrb: 4'hF });
      end
      18: begin
        if (!dut.irq) begin $display("FAIL tmr irq"); bad <= True; end
        let _ <- dut.regs.access(RegReq { addr: 8'h00, write: True, wdata: 1, wstrb: 4'hF });
      end
      20: begin
        if (!dut.halted) begin $display("FAIL sys halt"); bad <= True; end
      end
      default: if ((cyc >> 1) >= 21) begin
        if (bad) $finish(1);
        else begin $display("PASS LupioTb"); $finish(0); end
      end
    endcase
  endrule
endmodule

endpackage
''', encoding="utf-8")
