/* Runtime checks for IA-16 far-member and huge-pointer accesses. */
typedef unsigned char byte;
typedef unsigned short word;
typedef unsigned long dword;

typedef volatile byte __far *far_bytes;
typedef word __far *far_words;

typedef struct {
  word prefix;
  dword value;
} far_cross_record;
typedef volatile far_cross_record __far *far_cross_record_ptr;

typedef struct {
  word first;
  word second;
} far_pair;
typedef volatile far_pair __far *far_pair_ptr;

typedef struct {
  dword value;
} huge_cross_record;
typedef volatile huge_cross_record __huge *huge_cross_record_ptr;

/* The MZ profile asks DOS for all available memory. Return the unused part
   of the process block before allocating a separate 64KB-plus test region. */
static int resize_process_block(void) {
#if defined(__TINY__)
  /* DOS gives a COM program one 64KB segment and may not permit growing it. */
  return 1;
#else
  word flags;
  __asm__ volatile("movw $0x6200, %%ax\n\t"
                   "int $0x21\n\t"
                   "movw %%bx, %%es\n\t"
                   "movw $0x4a00, %%ax\n\t"
                   "movw $0x2000, %%bx\n\t"
                   "int $0x21\n\t"
                   "pushfw\n\t"
                   "popw %0"
                   : "=m"(flags)
                   :
                   : "ax", "bx", "cx", "dx", "si", "di", "es",
                     "memory", "cc");
  return (flags & 1) == 0;
#endif
}

static word allocate_paragraphs(word paragraphs) {
  word ax = 0x4800;
  word bx = paragraphs;
  word flags;
  __asm__ volatile("int $0x21\n\t"
                   "pushfw\n\t"
                   "popw %2"
                   : "+a"(ax), "+b"(bx), "=m"(flags)
                   :
                   : "cx", "dx", "si", "di", "es", "memory", "cc");
  return (flags & 1) == 0 ? ax : 0;
}

static int free_segment(word segment) {
  word flags;
  __asm__ volatile("movw %1, %%es\n\t"
                   "movw $0x4900, %%ax\n\t"
                   "int $0x21\n\t"
                   "pushfw\n\t"
                   "popw %0"
                   : "=m"(flags)
                   : "m"(segment)
                   : "ax", "bx", "cx", "dx", "si", "di", "es",
                     "memory", "cc");
  return (flags & 1) == 0;
}

static void clobber_es(word segment) {
  __asm__ volatile("movw %0, %%es" : : "r"(segment) : "es");
}

/* The packed integer path must carry from offset into segment. Keep these
   helpers externally visible and noinline so the caller cannot turn them into
   typed far-pointer arithmetic. */
__attribute__((noinline)) byte ia16_test_packed_far_load_add4(
    unsigned long packed) {
  return *(far_bytes)(packed + 4UL);
}

__attribute__((noinline)) void ia16_test_packed_far_store_add4(
    unsigned long packed, byte value) {
  *(far_bytes)(packed + 4UL) = value;
}

/* Keep the word load nonvolatile so optimizer narrowing exercises the
   MachinePointerInfo byte delta on the high-byte access. */
__attribute__((noinline)) byte ia16_test_packed_far_highbyte_add4(
    unsigned long packed) {
  word value = *(far_words)(packed + 4UL);
  return (byte)(value >> 8);
}

__attribute__((noinline)) byte ia16_test_typed_far_load_add4(far_bytes base) {
  return base[4];
}

__attribute__((noinline)) void ia16_test_typed_far_store_add4(
    far_bytes base, byte value) {
  base[4] = value;
}

#if defined(__COMPACT__) || defined(__LARGE__)
typedef volatile byte *default_bytes;
typedef word *default_words;

__attribute__((noinline)) byte ia16_test_default_packed_load_add4(
    unsigned long packed) {
  return *(default_bytes)(packed + 4UL);
}

__attribute__((noinline)) void ia16_test_default_packed_store_add4(
    unsigned long packed, byte value) {
  *(default_bytes)(packed + 4UL) = value;
}

__attribute__((noinline)) byte ia16_test_default_packed_highbyte_add4(
    unsigned long packed) {
  word value = *(default_words)(packed + 4UL);
  return (byte)(value >> 8);
}

__attribute__((noinline)) byte ia16_test_default_typed_load_add4(
    default_bytes base) {
  return base[4];
}

__attribute__((noinline)) void ia16_test_default_typed_store_add4(
    default_bytes base, byte value) {
  base[4] = value;
}
#endif

static int check_reload_after_es_clobber(word segment) {
  far_bytes base = (far_bytes)(unsigned long)
      __builtin_ia16_mkfp(segment, 0x0100);
  far_bytes wrong = (far_bytes)(unsigned long)
      __builtin_ia16_mkfp((word)(segment + 1), 0x0100);
  far_pair_ptr pair = (far_pair_ptr)(unsigned long)
      __builtin_ia16_mkfp(segment, 0x0100);

  base[0] = 0x57;
  base[1] = 0x13;
  base[2] = 0x68;
  base[3] = 0x24;
  wrong[2] = 0;
  wrong[3] = 0;

  word first = pair->first;
  clobber_es((word)(segment + 1));
  word second = pair->second;
  return first == 0x1357 && second == 0x2468;
}

