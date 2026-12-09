// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <x86contextintrin.h>
#include <x86interruptintrin.h>
#if CPL3_VECTOR
#include <x86systemintrin.h>
#endif

extern unsigned char monitor_resume_offset[], monitor_stack_top[];
extern unsigned char client_stack_top_offset[];
extern void client_entry(void);
#if !CPL3_STACK16 && !CPL3_EXCEPTION && !CPL3_MIXED_DEBUG && !CPL3_CHAIN && !CPL3_VECTOR && !CPL3_FAR_HANDLER
[[clang::x86_cpl3_interrupt_thunk(0x31)]] void callback_return(void);
#endif
extern unsigned char client_callback_offset[];
extern unsigned char client_stack_provider_offset[];
#if CPL3_FAR_HANDLER
extern unsigned char far_handler[], far_handler_iret_frame_offset[];
extern void far_handler_iret_continuation(void);
#endif

unsigned char provider_stack[ProviderStackSize] __attribute__((aligned(16)));
unsigned char launch_stack[1024] __attribute__((aligned(16)));
volatile unsigned char provider_result;
volatile unsigned provider_client_esps[CPL3_CHAIN ? 9 : 4];
static unsigned visits;
static unsigned failure;

#if CPL3_CHAIN || CPL3_VECTOR
static void service_provider_gate(x86_owned_cpl3_interrupt32_state_t *state);
#if CPL3_VECTOR
extern unsigned char client_signal_provider_offset[];
extern unsigned char client_image_end[];
static volatile unsigned irq_hits;
static volatile unsigned vector_hits;
#endif

#if CPL3_STACK16
[[clang::x86_owned_cpl3_interrupt32_table(ProviderData, ProviderData,
                                         ReturnStack)]]
#else
[[clang::x86_owned_cpl3_interrupt32_table(ProviderData, ProviderData)]]
#endif
void provider_default_table(x86_owned_cpl3_interrupt32_state_t *state,
                            unsigned vector) {
  if (vector == 0x31) {
    service_provider_gate(state);
    return;
  }
#if CPL3_VECTOR
  unsigned client_top = (unsigned)client_stack_top_offset;
  unsigned sp = state->esp;
#if CPL3_MIXED_STACK
  unsigned incoming_stack = state->ss;
  failure |= incoming_stack != ClientStack && incoming_stack != ClientStack16;
  failure |= (sp >> 16) != (incoming_stack == ClientStack16 ? 0xa5c3 : 0);
  sp &= 0xffff;
#elif CPL3_STACK16
  unsigned incoming_stack = ClientStack;
  failure |= (sp >> 16) != 0xa5c3;
  sp &= 0xffff;
#else
  unsigned incoming_stack = ClientStack;
#endif
  failure |= state->cs != ClientCode || state->ss != incoming_stack ||
             state->ds != ClientData || state->es != ClientData ||
             state->fs != ClientData || state->gs != ClientStack ||
             sp > client_top || sp < client_top - 256 ||
             (state->eflags & 0x3200u) != 0x200u;
  if (vector == 8) {
    ++irq_hits;
    // A second timer interrupt shows that the first EOI reached the PIC.
    if (irq_hits == 2) {
      x86_outb(0x21, 0xff);
      *(volatile unsigned char *)client_signal_provider_offset = 1;
    }
    x86_outb(0x20, 0x20);
    return;
  }
  static const unsigned char expected[] = {0, 0x7f, 0x80, 0xff};
  unsigned hit = vector_hits++;
#if CPL3_MIXED_STACK
  failure |= incoming_stack != (hit == 1 || hit == 2 ? ClientStack16 : ClientStack);
#endif
  failure |= hit >= sizeof(expected) || vector != expected[hit] ||
             state->eax != 0x39300000u + vector ||
             state->ebx != 0x31415926u;
  state->eax += 0x10000u;
  state->eflags |= 1;
#else
  failure = 1;
#endif
}
#endif

#if CPL3_CHAIN
#if CPL3_STACK16
[[clang::x86_cpl3_interrupt_chain_table16(0x31), gnu::section(".client_chain")]]
#else
[[clang::x86_cpl3_interrupt_chain_table32(0x31), gnu::section(".client_chain")]]
#endif
void client_chain_table(void) {}

