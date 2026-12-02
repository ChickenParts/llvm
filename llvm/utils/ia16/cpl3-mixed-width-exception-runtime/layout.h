// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
enum {
  MonitorCode = 8,
  MonitorData = 16,
  ClientCode = 0x2b,
  ClientData = 0x33,
  ClientStack32 = 0x3b,
  ClientStack16 = 0x6b,
  ProviderCode = 0x40,
  ProviderData = 0x48,
  TaskSelector = 0x50,
  ReturnStack = 0x58,
  NonPresentData = 0x60,
  ClientStackSize = 1024,
  ProviderStackSize = 2048,
  ClientStackTop = ClientStackSize - 16
};
