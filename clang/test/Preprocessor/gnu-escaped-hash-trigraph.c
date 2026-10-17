// RUN: %clang_cc1 -std=gnu89 -ftrigraphs -fgnu-escaped-hash -verify -E -P %s | FileCheck %s

// expected-warning@+1 {{trigraph converted to '#' character}}
#define HASH_BEFORE_SPLICED_HASH(x) \??=\
#x

HASH_BEFORE_SPLICED_HASH(word)

// CHECK: {{^ *#"word" *$}}