static unsigned chain_offset(unsigned vector) {
  return (unsigned)client_chain_table +
#if CPL3_STACK16
         x86_cpl3_interrupt_chain16_offset(vector);
#else
         x86_cpl3_interrupt_chain32_offset(vector);
#endif
}

static void service_chain(x86_owned_cpl3_interrupt32_state_t *state) {
  static const unsigned char vectors[] = {0, 0x7f, 0x80, 0xff};
  if (visits >= 2 * sizeof(vectors)) {
    failure = 1;
    return;
  }
  unsigned vector = vectors[visits / 2];
  if (visits & 1) {
#if CPL3_STACK16
    typedef unsigned short chain_word;
    unsigned frame_offset = (state->esp & 0xffff) + 0x10000;
#else
    typedef unsigned int chain_word;
    unsigned frame_offset = state->esp + 0x2000;
#endif
    volatile chain_word *chain = (volatile chain_word *)frame_offset;
    // Gateway ESP points at the tag followed by the original IP, CS, FLAGS.
    failure |= state->eip != chain_offset(vector & 0xe0) + 130 ||
               chain[0] != (chain_word)(signed char)vector ||
               chain[2] != ClientCode || (state->eax & 0xffff) != 0x1234 + vector;
    chain[3] |= 1;
    ++state->eax;
  } else {
    failure |= (state->eax & 0xffff) != 0x0204 || (state->ebx & 255) != vector;
    state->ecx = ClientCode;
    state->edx = chain_offset(vector);
    state->eflags &= ~1u;
  }
  ++visits;
}
#endif

#if CPL3_EXCEPTION
static unsigned exception_visits;
static unsigned exception_client_esp;
#if CPL3_RESUME_AC
enum { AlignCheck = 1u << 18, DisallowedFlags = 0x1a7000u };
extern void client_second_alignment(void), client_after_alignment(void);

static void __attribute__((noreturn)) resume_alignment(x86_context32_t context) {
#if CPL3_STACK16
  x86_resume_cpl3_16(context, ReturnStack);
#else
  x86_resume_cpl3_32(context);
#endif
}
#else
static unsigned exception_client_ebx;
#endif

#if CPL3_STACK16
[[clang::x86_owned_cpl3_exception32_stack16(ProviderData, ProviderData,
                                           ReturnStack)]]
#else
[[clang::x86_owned_cpl3_exception32(ProviderData, ProviderData)]]
#endif
void provider_exception(x86_owned_cpl3_exception32_state_t *state,
                        unsigned error) {
  volatile unsigned check = error;
  unsigned top = (unsigned)client_stack_top_offset;
  unsigned sp = state->esp;
#if CPL3_STACK16
  failure |= (sp >> 16) != 0xa5c3;
  sp &= 0xffff;
#endif
  unsigned local = (unsigned)&check;
  failure |= local <= (unsigned)provider_stack ||
             local >= (unsigned)provider_stack + ProviderStackSize - 16;
  failure |= state->cs != ClientCode || state->ss != ClientStack ||
             state->ds != ClientData || state->es != ClientData ||
             state->fs != ClientData || state->gs != ClientStack ||
             sp > top || sp < top - 256 ||
             (state->eflags & 0x3000) != 0 ||
             state->eip < (unsigned)client_entry || state->eip >= 0x1800;
#if CPL3_RESUME_AC
  unsigned visit = exception_visits++;
  failure |= error != 0 || (state->eflags & AlignCheck) == 0 ||
             (state->eflags & DisallowedFlags) != 0 || visit >= 2;
  if (visit == 0)
    exception_client_esp = state->esp;
  else
    failure |= state->esp != exception_client_esp;
  x86_context32_t client = {
      .eax = state->eax, .ebx = state->ebx, .ecx = state->ecx,
      .edx = state->edx, .esi = state->esi, .edi = state->edi,
      .ebp = state->ebp, .ds = state->ds, .es = state->es, .fs = state->fs,
      .gs = state->gs, .cs = state->cs, .ss = state->ss,
      .eip = (unsigned)(visit == 0 ? client_second_alignment
                                    : client_after_alignment),
      .esp = state->esp,
      .eflags = (visit == 0 ? state->eflags : state->eflags & ~AlignCheck) |
                DisallowedFlags};
  resume_alignment(client);
#else
  const unsigned char *instruction =
      (const unsigned char *)(0x10000u + state->eip);
  if (exception_visits == 0) {
    failure |= error != 0 || *instruction != 0xfa ||
               state->eax != 0xabcd0123u || (state->ebx >> 16) != 0x1234u;
    exception_client_esp = state->esp;
    exception_client_ebx = state->ebx;
    state->eax = 0x9abc0456u;
    state->eflags |= 1;
    ++state->eip;
  } else if (exception_visits == 1) {
    failure |= error != 0 || *instruction != 0xfb ||
               state->eax != 0x9abc0456u || state->ebx != exception_client_ebx ||
               state->esp != exception_client_esp ||
               (state->eflags & 1u) == 0;
    ++state->eip;
  } else {
    failure |= exception_visits != 2 || error != (CPL3_WRONG_ERROR ? 0x68 : 0x60) ||
               instruction[0] != 0x36 || instruction[1] != 0x8e ||
               instruction[2] != 0x5c || instruction[3] != 22 ||
               state->eax != 0x12345678u;
    state->eax = 0xabcdef01u;
    state->eip += 4;
  }
  state->ss = 0xffff;
  state->esp = 0xdeadbeefu;
  state->cs = 0xffff;
  ++exception_visits;
#endif
}
#endif

