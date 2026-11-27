// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <dpmi.h>
#include <go32.h>
#include <pc.h>
#include <stdint.h>
#include <sys/farptr.h>

static volatile unsigned CallbackCount;
static volatile unsigned ProtectedInterruptCount;
volatile unsigned ProcessorExceptionCount;
volatile unsigned short ProcessorExceptionDataSelector;

extern void dos32dpmi_trigger_protected_interrupt(void);
extern void dos32dpmi_breakpoint_exception_handler(void);

static void serial_write(const char *Text) {
  static int Initialized;
  if (!Initialized) {
    outportb(0x3fb, 0x80);
    outportb(0x3f8, 1);
    outportb(0x3f9, 0);
    outportb(0x3fb, 3);
    outportb(0x3f9, 0);
    outportb(0x3fc, 3);
    Initialized = 1;
  }
  while (*Text) {
    while (!(inportb(0x3fd) & 0x20))
      ;
    outportb(0x3f8, *Text++);
  }
}

static void serial_hex16(unsigned Value) {
  static const char Hex[] = "0123456789abcdef";
  char Text[] = {'0', 'x', '0', '0', '0', '0', 0};
  for (unsigned Index = 0; Index != 4; ++Index)
    Text[5 - Index] = Hex[(Value >> (Index * 4)) & 0xf];
  serial_write(Text);
}

static int check_descriptors(void) {
  int Selector = __dpmi_allocate_ldt_descriptors(1);
  if (Selector < 0) {
    serial_write("DPMI_DESCRIPTOR_ALLOC_ERROR ");
    serial_hex16(__dpmi_error);
    serial_write("\r\n");
    return 0;
  }
  serial_write("DOS32DPMI_DESCRIPTOR_ALLOC_OK\r\n");

  int FreeResult = __dpmi_free_ldt_descriptor(Selector);
  if (FreeResult != 0) {
    serial_write("DPMI_DESCRIPTOR_FREE_RESULT ");
    serial_hex16((unsigned)FreeResult);
    serial_write(" ERROR ");
    serial_hex16(__dpmi_error);
    serial_write("\r\n");
    return 0;
  }
  serial_write("DOS32DPMI_DESCRIPTOR_FREE_OK\r\n");

  int RejectResult = __dpmi_free_ldt_descriptor(0);
  unsigned RejectError = __dpmi_error;
  if (RejectResult != -1) {
    serial_write("DPMI_DESCRIPTOR_REJECT_RESULT ");
    serial_hex16((unsigned)RejectResult);
    serial_write(" ERROR ");
    serial_hex16(RejectError);
    serial_write("\r\n");
    return 0;
  }
  /* DPMI 0.9 defines the failure result, not AX; preserve the host value. */
  serial_write("DOS32DPMI_DESCRIPTOR_REJECT_ERROR ");
  serial_hex16(RejectError);
  serial_write("\r\n");
  serial_write("DOS32DPMI_DESCRIPTOR_REJECT_OK\r\n");
  return 1;
}

