// REQUIRES: x86-registered-target
// Issue #329: preserve the original COMMAND.COM set_date compiler regression.
// RUN: %clang --target=ia16-pc-none-omf -march=8086 -mmemory-model=tiny -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.8086.tiny.o
// RUN: %clang --target=ia16-pc-none-omf -march=8086 -mmemory-model=small -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.8086.small.o
// RUN: %clang --target=ia16-pc-none-omf -march=8086 -mmemory-model=medium -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.8086.medium.o
// RUN: %clang --target=ia16-pc-none-omf -march=8086 -mmemory-model=compact -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.8086.compact.o
// RUN: %clang --target=ia16-pc-none-omf -march=8086 -mmemory-model=large -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.8086.large.o
// RUN: %clang --target=ia16-pc-none-omf -march=80186 -mmemory-model=small -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.80186.small.o
// RUN: %clang --target=ia16-pc-none-omf -march=80286 -mmemory-model=small -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.80286.small.o
// RUN: %clang --target=ia16-pc-none-omf -march=v20 -mmemory-model=small -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.v20.small.o
// RUN: %clang --target=ia16-pc-none-omf -march=v30 -mmemory-model=small -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.v30.small.o
// RUN: %clang --target=ia16-pc-none-omf -march=i386 -mmemory-model=small -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.i386.small.o
// RUN: %clang --target=ia16-pc-none-omf -march=i486 -mmemory-model=small -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -Oz -std=gnu23 -fwatcom-compat -Wall -Wextra -c %s -o %t.i486.small.o

/* ChickenParts/llvm addde169: "ran out of registers during register allocation in function set_date". Reduced
 * from ChickenDOS src/command/shell_builtins.c (parse_decimal_component, parse_date_text, set_date). See run.sh. */
#include <ia16intrin.h>
#include <stdint.h>
typedef ia16_regs_t __attribute__((address_space(2))) * shell_regs_ptr_t;
const char* skip_builtin_spaces(const char* text);
void print_char(unsigned char byte);
void print_text(const char* text);
static bool parse_decimal_component(const char** text, unsigned* value) {
 const char* cursor = *text;
 if (*cursor < '0' || *cursor > '9')
  return false;
 unsigned parsed = 0;
 do {
  unsigned digit = (unsigned) (*cursor++ - '0');
  if (parsed > 999 || (parsed == 999 && digit > 9))
   return false;
  parsed = parsed * 10 + digit;
 } while (*cursor >= '0' && *cursor <= '9');
 *text = cursor;
 *value = parsed;
 return true;
}
static bool date_is_valid(unsigned year, unsigned month, unsigned day) {
 static const uint8_t days_per_month[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
 if (year < 1980 || year > 2099 || month < 1 || month > 12 || day < 1)
  return false;
 unsigned maximum = days_per_month[month - 1];
 if (month == 2 && year % 4 == 0 && (year % 100 != 0 || year % 400 == 0))
  maximum = 29;
 return day <= maximum;
}
static bool parse_date_text(const char* text, unsigned* year, unsigned* month, unsigned* day) {
 text = skip_builtin_spaces(text);
 unsigned components[3];
 unsigned count = 0;
 while (count < 3) {
  if (!parse_decimal_component(&text, &components[count]))
   return false;
  ++count;
  if (*text != '-' && *text != '.' && *text != '/')
   break;
  if (count == 3)
   return false;
  ++text;
 }
 while (*text == ' ' || *text == '\t')
  ++text;
 if (*text || count == 0)
  return false;
 unsigned parsed_year, parsed_month, parsed_day;
 if (count == 3) {
  parsed_month = components[0];
  parsed_day = components[1];
  parsed_year = components[2];
  if (parsed_year < 100)
   parsed_year += parsed_year >= 80 ? 1900 : 2000;
 } else {
  ia16_regs_t regs = {};
  regs.ax = 0x2a00;
  __builtin_ia16_intcall((0x21), ((shell_regs_ptr_t) &regs));
  parsed_year = regs.cx;
  if (count == 1) {
   parsed_month = regs.dx >> 8;
   parsed_day = components[0];
  } else {
   parsed_month = components[0];
   parsed_day = components[1];
  }
 }
 if (!date_is_valid(parsed_year, parsed_month, parsed_day))
  return false;
 *year = parsed_year;
 *month = parsed_month;
 *day = parsed_day;
 return true;
}
static void print_two_digits(unsigned value) {
 print_char((unsigned char) ('0' + value / 10));
 print_char((unsigned char) ('0' + value % 10));
}
static void print_date(void) {
 ia16_regs_t regs = {};
 regs.ax = 0x2a00;
 __builtin_ia16_intcall((0x21), ((shell_regs_ptr_t) &regs));
 unsigned month = regs.dx >> 8;
 unsigned day = regs.dx & 0xff;
 print_two_digits(month);
 print_char('-');
 print_two_digits(day);
 print_char('-');
 unsigned year = regs.cx;
 print_char((unsigned char) ('0' + year / 1000));
 print_char((unsigned char) ('0' + year / 100 % 10));
 print_two_digits(year % 100);
 print_text("\r\n");
}
bool set_date(const char* text) {
 unsigned year, month, day;
 if (!parse_date_text(text, &year, &month, &day))
  return false;
 ia16_regs_t regs = {};
 regs.ax = 0x2b00;
 regs.cx = year;
 regs.dx = (month << 8) | day;
 __builtin_ia16_intcall((0x21), ((shell_regs_ptr_t) &regs));
 return (regs.ax & 0xff) == 0;
}