#if CPL3_MIXED_DEBUG
volatile unsigned provider_debug_base;
static volatile unsigned debug_target_hits;
static volatile unsigned debug_watched;
static volatile unsigned execute_events, watch_events, user_steps;
static volatile unsigned debug_phase;
unsigned int __readdr(unsigned int);
void __writedr(unsigned int, unsigned int);

[[gnu::noinline]] static void debug_target(void) {
  ++debug_target_hits;
}

[[clang::x86_owned_mixed_debug32(
    ProviderData, ProviderData,
    X86_OWNED_DEBUG32_SET_RF | X86_OWNED_DEBUG32_CLEAR_TF)]]
void provider_debug(x86_owned_mixed_debug32_state_t *state) {
  unsigned dr6 = __readdr(6);
  volatile unsigned local_probe = dr6;
  unsigned local = (unsigned)&local_probe;
  failure |= (__builtin_ia32_readeflags_u32() & 0x700u) != 0;
  if ((state->cs & 3) == 0) {
    unsigned base = (unsigned)launch_stack;
    failure |= state->cs != ProviderCode || state->ss != ProviderData ||
               state->ds != ProviderData || state->es != ProviderData ||
               state->fs != 0 || state->gs != 0 ||
               state->esp < base || state->esp >= base + sizeof(launch_stack) ||
               local < base || local >= state->esp ||
               (dr6 & 0x400fu) != 1;
    if (debug_phase == 1) {
      failure |= state->eip != (unsigned)debug_target;
      ++execute_events;
      state->eflags |= 0x10000u;
    } else {
      failure |= debug_phase != 2 || debug_watched != 0x391u;
      ++watch_events;
    }
  } else {
    unsigned stack = (unsigned)provider_stack;
    unsigned client_top = (unsigned)client_stack_top_offset;
    failure |= state->cs != ClientCode || state->ss != ClientStack ||
               state->ds != ClientData || state->es != ClientData ||
               state->fs != ClientData || state->gs != ClientStack ||
               state->esp < client_top - 64 || state->esp > client_top ||
               state->eax != 0x391abcdeu || (dr6 & 0x400fu) != 0x4000u ||
               (state->eflags & 0x100u) == 0 ||
               local < stack || local >= stack + ProviderStackSize;
    ++user_steps;
    state->eflags &= ~0x100u;
  }
  // Edits to structural fields must be ignored in both return paths.
  state->cs = state->ss = 0xffff;
  state->esp = 0xdeadbeefu;
  __writedr(6, 0xffff0ff0u);
}

