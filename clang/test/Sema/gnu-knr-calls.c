// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -fsyntax-only -verify=off %s
// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -fgnu-knr-calls -fsyntax-only -verify=on %s
// RUN: %clang_cc1 -x objective-c -std=gnu89 -Wno-deprecated-non-prototype -fgnu-knr-calls -fsyntax-only -verify=on %s

struct disk_label;

int use_buffer(buffer)
char *buffer;
{
  return buffer != 0;
}

int use_word(word)
unsigned word;
{
  return word != 0;
}

int use_int(value)
int value;
{
  return value;
}

int integer_to_buffer(void) {
  return use_buffer(0x1000); // off-error {{incompatible integer to pointer conversion passing 'int' to parameter of type 'char *'}}
}

int object_to_buffer(void) {
  struct disk_label *label = 0;
  return use_buffer(label); // off-error {{incompatible pointer types passing 'struct disk_label *' to parameter of type 'char *'}}
}

int buffer_to_word(void) {
  return use_word("word"); // off-error {{incompatible pointer to integer conversion passing 'char[5]' to parameter of type 'unsigned int'}}
}

int wrong_arity(void) {
  return use_int("bad", (char)1); // off-error {{incompatible pointer to integer conversion passing 'char[4]' to parameter of type 'int'}} off-warning {{too many arguments}} on-warning {{too many arguments}}
}

int inherited_prototype(int);

int inherited_prototype(value)
int value;
{
  return value;
}

int prototype_stays_strict(void) {
  return inherited_prototype("bad"); // off-error {{incompatible pointer to integer conversion passing 'char[4]' to parameter of type 'int'}} on-error {{incompatible pointer to integer conversion passing 'char[4]' to parameter of type 'int'}}
}

int multi_redecl_prototype(int);
int multi_redecl_prototype();

int multi_redecl_prototype(value)
int value;
{
  return value;
}

int multi_redecl_stays_strict(void) {
  return multi_redecl_prototype("bad"); // off-error {{incompatible pointer to integer conversion passing 'char[4]' to parameter of type 'int'}} on-error {{incompatible pointer to integer conversion passing 'char[4]' to parameter of type 'int'}}
}

int written_prototype(int); // off-note {{passing argument to parameter here}} on-note {{passing argument to parameter here}}

int written_prototype_stays_strict(void) {
  return written_prototype("bad"); // off-error {{incompatible pointer to integer conversion passing 'char[4]' to parameter of type 'int'}} on-error {{incompatible pointer to integer conversion passing 'char[4]' to parameter of type 'int'}}
}
