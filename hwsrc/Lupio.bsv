package Lupio;

import RegIf::*;
import LupioRegs::*;

typedef struct {
  Bit#(1) reserved;
} LupioCfg;

interface LupioIfc#(numeric type aw, numeric type dw);
  interface RegIf#(aw, dw) regs;
  (* always_ready *) method Bool halted;
  (* always_ready *) method Bool rebooted;
  (* always_ready *) method Bool irq;
endinterface

module mkLupio#(LupioCfg cfg)(LupioIfc#(aw, dw))
    provisos (Mul#(TDiv#(dw, 8), 8, dw), Add#(_a, 8, aw), Add#(_w0, 32, dw), Add#(_w1, 8, dw));

  LupioRegsIfc#(aw, dw) r <- mkLupioRegs;

  Reg#(Bool)     haltR      <- mkReg(False);
  Reg#(Bool)     rebR       <- mkReg(False);
  Reg#(Bit#(8))  ttyLast[2] <- mkCReg(2, 0);
  Reg#(Bit#(32)) timeR      <- mkReg(0);
  Reg#(Bit#(32)) downR      <- mkReg(0);
  Reg#(Bit#(32)) load[2]    <- mkCReg(2, 0);
  Reg#(Bool)     tmrIe[2]   <- mkCReg(2, False);
  Reg#(Bool)     tmrExpR    <- mkReg(False);
  Reg#(Bit#(32)) rngR       <- mkReg(32'h1234_5678);
  Reg#(Bool)     tmrArm[2]  <- mkCReg(2, False);
  Reg#(Bool)     tmrClr[2]  <- mkCReg(2, False);

  rule tick_lupio;
    r.arch_id_in(32'h0600_0049);
    r.cap_in(32'h0000_001F);
    r.version_in(32'h0001_0000);
    r.tty_rd_in({ 24'h0, ttyLast[0] });
    r.tmr_time_in(timeR);
    r.tmr_ctrl_in({ 30'h0, pack(tmrExpR), pack(tmrIe[0]) });
    r.rng_data_in(rngR);

    timeR <= timeR + 1;
    rngR  <= { rngR[30:0], rngR[31] ^ rngR[21] ^ rngR[1] ^ rngR[0] };

    Bool nextExp = tmrExpR;
    Bit#(32) nextDown = downR;
    if (tmrClr[0]) begin
      nextExp = False;
      tmrClr[0] <= False;
    end
    if (tmrArm[0]) begin
      tmrArm[0] <= False;
      if (downR == 0) nextDown = load[0];
    end else if (tmrIe[0] && load[0] != 0) begin
      if (downR == 1) begin
        nextExp = True;
        nextDown = load[0];
      end else if (downR > 0) begin
        nextDown = downR - 1;
      end
    end
    tmrExpR <= nextExp;
    downR   <= nextDown;
  endrule

  interface RegIf regs;
    method ActionValue#(RegRsp#(dw)) access(RegReq#(aw, dw) req);
      Bit#(8) a = truncate(req.addr);
      if (req.write) begin
        Bit#(32) v = truncate(req.wdata);
        if (a == 8'h00) haltR <= True;
        if (a == 8'h04) rebR  <= True;
        if (a == 8'h10) ttyLast[1] <= truncate(v);
        if (a == 8'h24) load[1] <= v;
        if (a == 8'h28) begin
          tmrIe[1] <= (v[0] == 1'b1);
          if (v[1] == 1'b1) tmrClr[1] <= True;
          if (v[0] == 1'b1) tmrArm[1] <= True;
        end
      end
      let rsp <- r.regs.access(req);
      return rsp;
    endmethod
  endinterface

  method Bool halted   = haltR;
  method Bool rebooted = rebR;
  method Bool irq      = (tmrIe[0] && tmrExpR) || ((r.pic_pend & r.pic_en) != 0);
endmodule

endpackage
