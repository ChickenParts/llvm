// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef CPL3_FAR_RETURN
#define CPL3_FAR_RETURN 0
#endif
#ifndef CPL3_FAR_HANDLER
#define CPL3_FAR_HANDLER 0
#endif

enum {
  MonitorCode = 8,
  MonitorData = 16,
  ClientCode = 0x2b,
  ClientData = 0x33,
  ClientStack = 0x3b,
  ProviderCode = 0x40,
  ProviderData = 0x48,
  TaskSelector = 0x50,
  ReturnStack = 0x58,
  ClientStack16 = 0x6b,
  ClientStackSize = 1024,
  ProviderStackSize = 2048,
  ClientStackTop = ClientStackSize - 16
};
