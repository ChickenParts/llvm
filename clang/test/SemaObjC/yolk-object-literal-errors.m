// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -fsyntax-only -verify %s

__attribute__((objc_root_class))
@interface YolkRoot { Class isa; }
@end

void missing_array_class(id value) {
  (void)@[value]; // expected-error {{definition of class YolkArray must be available to use Objective-C array literals}}
}

void missing_dictionary_class(id key, id value) {
  (void)@{key : value}; // expected-error {{definition of class YolkDictionary must be available to use Objective-C dictionary literals}}
}

void missing_number_class(void) {
  (void)@42; // expected-error {{definition of class YolkNumber must be available to use Objective-C numeric literals}}
}

@interface YolkArray : YolkRoot
@end

@interface YolkDictionary : YolkRoot
@end

@interface YolkNumber : YolkRoot
@end

void missing_array_method(id value) {
  (void)@[value]; // expected-error {{declaration of 'arrayWithObjects:count:' is missing in YolkArray class}}
}

void missing_dictionary_method(id key, id value) {
  (void)@{key : value}; // expected-error {{declaration of 'dictionaryWithObjects:forKeys:count:' is missing in YolkDictionary class}}
}

void missing_number_method(void) {
  (void)@42; // expected-error {{declaration of 'numberWithInt:' is missing in YolkNumber class}}
}