static int check_memory_block(void) {
  enum { BlockSize = 8192 };
  __dpmi_meminfo Block = {0, BlockSize, 0};
  /* DPMI 0.9 function 0501 returns a linear address usable by a 32-bit client. */
  if (__dpmi_allocate_memory(&Block) != 0)
    return 0;
  serial_write("DOS32DPMI_MEMORY_ALLOC_OK\r\n");

  int Good = __dpmi_lock_linear_region(&Block) == 0;
  int RegionLocked = Good;
  if (Good)
    serial_write("DOS32DPMI_MEMORY_LOCK_OK\r\n");

  int Selector = Good ? __dpmi_allocate_ldt_descriptors(1) : -1;
  Good = Good && Selector >= 0 && Block.address != 0;
  if (Good)
    serial_write("DOS32DPMI_MEMORY_MAP_ALLOC_OK\r\n");

  if (Good &&
      (__dpmi_set_segment_base_address(Selector, Block.address) != 0 ||
       __dpmi_set_segment_limit(Selector, BlockSize - 1) != 0))
    Good = 0;
  if (Good)
    serial_write("DOS32DPMI_MEMORY_MAP_OK\r\n");

  unsigned short SavedFS = _fargetsel();
  for (unsigned Index = 0; Good && Index != BlockSize; ++Index)
    _farpokeb((unsigned short)Selector, Index, (uint8_t)(Index ^ 0xa7));
  for (unsigned Index = 0; Good && Index != BlockSize; ++Index)
    if (_farpeekb((unsigned short)Selector, Index) !=
        (uint8_t)(Index ^ 0xa7))
      Good = 0;
  _farsetsel(SavedFS);
  if (Good)
    serial_write("DOS32DPMI_MEMORY_USE_OK\r\n");

  if (RegionLocked) {
    if (__dpmi_unlock_linear_region(&Block) != 0)
      Good = 0;
    else {
      serial_write("DOS32DPMI_MEMORY_UNLOCK_OK\r\n");
      RegionLocked = 0;
    }
  }

  int MapReleased = Selector < 0;
  if (Selector >= 0) {
    MapReleased = __dpmi_free_ldt_descriptor(Selector) == 0;
    if (!MapReleased)
      Good = 0;
    else
      serial_write("DOS32DPMI_MEMORY_MAP_FREE_OK\r\n");
  }

  if (MapReleased && !RegionLocked) {
    if (__dpmi_free_memory(Block.handle) != 0)
      Good = 0;
    else
      serial_write("DOS32DPMI_MEMORY_FREE_OK\r\n");
  }
  return Good;
}

static int dos_interrupt(__dpmi_regs *Regs) {
  return __dpmi_simulate_real_mode_interrupt(0x21, Regs) == 0 &&
         !(Regs->x.flags & 1);
}

static int check_dos_transfer(void) {
  static const uint8_t Path[] = {'D', 'P', 'M', 'I', '.', 'D', 'A', 'T', 0};
  static const uint8_t Expected[] = {0x00, 0x44, 0x50, 0x4d, 0x49, 0x1a,
                                     0x80, 0xff, 0x0d, 0x0a, 0x7f};
  enum { ReadOffset = 64, Paragraphs = 32 };

  int Selector = -1;
  int Segment = __dpmi_allocate_dos_memory(Paragraphs, &Selector);
  if (Segment < 0)
    return 0;

  int Good = Selector > 0;
  for (unsigned Index = 0; Good && Index != sizeof(Path); ++Index)
    _farpokeb((unsigned short)Selector, Index, Path[Index]);

  __dpmi_regs Regs = {};
  Regs.x.ax = 0x3d00;
  Regs.x.ds = (unsigned short)Segment;
  Regs.x.dx = 0;
  int Opened = Good && dos_interrupt(&Regs);
  int Handle = Opened ? Regs.x.ax : -1;
  if (!Opened)
    Good = 0;

  if (Opened) {
    Regs = (__dpmi_regs){};
    Regs.x.ax = 0x3f00;
    Regs.x.bx = (unsigned short)Handle;
    Regs.x.cx = sizeof(Expected);
    Regs.x.ds = (unsigned short)Segment;
    Regs.x.dx = ReadOffset;
    if (!dos_interrupt(&Regs) || Regs.x.ax != sizeof(Expected))
      Good = 0;

    for (unsigned Index = 0; Good && Index != sizeof(Expected); ++Index)
      if (_farpeekb((unsigned short)Selector, ReadOffset + Index) !=
          Expected[Index])
        Good = 0;

    Regs = (__dpmi_regs){};
    Regs.x.ax = 0x3e00;
    Regs.x.bx = (unsigned short)Handle;
    if (!dos_interrupt(&Regs))
      Good = 0;
  }

  if (__dpmi_free_dos_memory(Selector) != 0)
    Good = 0;
  return Good;
}

static void callback_handler(_go32_dpmi_registers *Regs) {
  ++CallbackCount;
  Regs->x.ax = 0x5a5a;
}

static void protected_interrupt_handler(void) { ++ProtectedInterruptCount; }