static void exercise_provider_debug(void) {
  __writedr(7, 0);
  __writedr(6, 0xffff0ff0u);
  debug_phase = 1;
  unsigned target = provider_debug_base + (unsigned)debug_target;
  __writedr(0, target);
  __writedr(7, 1);
  debug_target();
  debug_target();
  unsigned active = __readdr(7);
  __writedr(7, 0);
  failure |= debug_target_hits != 2 || execute_events != 2 ||
             __readdr(0) != target || (active & 0x000f0003u) != 1;

  debug_phase = 2;
  __writedr(0, provider_debug_base + (unsigned)&debug_watched);
  __writedr(7, 0x00010001u);
  debug_watched = 0x391u;
  active = __readdr(7);
  __writedr(7, 0);
  failure |= watch_events != 1 || (active & 0x000f0003u) != 0x00010001u;
}
#endif

#if CPL3_EXACT_ALLOCA
static volatile unsigned exact_count, exact_result;
struct ordinary_frame {
  unsigned eip, cs, eflags;
};

[[gnu::interrupt]] void provider_exact_alloca(struct ordinary_frame *frame) {
  (void)frame;
  unsigned count = exact_count;
  volatile unsigned char *first = __builtin_x86_alloca_exact(3);
  volatile unsigned char *second = __builtin_x86_alloca_exact(5);
  volatile unsigned char *third = __builtin_x86_alloca_exact(count);
  first[0] = 0x21;
  second[0] = 0x43;
  third[0] = 0x65;
  third[count - 1] = 0x87;
  exact_result = (unsigned)first - (unsigned)second == 5 &&
                 (unsigned)second - (unsigned)third == count &&
                 first[0] == 0x21 && second[0] == 0x43 && third[0] == 0x65 &&
                 third[count - 1] == 0x87;
}
#endif

[[noreturn]] void provider_start(void) {
#if CPL3_EXACT_ALLOCA
  x86_intcall32_regs_t input = {0};
  exact_count = 11;
  x86_intcall32(0x30, &input);
  failure |= exact_result != 1;
  exact_count = 13;
  exact_result = 0;
  x86_intcall32(0x30, &input);
  failure |= exact_result != 1;
#endif
#if CPL3_SEGMENT_ACCESS
  // ClientData has a base 0x1000 above ProviderData. Both selectors map
  // these bytes with different offsets, so a plain DS store cannot pass.
  static volatile unsigned values[3];
  unsigned offset = (unsigned)&values[0] - 0x1000u;
  values[0] = 0xaabbccddu;
  values[1] = 0x20304050u;
  values[2] = 0x50607080u;
  failure |= __builtin_x86_read_ds() != ProviderData ||
             __builtin_x86_read_es() != ProviderData ||
             __builtin_x86_read_ss() != ReturnStack;
  __builtin_x86_store_es8(ClientData, offset + 1, 0x23);
  failure |= values[0] != 0xaabb23ddu ||
             __builtin_x86_read_es() != ProviderData;
  __builtin_x86_store_es16(ClientData, offset + 2, 0x789a);
  failure |= values[0] != 0x789a23ddu ||
             __builtin_x86_read_es() != ProviderData;
  __builtin_x86_store_es32(ClientData, offset + 4, 0x12345678u);
  failure |= values[0] != 0x789a23ddu || values[1] != 0x12345678u ||
             values[2] != 0x50607080u ||
             __builtin_x86_read_es() != ProviderData ||
             __builtin_x86_read_ds() != ProviderData ||
             __builtin_x86_read_ss() != ReturnStack;
#endif
  x86_ltr(TaskSelector);
  if (x86_str() != TaskSelector)
    failure = 1;
#if CPL3_MIXED_DEBUG
  exercise_provider_debug();
#endif
#if CPL3_FAR_HANDLER
  volatile unsigned *frame = (volatile unsigned *)(
      client_stack_provider_offset + ClientStackTop - 512);
  frame[0] = (unsigned)far_handler_iret_continuation;
  frame[1] = ClientCode;
  frame[2] = 0x11223344u;
  frame[3] = 0x55667788u;
  frame[4] = 0x99aabbccu;
  frame[5] = 0xddeeff00u;
  frame[6] = 0x6a7b8c9du;
  *(volatile unsigned *)(client_stack_provider_offset + ClientStackTop - 1004) =
      0x3c5aa5c3u;
  x86_context32_t client = {.ebx = 0xb1b2b3b4u,
                            .esi = 0xe1e2e3e4u,
                            .edi = 0xf1f2f3f4u,
                            .ebp = 0x13579bdfu,
                            .cs = ClientCode,
                            .ds = ClientData,
                            .es = ClientData,
                            .fs = ClientData,
                            .gs = ClientStack,
                            .ss = ClientStack,
                            .eip = (unsigned long)far_handler,
                            .esp = (unsigned long)far_handler_iret_frame_offset,
                            .eflags = 2};
  x86_enter_cpl3_32(client);
#else
  x86_context32_t client = {.cs = ClientCode,
                            .ds = ClientData,
                            .es = ClientData,
                            .fs = ClientData,
                            .gs = ClientStack,
                            .ss = ClientStack,
                            .eip = (unsigned long)client_entry,
                            .esp = (unsigned long)client_stack_top_offset,
                            .eflags = CPL3_VECTOR ? 0x202 : 2};
#if CPL3_RESUME_AC
  failure |= (x86_read_cr0() & (1u << 18)) == 0;
#if CPL3_STACK16
  client.esp |= 0xa5c30000u;
#endif
  client.eflags |= AlignCheck | DisallowedFlags;
  resume_alignment(client);
#elif CPL3_MIXED_STACK
  x86_enter_cpl3_32(client);
#elif CPL3_STACK16
  client.esp |= 0xa5c30000u;
#if CPL3_EXCEPTION
  client.eax = 0xabcd0123u;
  client.ebx = 0x12345678u;
#endif
  client.esi = 0x56780000u;
  client.edi = 0x67890000u;
  client.ebp = 0x789a0000u;
  x86_enter_cpl3_16(client, ReturnStack);
#elif CPL3_EXCEPTION
  client.eax = 0xabcd0123u;
  client.ebx = 0x12345678u;
  x86_enter_cpl3_32(client);
#elif CPL3_MIXED_DEBUG
  client.eax = 0x391abcdeu;
  client.eflags |= 0x100u;
  x86_enter_cpl3_32(client);
#else
  x86_enter_cpl3_32(client);
#endif
#endif
}

