/* Runtime checks for IA-16 far-member and huge-pointer accesses. */
typedef unsigned char byte;
typedef unsigned short word;
typedef unsigned long dword;

typedef volatile byte __far *far_bytes;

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