static int same_protected_address(__dpmi_paddr Left, __dpmi_paddr Right) {
  return Left.offset32 == Right.offset32 && Left.selector == Right.selector;
}

static int check_protected_interrupt(void) {
  enum { InterruptVector = 0x60 };
  __dpmi_paddr Previous = {};
  if (__dpmi_get_protected_mode_interrupt_vector(InterruptVector, &Previous) !=
      0)
    return 0;
  serial_write("DOS32DPMI_PM_INTERRUPT_SAVE_OK\r\n");

  _go32_dpmi_seginfo Handler = {};
  Handler.pm_offset = (unsigned long)(uintptr_t)protected_interrupt_handler;
  Handler.pm_selector = _go32_my_cs();
  if (_go32_dpmi_allocate_iret_wrapper(&Handler) != 0)
    return 0;

  __dpmi_paddr Installed = {Handler.pm_offset, Handler.pm_selector};
  int Good = __dpmi_set_protected_mode_interrupt_vector(InterruptVector,
                                                        &Installed) == 0;
  int VectorInstalled = Good;
  if (Good) {
    __dpmi_paddr Current = {};
    Good = __dpmi_get_protected_mode_interrupt_vector(InterruptVector,
                                                      &Current) == 0 &&
           same_protected_address(Current, Installed);
  }
  if (Good)
    serial_write("DOS32DPMI_PM_INTERRUPT_INSTALL_OK\r\n");

  if (Good) {
    dos32dpmi_trigger_protected_interrupt();
    Good = ProtectedInterruptCount == 1;
  }
  if (Good)
    serial_write("DOS32DPMI_PM_INTERRUPT_DELIVER_OK\r\n");

  int VectorRestored = !VectorInstalled;
  if (VectorInstalled) {
    VectorRestored =
        __dpmi_set_protected_mode_interrupt_vector(InterruptVector, &Previous) ==
        0;
    if (VectorRestored) {
      __dpmi_paddr Current = {};
      VectorRestored =
          __dpmi_get_protected_mode_interrupt_vector(InterruptVector,
                                                     &Current) == 0 &&
          same_protected_address(Current, Previous);
    }
    if (!VectorRestored)
      Good = 0;
    else
      serial_write("DOS32DPMI_PM_INTERRUPT_RESTORE_OK\r\n");
  }

  if (VectorRestored && _go32_dpmi_free_iret_wrapper(&Handler) != 0)
    Good = 0;
  return Good;
}

static int check_processor_exception(void) {
  enum { BreakpointVector = 3 };
  __dpmi_paddr Previous = {};
  if (__dpmi_get_processor_exception_handler_vector(BreakpointVector,
                                                      &Previous) != 0)
    return 0;
  serial_write("DOS32DPMI_PROCESSOR_EXCEPTION_SAVE_OK\r\n");

  ProcessorExceptionDataSelector = _go32_my_ds();
  if (ProcessorExceptionDataSelector == 0)
    return 0;

  __dpmi_paddr Installed = {
      (unsigned long)(uintptr_t)dos32dpmi_breakpoint_exception_handler,
      _go32_my_cs()};
  int Good = __dpmi_set_processor_exception_handler_vector(BreakpointVector,
                                                           &Installed) == 0;
  int VectorInstalled = Good;
  if (Good) {
    __dpmi_paddr Current = {};
    Good = __dpmi_get_processor_exception_handler_vector(BreakpointVector,
                                                         &Current) == 0 &&
           same_protected_address(Current, Installed);
  }
  if (Good)
    serial_write("DOS32DPMI_PROCESSOR_EXCEPTION_INSTALL_OK\r\n");

  if (Good) {
    __builtin_debugtrap();
    Good = ProcessorExceptionCount == 1;
  }
  if (Good)
    serial_write("DOS32DPMI_PROCESSOR_EXCEPTION_DELIVER_OK\r\n");

  int VectorRestored = !VectorInstalled;
  if (VectorInstalled) {
    VectorRestored = __dpmi_set_processor_exception_handler_vector(
                         BreakpointVector, &Previous) == 0;
    if (VectorRestored) {
      __dpmi_paddr Current = {};
      VectorRestored =
          __dpmi_get_processor_exception_handler_vector(BreakpointVector,
                                                        &Current) == 0 &&
          same_protected_address(Current, Previous);
    }
    if (!VectorRestored)
      Good = 0;
    else
      serial_write("DOS32DPMI_PROCESSOR_EXCEPTION_RESTORE_OK\r\n");
  }

  return Good;
}

