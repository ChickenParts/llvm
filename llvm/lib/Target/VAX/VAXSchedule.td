//=-VAXSchedule.td - VAX Scheduling Definitions --*- tablegen -*-=========//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

def ALU_FU  : FuncUnit;
def LDST_FU : FuncUnit;

def IIC_ALU  : InstrItinClass;
def IIC_LD   : InstrItinClass;
def IIC_ST   : InstrItinClass;
def IIC_BR   : InstrItinClass;
def IIC_CALL : InstrItinClass;

def VAXItinerary : ProcessorItineraries<[ALU_FU, LDST_FU],[],[
  InstrItinData<IIC_LD,   [InstrStage<1, [LDST_FU]>]>,
  InstrItinData<IIC_ST,   [InstrStage<1, [LDST_FU]>]>,
  InstrItinData<IIC_BR,   [InstrStage<1, [ALU_FU]>]>,
  InstrItinData<IIC_CALL, [InstrStage<1, [ALU_FU]>]>,
  InstrItinData<IIC_ALU,  [InstrStage<1, [ALU_FU]>]>
]>;

def VAXSchedModel : SchedMachineModel {
  let LoadLatency = 2;
  let LoopMicroOpBufferSize = 0;
  let CompleteModel = 0;
  let IssueWidth = 1;
  let MispredictPenalty = 10;
  let PostRAScheduler = 0;
  let MicroOpBufferSize = 0;
  let Itineraries = VAXItinerary;
}

def ALU : ProcResource<1> { let BufferSize = 0; }
def LdSt : ProcResource<1> { let BufferSize = 0; }

def WriteLD   : SchedWrite;
def WriteST   : SchedWrite;
def WriteBR   : SchedWrite;
def WriteCALL : SchedWrite;
def WriteALU  : SchedWrite;

let SchedModel = VAXSchedModel in {
  def : WriteRes<WriteLD, [LdSt]>   { let Latency = 2; }
  def : WriteRes<WriteST, [LdSt]>   { let Latency = 2; }
  def : WriteRes<WriteBR, [ALU]>    { let Latency = 1; }
  def : WriteRes<WriteCALL, [ALU]>  { let Latency = 4; }
  def : WriteRes<WriteALU, [ALU]>   { let Latency = 1; }
}
