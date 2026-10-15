// RUN: %clang_cc1 -std=gnu11 -fgnu-incomplete-extern-arrays -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-incomplete-extern-arrays -fsyntax-only -verify=enabled %s
// RUN: %clang_cc1 -x objective-c -std=gnu11 -fgnu-incomplete-extern-arrays -fsyntax-only -verify=enabled %s

// enabled-no-diagnostics

struct u_char;

// This is the exact source shape from the unchanged NeXT firmware. The
// declaration remains unused and has no invented bound or record layout.
extern struct u_char etherbcastaddr[];

// Redeclarations before and after completion preserve the record type and the
// incomplete bound. Once completed, element operations are valid.
extern struct u_char later_items[];
extern struct u_char later_items[];
extern struct u_char first_comma_items[], second_comma_items[];

void declare_block_scope_array(void) {
  extern struct u_char block_items[];
}

struct u_char {
  unsigned char bytes[6];
};

extern struct u_char later_items[];

int read_completed_element(void) { return later_items[0].bytes[0]; }

typedef char completed_record_identity[
    sizeof(later_items[0]) == sizeof(struct u_char) ? 1 : -1];
