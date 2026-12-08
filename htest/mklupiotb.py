"""LupIO behavioral testbench: SYS/TTY/TMR/PIC/RNG plus optional fullSuite RTC/IPI/BLK."""
import json
import pathlib
import sys

out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
out.mkdir(parents=True, exist_ok=True)
cfg = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
label = cfg.get("label", "")
k = cfg.get("knobs") or {}
full = bool(k.get("fullSuite", False))

(out / f"Lupio{label}Tb.bsv").write_text(f'''package Lupio{label}Tb;

import ConfigReg::*;
import RegIf::*;
import Lupio::*;

(* synthesize *)
module mkLupio{label}Tb(Empty);
  LupioIfc#(8, 32) dut <- mkLupio(LupioCfg {{ fullSuite: {str(full).title()} }});
  Reg#(Bit#(12)) cyc <- mkConfigReg(0);
  Reg#(Bool) bad <- mkReg(False);
  Reg#(Bool) irqObs <- mkConfigReg(False);

  rule tick;
    cyc <= cyc + 1;
    if (cyc > 600) begin $display("TIMEOUT"); $finish(1); end
  endrule

  rule obs_irq;
    irqObs <= dut.irq;
  endrule

  rule run (cyc >= 2 && cyc[0] == 0);
    Bool failNow = False;
    case (cyc >> 1)
      1: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h10, write: True, wdata: 32'h4C, wstrb: 4'hF }});
      end
      2: begin
        let r1 <- dut.regs.access(RegReq {{ addr: 8'h40, write: False, wdata: 0, wstrb: 4'hF }});
        if (r1.rdata == 0) begin $display("FAIL rng=0"); failNow = True; end
      end
      3: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h34, write: True, wdata: 32'h0000_0004, wstrb: 4'hF }});
      end
      4: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h30, write: True, wdata: 32'h0000_0004, wstrb: 4'hF }});
      end
      6: begin
        let rt <- dut.regs.access(RegReq {{ addr: 8'h14, write: False, wdata: 0, wstrb: 4'hF }});
        if (rt.rdata[7:0] != 8'h4C || !irqObs) begin $display("FAIL tty=%08h irq=%b", rt.rdata, irqObs); failNow = True; end
      end
      7: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h30, write: True, wdata: 0, wstrb: 4'hF }});
      end
      8: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h24, write: True, wdata: 3, wstrb: 4'hF }});
      end
      9: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h28, write: True, wdata: 1, wstrb: 4'hF }});
      end
      18: begin
        if (!irqObs) begin $display("FAIL tmr irq"); failNow = True; end
        let _ <- dut.regs.access(RegReq {{ addr: 8'h28, write: True, wdata: 2, wstrb: 4'hF }});
      end
      20: begin
        if ({str(full).title()}) begin
          let rtc <- dut.regs.access(RegReq {{ addr: 8'h50, write: False, wdata: 0, wstrb: 4'hF }});
          if (rtc.rdata == 0) begin $display("FAIL rtc=0"); failNow = True; end
        end
      end
      21: begin
        if ({str(full).title()}) begin
          let _ <- dut.regs.access(RegReq {{ addr: 8'h70, write: True, wdata: 32'h1, wstrb: 4'hF }});
        end
      end
      23: begin
        if ({str(full).title()} && !irqObs) begin $display("FAIL IPI irq"); failNow = True; end
        if ({str(full).title()}) begin
          let _ <- dut.regs.access(RegReq {{ addr: 8'h74, write: True, wdata: 32'h1, wstrb: 4'hF }});
        end
      end
      24: begin
        if ({str(full).title()}) begin
          let _ <- dut.regs.access(RegReq {{ addr: 8'h84, write: True, wdata: 32'd5, wstrb: 4'hF }});
        end
      end
      25: begin
        if ({str(full).title()}) begin
          let _ <- dut.regs.access(RegReq {{ addr: 8'h88, write: True, wdata: 32'h4C55_5049, wstrb: 4'hF }});
        end
      end
      26: begin
        if ({str(full).title()}) begin
          let _ <- dut.regs.access(RegReq {{ addr: 8'h80, write: True, wdata: 32'h1, wstrb: 4'hF }}); // BLK write
        end
      end
      28: begin
        if ({str(full).title()}) begin
          let _ <- dut.regs.access(RegReq {{ addr: 8'h80, write: True, wdata: 32'h2, wstrb: 4'hF }}); // BLK read
        end
      end
      30: begin
        if ({str(full).title()}) begin
          let bd <- dut.regs.access(RegReq {{ addr: 8'h8C, write: False, wdata: 0, wstrb: 4'hF }});
          if (bd.rdata != 32'h4C55_5049) begin $display("FAIL BLK=%08h", bd.rdata); failNow = True; end
        end
      end
      31: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h00, write: True, wdata: 1, wstrb: 4'hF }});
      end
      33: begin
        if (!dut.halted) begin $display("FAIL sys halt"); failNow = True; end
        if (bad || failNow) $finish(1);
        $display("PASS lupio");
        $finish(0);
      end
    endcase
    if (failNow) bad <= True;
  endrule
endmodule
endpackage
''', encoding="utf-8")
