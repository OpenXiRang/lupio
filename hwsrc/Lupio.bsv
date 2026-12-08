package Lupio;

import Vector::*;
import ConfigReg::*;
import RegIf::*;
import LupioRegs::*;

typedef struct {
  Bool fullSuite;
} LupioCfg;

interface LupioIfc#(numeric type aw, numeric type dw);
  interface RegIf#(aw, dw) regs;
  (* always_ready *) method Bool halted;
  (* always_ready *) method Bool rebooted;
  (* always_ready *) method Bool irq;
endinterface

module mkLupio#(LupioCfg cfg)(LupioIfc#(aw, dw))
    provisos (Mul#(TDiv#(dw, 8), 8, dw), Add#(_a, 8, aw), Add#(_w0, 32, dw), Add#(_w1, 8, dw));

  LupioRegsIfc#(aw, dw) r <- mkLupioRegs(LupioRegsCfg { fullSuite: cfg.fullSuite });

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

  // Extended gem5 LupIO-RTC, IPI, BLK state
  Reg#(Bit#(32)) rtcDivR    <- mkConfigReg(0);
  Reg#(Bit#(32)) rtcSecR    <- mkConfigReg(0);
  Reg#(Bit#(32)) ipiR[2]    <- mkCReg(2, 0);
  Vector#(32, Reg#(Bit#(32))) blkDisk <- replicateM(mkConfigReg(0));
  Reg#(Bit#(32)) blkRdatR   <- mkConfigReg(0);
  Reg#(Bit#(32)) blkStsR[2] <- mkCReg(2, 0);
  Reg#(Bool)     blkPend[2] <- mkCReg(2, False);
  Reg#(Bit#(32)) blkOp[2]   <- mkCReg(2, 0);

  (* no_implicit_conditions, fire_when_enabled *)
  rule drive_vol_regs;
    r.rtc_sec_in(cfg.fullSuite ? rtcSecR : 0);
    r.ipi_sts_in(cfg.fullSuite ? ipiR[0] : 0);
    r.blk_rdata_in(cfg.fullSuite ? blkRdatR : 0);
    r.blk_sts_in(cfg.fullSuite ? blkStsR[0] : 0);
  endrule

  rule tick_lupio;
    r.arch_id_in(32'h0600_0049);
    r.cap_in(cfg.fullSuite ? 32'h0000_00FF : 32'h0000_001F);
    r.version_in(32'h0001_0000);
    r.tty_rd_in({ 24'h0, ttyLast[0] });
    r.tmr_time_in(timeR);
    r.tmr_ctrl_in({ 30'h0, pack(tmrExpR), pack(tmrIe[0]) });
    r.rng_data_in(rngR);

    timeR <= timeR + 1;
    rngR  <= { rngR[30:0], rngR[31] ^ rngR[21] ^ rngR[1] ^ rngR[0] };

    if (cfg.fullSuite && r.rtc_ctrl[0] == 1'b1) begin
      if (rtcDivR + 1 >= 4) begin
        rtcDivR <= 0;
        rtcSecR <= rtcSecR + 1;
      end else begin
        rtcDivR <= rtcDivR + 1;
      end
    end

    if (cfg.fullSuite && blkPend[0]) begin
      blkPend[0] <= False;
      Bit#(5) idx = r.blk_lba[4:0];
      Bool ok = (r.blk_lba < 32);
      if (blkOp[0][0] == 1'b1) begin
        if (ok) blkDisk[idx] <= r.blk_wdata;
        blkStsR[0] <= ok ? 32'h8000_0001 : 32'h8000_0003;
      end else if (blkOp[0][1] == 1'b1) begin
        if (ok) blkRdatR <= blkDisk[idx];
        blkStsR[0] <= ok ? 32'h8000_0001 : 32'h8000_0003;
      end
    end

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

  rule catch_ext;
    if (cfg.fullSuite) begin
      Bit#(32) nxIpi = ipiR[1];
      if (r.ipi_set_wr) nxIpi = nxIpi | r.ipi_set_wr_val;
      if (r.ipi_clr_wr) nxIpi = nxIpi & ~r.ipi_clr_wr_val;
      ipiR[1] <= nxIpi;

      if (r.blk_cmd_wr) begin
        blkPend[1] <= True;
        blkOp[1]   <= r.blk_cmd_wr_val;
      end
    end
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
        if (cfg.fullSuite && a == 8'h90) begin
          blkStsR[1] <= blkStsR[1] & ~v;
        end
      end
      let rsp <- r.regs.access(req);
      return rsp;
    endmethod
  endinterface

  method Bool halted   = haltR;
  method Bool rebooted = rebR;
  method Bool irq      = (tmrIe[0] && tmrExpR) || ((r.pic_pend & r.pic_en) != 0)
                      || (cfg.fullSuite && ((ipiR[0] != 0) || (blkStsR[0][31] == 1'b1)));
endmodule

endpackage
