/* Freestanding consumer of the Clang IA-16 DOS startup contract. */
#ifndef IA16_EXPECTED_PROGRAM_PATH
#error IA16_EXPECTED_PROGRAM_PATH must be provided by the startup fixture
#endif

__near volatile unsigned char ia16_startup_bss_probe;
__near volatile unsigned char ia16_startup_constructor_seen;
__near volatile unsigned short ia16_startup_constructor_sp;

static void startup_constructor(void) __attribute__((constructor));

static void startup_constructor(void) {
  volatile unsigned char frame[64];
  unsigned int i;

  __asm__ volatile("movw %%sp, %%ax\n\t"
                   "cmpw $__ia16_startup_stack_floor, %%ax\n\t"
                   "jb 1f\n\t"
                   "subw $__ia16_startup_stack_floor, %%ax\n\t"
                   "jmp 2f\n"
                   "1: xorw %%ax, %%ax\n"
                   "2: movw %%ax, %0"
                   : "=m"(ia16_startup_constructor_sp) : : "ax", "memory");
  for (i = 0; i < sizeof(frame); ++i)
    frame[i] = (unsigned char)(i ^ 0x5a);
  if (frame[0] == 0x5a && frame[63] == (unsigned char)(63 ^ 0x5a))
    ia16_startup_constructor_seen = 0xa5;
}

static int equal(const char *left, const char *right) {
  while (*left && *left == *right) {
    ++left;
    ++right;
  }
  return *left == *right;
}

static unsigned int length(const char *text) {
  unsigned int result = 0;
  while (text[result])
    ++result;
  return result;
}

static int expected_program_path(const char *path) {
  return equal(path, IA16_EXPECTED_PROGRAM_PATH);
}

static int check_environment(char **envp) {
  unsigned int i;
  unsigned int short_entries = 0;
  unsigned int long_entries = 0;

  for (i = 0; i < 128; ++i) {
    unsigned int j;
    if (!envp[i])
      return 0x4b;
    if (equal(envp[i], "A=1")) {
      ++short_entries;
      continue;
    }
    if (length(envp[i]) != 3586 || envp[i][0] != 'X' || envp[i][1] != '=')
      return 0x47;
    for (j = 2; j < 3586; ++j)
      if (envp[i][j] != 'A')
        return 0x48;
    ++long_entries;
  }
  if (envp[128] != 0)
    return 0x49;
  return short_entries == 127 && long_entries == 1 ? 0 : 0x4a;
}

static void report_current_psp(void) {
  __asm__ volatile("movb $0x62, %%ah\n\t"
                   "int $0x21\n\t"
                   "movw %%bx, %%es\n\t"
                   "movw %%es:0x16, %%dx\n\t"
                   "movw %%dx, %%es\n\t"
                   "movw %%bx, %%es:0x80"
                   : : : "ax", "bx", "dx", "es", "memory");
}

static int check_ordinary(int argc, char **argv, char **envp) {
  int environment_result;

  if (!expected_program_path(argv[0]))
    return 0x41;
  if (argc != 4 || argv[4] != 0)
    return 0x42;
  if (!equal(argv[1], "one"))
    return 0x43;
  if (!equal(argv[2], "two words"))
    return 0x44;
  if (!equal(argv[3], "a\"b"))
    return 0x45;
  environment_result = check_environment(envp);
  return environment_result;
}

static int check_combined_limits(int argc, char **argv, char **envp) {
  unsigned int i;
  int environment_result;

  if (!expected_program_path(argv[0]))
    return 0x51;
  if (argc != 64 || argv[64] != 0)
    return 0x52;
  for (i = 1; i < 63; ++i)
    if (!equal(argv[i], "x"))
      return 0x53;
  if (!equal(argv[63], "xx"))
    return 0x54;
  environment_result = check_environment(envp);
  return environment_result;
}

int atexit(void (*function)(void)) { return function ? 0 : 1; }

void exit(int status) __attribute__((noreturn));

void exit(int status) {
  __asm__ volatile("movb $0x4c, %%ah\n\tint $0x21" : : "a"(status) : "memory");
  __builtin_unreachable();
}

int main(int argc, char **argv, char **envp) {
  int result;

#ifdef IA16_STARTUP_PATH_BOUNDARY_PROBE
  __asm__ volatile("movw $0x00e9, %%dx\n\t"
                   "movb $'M', %%al\n\t"
                   "outb %%al, %%dx"
                   : : : "ax", "dx");
#endif
  report_current_psp();

  if (ia16_startup_bss_probe != 0)
    return 0x61;
  if (ia16_startup_constructor_seen != 0xa5)
    return 0x62;
  if (ia16_startup_constructor_sp < 128)
    return 0x63;
  if (argc == 64) {
    result = check_combined_limits(argc, argv, envp);
    return result ? result : 0x32;
  }
  result = check_ordinary(argc, argv, envp);
  return result ? result : 0x31;
}