int ia16_fastcc_extra_test(void) {
  if (!resize_process_block())
    return 0;

  /* 0x1002 paragraphs cover both sides of a 64KB linear boundary. */
  word segment = allocate_paragraphs(0x1002);
  if (!segment)
    return 0;

  far_bytes at_zero = (far_bytes)(unsigned long)
      __builtin_ia16_mkfp(segment, 0);
  far_bytes at_boundary = (far_bytes)(unsigned long)
      __builtin_ia16_mkfp(segment, 0xfffe);
  far_bytes one_paragraph_later = (far_bytes)(unsigned long)
      __builtin_ia16_mkfp((word)(segment + 1), 0);
  far_bytes fixed_segment_two = (far_bytes)(unsigned long)
      __builtin_ia16_mkfp(segment, 2);
  far_bytes advanced_segment_two = (far_bytes)(unsigned long)
      __builtin_ia16_mkfp((word)(segment + 1), 2);
  far_bytes one_64kb_later = (far_bytes)(unsigned long)
      __builtin_ia16_mkfp((word)(segment + 0x1000), 0);
  far_cross_record_ptr far_record = (far_cross_record_ptr)(unsigned long)
      __builtin_ia16_mkfp(segment, 0xfffc);
  unsigned long huge_linear = ((unsigned long)segment << 4) + 0xfffeUL;
  huge_cross_record_ptr huge_record = (huge_cross_record_ptr)huge_linear;

  /* AS3 keeps the segment fixed when the second word wraps to offset zero. */
  at_boundary[0] = 0x44;
  at_boundary[1] = 0x33;
  at_zero[0] = 0x22;
  at_zero[1] = 0x11;
  one_paragraph_later[0] = 0xcc;
  one_paragraph_later[1] = 0xcc;
  if (far_record->value != 0x11223344UL)
    goto fail;
  far_record->value = 0xa1b2c3d4UL;
  if (at_boundary[0] != 0xd4 || at_boundary[1] != 0xc3 ||
      at_zero[0] != 0xb2 || at_zero[1] != 0xa1 ||
      one_paragraph_later[0] != 0xcc || one_paragraph_later[1] != 0xcc)
    goto fail;

  /* A typed far GEP wraps only the offset, while packed integer addition
     carries into the segment. These addresses differ by one paragraph. */
  unsigned long packed_base =
      (unsigned long)__builtin_ia16_mkfp(segment, 0xfffe);
  fixed_segment_two[0] = 0x31;
  advanced_segment_two[0] = 0x72;
  far_bytes typed_base = (far_bytes)packed_base;
  if (ia16_test_typed_far_load_add4(typed_base) != 0x31 ||
      ia16_test_packed_far_load_add4(packed_base) != 0x72)
    goto fail;
  ia16_test_typed_far_store_add4(typed_base, 0x42);
  if (fixed_segment_two[0] != 0x42 || advanced_segment_two[0] != 0x72)
    goto fail;
  ia16_test_packed_far_store_add4(packed_base, 0x84);
  if (fixed_segment_two[0] != 0x42 || advanced_segment_two[0] != 0x84)
    goto fail;

  /* Narrowing a word load to its high byte must apply the generated +1
     within the fixed segment. At seg:ffff it reads seg:0, not seg+1:0. */
  unsigned long packed_boundary =
      (unsigned long)__builtin_ia16_mkfp(segment, 0xfffb);
  unsigned long packed_carry_boundary =
      (unsigned long)__builtin_ia16_mkfp(segment, 0xfffe);
  at_zero[0] = 0x2a;
  one_64kb_later[0] = 0x9b;
  advanced_segment_two[1] = 0x3b;
  if (ia16_test_packed_far_highbyte_add4(packed_boundary) != 0x2a ||
      ia16_test_packed_far_highbyte_add4(packed_carry_boundary) != 0x3b)
    goto fail;

#if defined(__COMPACT__) || defined(__LARGE__)
  byte *default_base = (byte *)packed_base;
  if (ia16_test_default_typed_load_add4(default_base) != 0x42 ||
      ia16_test_default_packed_load_add4(packed_base) != 0x84)
    goto fail;
  ia16_test_default_typed_store_add4(default_base, 0x53);
  if (fixed_segment_two[0] != 0x53 || advanced_segment_two[0] != 0x84)
    goto fail;
  ia16_test_default_packed_store_add4(packed_base, 0x95);
  if (fixed_segment_two[0] != 0x53 || advanced_segment_two[0] != 0x95)
    goto fail;
  if (ia16_test_default_packed_highbyte_add4(packed_boundary) != 0x2a ||
      ia16_test_default_packed_highbyte_add4(packed_carry_boundary) != 0x3b)
    goto fail;
#endif

  /* AS4 is linear: offset 14 plus the second word carries to segment+1. */
  at_boundary[0] = 0x44;
  at_boundary[1] = 0x33;
  one_64kb_later[0] = 0x22;
  one_64kb_later[1] = 0x11;
  if (huge_record->value != 0x11223344UL)
    goto fail;
  huge_record->value = 0xa1b2c3d4UL;
  if (at_boundary[0] != 0xd4 || at_boundary[1] != 0xc3 ||
      one_64kb_later[0] != 0xb2 || one_64kb_later[1] != 0xa1)
    goto fail;

  if (!check_reload_after_es_clobber(segment))
    goto fail;
  return free_segment(segment);

fail:
  (void)free_segment(segment);
  return 0;
}