static int check_callback(void) {
  enum { CallbackVector = 0x60 };
  _go32_dpmi_seginfo Callback = {};
  __dpmi_regs CallbackRegs = {};
  Callback.pm_offset = (unsigned long)(uintptr_t)callback_handler;
  Callback.pm_selector = _go32_my_cs();

  if (_go32_dpmi_allocate_real_mode_callback_iret(&Callback, &CallbackRegs) !=
      0)
    return 0;

  __dpmi_raddr OldVector = {};
  int Good = __dpmi_get_real_mode_interrupt_vector(CallbackVector, &OldVector) ==
             0;
  int VectorInstalled = 0;
  if (Good) {
    __dpmi_raddr NewVector = {Callback.rm_offset, Callback.rm_segment};
    Good = __dpmi_set_real_mode_interrupt_vector(CallbackVector, &NewVector) ==
           0;
    VectorInstalled = Good;
  }

  if (Good) {
    __dpmi_regs Regs = {};
    Regs.x.ax = 0x1234;
    Good = __dpmi_simulate_real_mode_interrupt(CallbackVector, &Regs) == 0 &&
           CallbackCount == 1 && Regs.x.ax == 0x5a5a;
  }

  if (VectorInstalled &&
      __dpmi_set_real_mode_interrupt_vector(CallbackVector, &OldVector) != 0)
    Good = 0;
  if (_go32_dpmi_free_real_mode_callback(&Callback) != 0)
    Good = 0;
  return Good;
}

int main(void) {
  __dpmi_version_ret Version = {};
  serial_write("DOS32DPMI_BEGIN\r\n");
  if (__dpmi_get_version(&Version) != 0) {
    serial_write("DOS32DPMI_FAIL:version\r\n");
    return 1;
  }
  char Major[2] = {(char)('0' + Version.major), 0};
  char Minor[3] = {(char)('0' + Version.minor / 10),
                   (char)('0' + Version.minor % 10), 0};
  serial_write("DOS32DPMI_VERSION ");
  serial_write(Major);
  serial_write(".");
  serial_write(Minor);
  serial_write("\r\n");

  if (!check_descriptors()) {
    serial_write("DOS32DPMI_FAIL:descriptor allocation/free/reject\r\n");
    return 1;
  }
  serial_write("DOS32DPMI_DESCRIPTOR_OK\r\n");

  serial_write("DOS32DPMI_MEMORY_API_0501\r\n");
  if (!check_memory_block()) {
    serial_write("DOS32DPMI_FAIL:linear memory allocate/use/free\r\n");
    return 1;
  }
  serial_write("DOS32DPMI_MEMORY_OK\r\n");

  if (!check_dos_transfer()) {
    serial_write("DOS32DPMI_FAIL:DOS conventional transfer\r\n");
    return 1;
  }
  serial_write("DOS32DPMI_TRANSFER_OK\r\n");

  if (!check_protected_interrupt()) {
    serial_write("DOS32DPMI_FAIL:protected-mode interrupt\r\n");
    return 1;
  }
  serial_write("DOS32DPMI_PM_INTERRUPT_OK\r\n");

  if (!check_processor_exception()) {
    serial_write("DOS32DPMI_FAIL:processor exception\r\n");
    return 1;
  }
  serial_write("DOS32DPMI_PROCESSOR_EXCEPTION_OK\r\n");

  if (!check_callback()) {
    serial_write("DOS32DPMI_FAIL:real mode callback\r\n");
    return 1;
  }
  serial_write("DOS32DPMI_CALLBACK_OK\r\n");
  serial_write("DOS32DPMI_DONE\r\n");
  return 0;
}