#if !CPL3_STACK16 && !CPL3_EXCEPTION && !CPL3_MIXED_DEBUG && !CPL3_CHAIN && !CPL3_VECTOR && !CPL3_FAR_HANDLER
[[noreturn]] static void launch_callback(void) {
  // The DPL3 callback consumes this same-CPL IRETD frame. Its code and
  // stack selectors deliberately have different descriptor bases.
  volatile unsigned *frame =
      (volatile unsigned *)(client_stack_provider_offset + ClientStackTop - 12);
  frame[0] = (unsigned)callback_return;
  frame[1] = ClientCode;
  frame[2] = 0x403; // DF, CF and the reserved fixed bit.
  x86_context32_t client = {.eax = 0xa1020304,
                            .ebx = 0xb5060708,
                            .ecx = 0xc90a0b0c,
                            .edx = 0xdd0e0f10,
                            .esi = 0xe1121314,
                            .edi = 0xf5161718,
                            .ebp = 0x091a1b1c,
                            .cs = ClientCode,
                            .ds = ClientData,
                            .es = ClientData,
                            .fs = ClientData,
                            .gs = ClientStack,
                            .ss = ClientStack,
                            .eip = (unsigned)client_callback_offset,
                            .esp = (unsigned)client_stack_top_offset - 12,
                            .eflags = 2};
  x86_enter_cpl3_32(client);
}

#endif

#if CPL3_CHAIN || CPL3_VECTOR
static void service_provider_gate(x86_owned_cpl3_interrupt32_state_t *state)
#else
#if CPL3_STACK16
[[clang::x86_owned_cpl3_interrupt32_stack16(ProviderData, ProviderData,
                                           ReturnStack)]]
#else
[[clang::x86_owned_cpl3_interrupt32(ProviderData, ProviderData)]]
#endif
void provider_gate(x86_owned_cpl3_interrupt32_state_t *state)
#endif
{
  volatile unsigned provider_local = 0xc01d0000u | visits;
  unsigned local = (unsigned)&provider_local;
  unsigned stack = (unsigned)provider_stack;
  unsigned client_top = (unsigned)client_stack_top_offset;
  unsigned client_sp = state->esp;
#if CPL3_STACK16 && !CPL3_MIXED_STACK
  failure |= (client_sp >> 16) != 0xa5c3;
  client_sp &= 0xffff;
#endif
  if (visits < sizeof(provider_client_esps) / sizeof(provider_client_esps[0]))
    provider_client_esps[visits] = state->esp;
  failure |= local <= stack || local >= stack + ProviderStackSize - 16;
  failure |= state->cs != ClientCode || state->ss != ClientStack ||
             state->ds != ClientData || state->es != ClientData ||
             state->fs != ClientData || state->gs != ClientStack ||
             client_sp > client_top || client_sp < client_top - 256 ||
             state->eip < (unsigned)client_entry ||
#if CPL3_VECTOR
             state->eip >= (unsigned)client_image_end ||
#elif CPL3_CHAIN
             state->eip >= (unsigned)client_entry + 0x1400 ||
#else
             state->eip >= (unsigned)client_entry + 0x800 ||
#endif
             (state->eflags & 0x3000) != 0;

#if CPL3_VECTOR
  if (state->eax == 0xdec04c00u) {
    failure |= irq_hits != 2 || vector_hits != 4;
#elif CPL3_CHAIN
  if (state->eax == 0xdec04c00u) {
    failure |= visits != 8;
#elif CPL3_MIXED_DEBUG
  if (state->eax == 0xdec04c00u) {
    failure |= execute_events != 2 || watch_events != 1 || user_steps != 1 ||
               (state->eflags & 0x100u) != 0;
#elif CPL3_RESUME_AC
  if (state->eax == 0xdec04c00u && visits == 0) {
    failure |= exception_visits != 2 ||
               (state->eflags & (AlignCheck | DisallowedFlags)) != 0;
#elif CPL3_STACK16 || CPL3_EXCEPTION || CPL3_FAR_HANDLER
  if (state->eax == 0xdec04c00u && visits == (CPL3_EXCEPTION ? 1u : 2u)) {
#else
  if (state->eax == 0xdec04c00u && visits == 2) {
    ++visits;
    launch_callback();
  }

  if (visits == 3) {
    failure |= state->eip != (unsigned)callback_return + 2 ||
               state->esp != client_top || state->eflags != 0x403 ||
               state->eax != 0xa1020304 || state->ebx != 0xb5060708 ||
               state->ecx != 0xc90a0b0c || state->edx != 0xdd0e0f10 ||
               state->esi != 0xe1121314 || state->edi != 0xf5161718 ||
               state->ebp != 0x091a1b1c;
#endif
#if CPL3_EXCEPTION && !CPL3_RESUME_AC
    failure |= exception_visits != 3 || visits != 1;
#endif
    provider_result = failure ? 0x33 : 0xc3;
    x86_context32_t monitor = {.cs = MonitorCode,
                               .ds = MonitorData,
                               .es = MonitorData,
                               .ss = MonitorData,
                               .eip = (unsigned long)monitor_resume_offset,
                               .esp = (unsigned long)monitor_stack_top,
                               .eflags = 2};
    x86_context_transfer32(monitor);
  }

#if CPL3_CHAIN
  service_chain(state);
  return;
#elif CPL3_EXCEPTION && !CPL3_RESUME_AC
  failure |= visits != 0 || exception_visits != 3 ||
             state->eax != 0xabcdef01u;
  state->eflags |= 1;
#else
  failure |= state->eax != 0x12340006u + visits || state->ebx != 0x2345002bu ||
             state->ecx != 0x34560203u || state->edx != 0x45670405u ||
             state->esi != 0x56780607u || state->edi != 0x67890809u ||
             state->ebp != 0x789a0a0bu;
#if !CPL3_STACK16 && !CPL3_EXCEPTION && !CPL3_MIXED_DEBUG && !CPL3_CHAIN && !CPL3_VECTOR && !CPL3_FAR_HANDLER
  failure |= (state->eflags & 1u) == 0;
#endif
  state->eax = 0x1234c001u + visits;
  state->eflags = (state->eflags & ~1u) | visits | 0x3000u;
#endif
  state->ss = 0xffffu;
  state->esp = 0xdeadbeefu;
  state->cs = 0xffffu;
  state->eip = 0xdeadbeefu;
  ++visits;
}
