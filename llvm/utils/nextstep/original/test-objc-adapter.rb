#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Source-backed acceptance checks for the output-only Objective-C adapter.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

SOURCE_UNITS = %w[
  Object.m HashTable.m List.m Storage.m StreamTable.m NXStringTable.m
  objc-runtime.m objc-class.m hashtable.m typedstream.m objc-globaltext.m
  objc-globaldata.m objc-utils.m objc-sel.m objc-load.m except.c objc-msg.s
].freeze
LOCAL_HEADERS = %w[
  HashTable.h List.h NXStringTable.h Object.h Storage.h StreamTable.h
  error.h hashtable.h objc-class.h objc-dispatch.h objc-load.h objc-private.h
  objc-runtime.h objc.h typedstream.h typedstreamprivate.h vectors.h
].freeze
SOURCE_INPUTS = (SOURCE_UNITS + LOCAL_HEADERS + ['Makefile']).freeze
PREPARE = File.join(__dir__, 'prepare-objc.rb')
STAMP = '.prepare-objc-fingerprint'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-objc-adapter.rb --source-dir DIR --sdk-header FILE --work-dir DIR'
  parser.on('--source-dir DIR') { |value| options[:source_dir] = value }
  parser.on('--sdk-header FILE') { |value| options[:sdk_header] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
end.parse!

required = %i[source_dir sdk_header work_dir]
abort 'source-dir, sdk-header and work-dir are required' unless
  required.all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?

source_dir = File.realpath(options.fetch(:source_dir))
sdk_header = File.realpath(options.fetch(:sdk_header))
work_dir = File.expand_path(options.fetch(:work_dir))
FileUtils.mkdir_p(work_dir)
failures = []

def source_hashes(source_dir, sdk_header)
  hashes = SOURCE_INPUTS.to_h do |relative|
    [relative, Digest::SHA256.file(File.join(source_dir, relative)).hexdigest]
  end
  hashes['sdk/usr/include/objc/objc-class.h'] = Digest::SHA256.file(sdk_header).hexdigest
  hashes
end

def invoke(source_dir, sdk_header, work_dir, stage_dir)
  Open3.capture3(
    RbConfig.ruby, PREPARE,
    '--source-dir', source_dir,
    '--sdk-header', sdk_header,
    '--work-dir', work_dir,
    '--staging-dir', stage_dir
  )
end

def compile_and_run_runtime_compat_checks(runtime, selector_source, work_dir)
  classref_start = runtime.index('/* The objc-34 class template ends at cache:')
  classref_end = runtime.index('static NXHashTable *_objc_get_classes()', classref_start || 0)
  frozen_start = runtime.index('#define OBJC_FROZEN_SELECTOR_BUCKET_COUNT 821')
  frozen_end = runtime.index('static void _objc_map_selectors()', frozen_start || 0)
  unless classref_start && classref_end && frozen_start && frozen_end
    return [false, 'runtime compatibility helper extraction points changed']
  end
  classref_source = runtime[classref_start...classref_end]
  unless classref_source.sub!(
    'sizeof(Class) != 4 || sizeof(void *) != 4 ||',
    'sizeof(Class) != sizeof(void *) ||'
  )
    return [false, 'could not adapt only the classref target-width guard for host testing']
  end
  frozen_source = runtime[frozen_start...frozen_end]
  unless frozen_source.sub!(
    "sizeof(void *) != 4 || sizeof(unsigned long) != 4 ||\n\t    sizeof(struct objc_frozen_selector_entry) != 8",
    "sizeof(void *) != sizeof(unsigned long) ||\n\t    sizeof(struct objc_frozen_selector_entry) != 2 * sizeof(void *)"
  )
    return [false, 'could not adapt only the selector target-width guard for host testing']
  end
  policy_match = selector_source.match(
    /static BOOL _sel_is_registered_uid\(SEL sel\)\n\{.*?\n\}\n\nBOOL sel_isMapped\(SEL sel\)\n\{.*?\n\}/m
  )
  return [false, 'selector UID membership helper extraction changed'] unless policy_match

  harness = <<'OBJC_RUNTIME_COMPAT_TEST'
#include <setjmp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

typedef uintptr_t SEL;
typedef int BOOL;
typedef struct objc_class *Class;
typedef struct objc_symtab *Symtab;
typedef struct objc_module *Module;
typedef struct hashedSelector *PHASH;
typedef struct optHashedSelector *POHASH;
#define YES 1
#define NO 0
#define CLS_CLASS 1
#define CLS_GETINFO(cls, mask) ((cls)->info & (mask))

struct objc_class {
  uint32_t isa_word, super_word;
  char *name;
  uint32_t version, info, instance_size, ivars, methods, cache;
  uint32_t protocols, tail;
} __attribute__((packed, aligned(4)));
struct objc_symtab { unsigned short cls_def_cnt; void *defs[4]; };
struct objc_module { Symtab symtab; };
struct mach_header { uint32_t unused; };
struct header_info { struct mach_header *mhdr; Module mod_ptr; int mod_count; };
struct section { unsigned long addr, size; };
struct hashedSelector { PHASH next; char *key; SEL uid; };
struct optHashedSelector { POHASH next; char *key_uid; };

struct test_header {
  struct mach_header mach;
  Class *refs; int refs_size;
  void *classes; int classes_size;
  char *cstring; int cstring_size;
  char *class_names; int class_names_size;
  char *nonclass_names; int nonclass_names_size;
};

static struct header_info *header_vector;
static int header_count;
static Class registered_classes[4];
static int registered_class_count;
static int lookup_count, warning_callback_count, fatal_count;
static jmp_buf fatal_jump;
static PHASH *hashList;
static POHASH *opthashList;
static int nHashLists;
static SEL _minSelector = 1, _maxSelector = 0, _sel_min = 0, _sel_max = 0;
static int _sel_has_string_range;

void *getsectdatafromheader(struct mach_header *header, char *segment,
                            char *section, int *size) {
  struct test_header *test = (struct test_header *)header;
  *size = 0;
  if (!strcmp(segment, "__OBJC") && !strcmp(section, "__cls_refs")) {
    *size = test->refs_size; return test->refs;
  }
  if (!strcmp(segment, "__OBJC") && !strcmp(section, "__class")) {
    *size = test->classes_size; return test->classes;
  }
  if (!strcmp(segment, "__TEXT") && !strcmp(section, "__cstring")) {
    *size = test->cstring_size; return test->cstring;
  }
  if (!strcmp(segment, "__OBJC") && !strcmp(section, "__class_names")) {
    *size = test->class_names_size; return test->class_names;
  }
  if (!strcmp(segment, "__OBJC") && !strcmp(section, "__meth_var_names")) {
    *size = test->nonclass_names_size; return test->nonclass_names;
  }
  return NULL;
}

typedef struct objc_class *id_placeholder;
id_placeholder objc_getClassWithoutWarning(char *name) {
  int i;
  lookup_count++;
  for (i = 0; i < registered_class_count; i++)
    if (!strcmp(name, registered_classes[i]->name))
      return registered_classes[i];
  return NULL;
}

void _objc_fatal(char *message) {
  (void)message;
  fatal_count++;
  longjmp(fatal_jump, 1);
}

id_placeholder objc_getClass(char *name) {
  (void)name;
  warning_callback_count++;
  return NULL;
}

OBJC_RUNTIME_COMPAT_TEST
  harness << frozen_source << "\n" << classref_source << "\n" << policy_match[0]
  harness << <<'OBJC_RUNTIME_COMPAT_TEST'

static void check(int condition, const char *message) {
  if (!condition) {
    fprintf(stderr, "runtime adapter C test failed: %s\n", message);
    exit(1);
  }
}

static void init_header(struct test_header *test, struct header_info *info,
                        struct objc_module *module,
                        struct objc_symtab *symtab, Class *refs,
                        int refs_size, void *class_section,
                        int class_section_size) {
  memset(test, 0, sizeof(*test));
  memset(info, 0, sizeof(*info));
  memset(module, 0, sizeof(*module));
  module->symtab = symtab;
  info->mhdr = &test->mach;
  info->mod_ptr = module;
  info->mod_count = 1;
  header_vector = info;
  header_count = 1;
  test->refs = refs;
  test->refs_size = refs_size;
  test->classes = class_section;
  test->classes_size = class_section_size;
}

static int expect_mapping_failure(void) {
  if (setjmp(fatal_jump) == 0) {
    objc_map_class_references();
    return 0;
  }
  return 1;
}

static void test_classrefs(void) {
  struct test_header test;
  struct header_info info;
  struct objc_module module;
  struct objc_symtab symtab;
  struct objc_class clang_class;
  Class legacy;
  Class sdk_class, mixed_clang_class;
  Class refs[1];
  char cstring[] = "LegacyTextClass\0";
  char class_names[] = "ClangClass\0";
  char mixed_names[] = "SDKClass\0ClangMixedClass\0";
  char nonclass_names[] = "SelectorOnlyName\0";
  char unregistered[] = "MissingClass\0";
  char unterminated[] = {'N', 'o', 'T', 'e', 'r', 'm'};
  unsigned char mixed_storage[96] __attribute__((aligned(4)));
  void *guarded_area;
  long page_size;
  int before_lookups;

  memset(&clang_class, 0, sizeof(clang_class));
  memset(&symtab, 0, sizeof(symtab));
  check(sizeof(clang_class) == 48,
        "host compatibility record model is not 48 bytes");
  page_size = sysconf(_SC_PAGESIZE);
  check(page_size > 0, "host page size unavailable");
  guarded_area = mmap(NULL, (size_t)page_size * 2, PROT_READ | PROT_WRITE,
                      MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  check(guarded_area != MAP_FAILED, "could not allocate guarded legacy record");
  check(mprotect((char *)guarded_area + page_size, (size_t)page_size,
                 PROT_NONE) == 0, "could not guard end of legacy record");
  legacy = (Class)((char *)guarded_area + page_size - 36);
  memset(legacy, 0, 36);
  legacy->name = cstring;
  legacy->info = CLS_CLASS;
  clang_class.name = class_names;
  clang_class.info = CLS_CLASS;
  registered_classes[0] = legacy;
  registered_classes[1] = &clang_class;
  registered_class_count = 2;
  test.cstring = cstring; test.cstring_size = sizeof(cstring);
  test.class_names = class_names; test.class_names_size = sizeof(class_names);
  test.nonclass_names = nonclass_names;
  test.nonclass_names_size = sizeof(nonclass_names);

  /* Exact 36-byte terminal objc-34 record; a resolved SDK-style ref stays
     bit-for-bit unchanged and lookup uses the no-warning registry path. */
  refs[0] = legacy;
  symtab.cls_def_cnt = 1; symtab.defs[0] = legacy;
  init_header(&test, &info, &module, &symtab, refs, sizeof(refs),
              legacy, 36);
  test.cstring = cstring; test.cstring_size = sizeof(cstring);
  test.class_names = class_names; test.class_names_size = sizeof(class_names);
  before_lookups = lookup_count;
  objc_map_class_references();
  check(refs[0] == legacy, "pre-resolved legacy class reference changed");
  check(lookup_count == before_lookups + 1,
        "resolved class validation did not use the registry lookup");
  check(warning_callback_count == 0,
        "class reference validation invoked the user class handler");

  /* One byte less than the 36-byte legacy prefix is rejected before lookup. */
  test.classes_size = 35;
  refs[0] = legacy;
  before_lookups = lookup_count;
  check(expect_mapping_failure(), "truncated terminal legacy record accepted");
  check(lookup_count == before_lookups,
        "truncated record was dereferenced through class lookup");

  /* A 48-byte Clang record and a class-name string in __OBJC are mapped. */
  symtab.cls_def_cnt = 1; symtab.defs[0] = &clang_class;
  init_header(&test, &info, &module, &symtab, refs, sizeof(refs),
              &clang_class, 48);
  test.class_names = class_names; test.class_names_size = sizeof(class_names);
  refs[0] = (Class)class_names;
  objc_map_class_references();
  check(refs[0] == &clang_class,
        "__OBJC,__class_names reference did not resolve to the 48-byte class");

  /* The alternate accepted pool is __TEXT,__cstring. */
  symtab.cls_def_cnt = 1; symtab.defs[0] = legacy;
  init_header(&test, &info, &module, &symtab, refs, sizeof(refs),
              legacy, 36);
  test.cstring = cstring; test.cstring_size = sizeof(cstring);
  refs[0] = (Class)cstring;
  objc_map_class_references();
  check(refs[0] == legacy, "__TEXT,__cstring class reference did not resolve");

  /* SDK class records include a protocols field after the historical prefix. */
  sdk_class = (Class)mixed_storage;
  memset(mixed_storage, 0, sizeof(mixed_storage));
  sdk_class->name = mixed_names;
  sdk_class->info = CLS_CLASS;
  registered_classes[0] = sdk_class;
  registered_class_count = 1;
  symtab.cls_def_cnt = 1; symtab.defs[0] = sdk_class;
  refs[0] = sdk_class;
  init_header(&test, &info, &module, &symtab, refs, sizeof(refs),
              mixed_storage, 40);
  test.class_names = mixed_names; test.class_names_size = sizeof(mixed_names);
  objc_map_class_references();
  check(refs[0] == sdk_class,
        "pre-resolved 40-byte SDK class reference was changed or rejected");

  /* Different section spacing models a 40-byte SDK record followed by a
     48-byte Clang record; exact module definitions supply each record start. */
  sdk_class = (Class)mixed_storage;
  mixed_clang_class = (Class)(mixed_storage + 40);
  memset(mixed_storage, 0, sizeof(mixed_storage));
  sdk_class->name = mixed_names;
  sdk_class->info = CLS_CLASS;
  mixed_clang_class->name = mixed_names + 9;
  mixed_clang_class->info = CLS_CLASS;
  registered_classes[0] = sdk_class;
  registered_classes[1] = mixed_clang_class;
  registered_class_count = 2;
  symtab.cls_def_cnt = 2;
  symtab.defs[0] = sdk_class;
  symtab.defs[1] = mixed_clang_class;
  refs[0] = mixed_clang_class;
  init_header(&test, &info, &module, &symtab, refs, sizeof(refs),
              mixed_storage, 88);
  test.class_names = mixed_names; test.class_names_size = sizeof(mixed_names);
  objc_map_class_references();
  check(refs[0] == mixed_clang_class,
        "pre-resolved heterogeneous class record was changed or rejected");

  /* Interior, unterminated, and selector-pool-only pointers fail closed. */
  registered_classes[0] = legacy;
  registered_class_count = 1;
  symtab.cls_def_cnt = 1;
  symtab.defs[0] = legacy;
  init_header(&test, &info, &module, &symtab, refs, sizeof(refs), legacy, 36);
  test.cstring = cstring; test.cstring_size = sizeof(cstring);
  test.class_names = class_names; test.class_names_size = sizeof(class_names);
  refs[0] = (Class)(cstring + 1);
  check(expect_mapping_failure(), "interior class-name pointer accepted");
  refs[0] = (Class)unterminated;
  test.cstring = unterminated; test.cstring_size = sizeof(unterminated);
  check(expect_mapping_failure(), "unterminated class-name pointer accepted");
  refs[0] = (Class)nonclass_names;
  test.cstring = NULL; test.cstring_size = 0;
  test.class_names = NULL; test.class_names_size = 0;
  check(expect_mapping_failure(), "selector-only pool pointer accepted as class name");
  refs[0] = (Class)unregistered;
  test.cstring = unregistered; test.cstring_size = sizeof(unregistered);
  before_lookups = lookup_count;
  check(expect_mapping_failure(), "unregistered but well-formed class name accepted");
  check(lookup_count == before_lookups + 1,
        "well-formed missing class did not use the no-warning registry lookup");
  check(warning_callback_count == 0,
        "invalid class references invoked the user class handler");
  munmap(guarded_area, (size_t)page_size * 2);
}

static void test_frozen_selectors(void) {
  size_t bucket_bytes = 821 * sizeof(void *);
  size_t node_size = sizeof(struct objc_frozen_selector_entry);
  size_t table_size = bucket_bytes + node_size;
  void **buckets = (void **)calloc(1, table_size);
  struct objc_frozen_selector_entry *nodes;
  struct section setup_section, pool_section;
  char pool[] = "known\0not-a-key\0";
  SEL first_key, nonkey;
  const char *failure;
  int node_count;
  POHASH optimized[1];
  char *known_key;

  check(buckets != NULL, "selector table allocation failed");
  nodes = (struct objc_frozen_selector_entry *)((char *)buckets + bucket_bytes);
  nodes[0].next = NULL;
  nodes[0].key_uid = pool;
  buckets[0] = nodes;
  setup_section.addr = (unsigned long)buckets;
  setup_section.size = table_size;
  pool_section.addr = (unsigned long)pool;
  pool_section.size = sizeof(pool);
  first_key = 0; nonkey = 0; failure = NULL; node_count = 0;
  check(objc_validate_frozen_selector_setup(buckets, table_size,
          &setup_section, &pool_section, &node_count, &first_key,
          &nonkey, &failure), "valid frozen selector table was rejected");
  check(node_count == 1 && first_key == (SEL)(uintptr_t)pool &&
        nonkey == (SEL)(uintptr_t)(pool + 6),
        "validated key/non-key selector addresses differ");

  memset(optimized, 0, sizeof(optimized));
  known_key = pool;
  optimized[0] = (POHASH)malloc(sizeof(*optimized[0]));
  check(optimized[0] != NULL, "selector membership node allocation failed");
  optimized[0]->next = NULL;
  optimized[0]->key_uid = known_key;
  opthashList = optimized;
  hashList = NULL;
  nHashLists = 1;
  _minSelector = 1; _maxSelector = 0;
  _sel_min = 0; _sel_max = 0; _sel_has_string_range = 0;
  check(sel_isMapped(first_key), "validated frozen key is not recognized");
  check(!sel_isMapped(nonkey), "non-key pool string was recognized as a selector");
  free(optimized[0]);

  nodes[0].key_uid = pool + 1;
  check(!objc_validate_frozen_selector_setup(buckets, table_size,
          &setup_section, &pool_section, &node_count, &first_key,
          &nonkey, &failure), "interior frozen selector key was accepted");
  nodes[0].key_uid = pool;
  buckets[0] = (void *)(uintptr_t)1;
  check(!objc_validate_frozen_selector_setup(buckets, table_size,
          &setup_section, &pool_section, &node_count, &first_key,
          &nonkey, &failure), "out-of-range frozen bucket pointer was accepted");
  buckets[0] = nodes;
  {
    char unterminated[] = {'x'};
    nodes[0].key_uid = unterminated;
    pool_section.addr = (unsigned long)unterminated;
    pool_section.size = sizeof(unterminated);
    check(!objc_validate_frozen_selector_setup(buckets, table_size,
            &setup_section, &pool_section, &node_count, &first_key,
            &nonkey, &failure), "unterminated frozen selector key was accepted");
  }
  free(buckets);
}

int main(void) {
  test_classrefs();
  test_frozen_selectors();
  puts("Objective-C runtime compatibility C tests passed.");
  return 0;
}
OBJC_RUNTIME_COMPAT_TEST

  source_path = File.join(work_dir, 'objc-runtime-compat-test.c')
  executable = File.join(work_dir, 'objc-runtime-compat-test')
  File.write(source_path, harness)
  compiler = ENV.fetch('NEXT_HOST_CC', 'cc')
  stdout, stderr, status = Open3.capture3(
    compiler, '-std=gnu11', '-w', source_path, '-o', executable
  )
  return [false, "host C harness compilation failed: #{stderr}\n#{stdout}"] unless status.success?
  stdout, stderr, status = Open3.capture3(executable)
  return [false, "runtime compatibility C checks failed: #{stderr}\n#{stdout}"] unless status.success?
  [true, stdout.strip]
end

before_hashes = source_hashes(source_dir, sdk_header)
stage_dir = File.join(work_dir, 'objc-34-compat')
stdout, stderr, status = invoke(source_dir, sdk_header, work_dir, stage_dir)
unless status.success?
  failures << "adapter staging failed (status #{status.exitstatus}): #{stderr}\n#{stdout}"
else
  receipt_path = File.join(stage_dir, 'inputs.json')
  if !File.file?(receipt_path)
    failures << 'adapter did not write inputs.json'
  else
    receipt = JSON.parse(File.read(receipt_path))
    expected_units = SOURCE_UNITS.map do |name|
      language = if name.end_with?('.m')
        'OBJC'
      elsif name.end_with?('.c')
        'C'
      else
        'ASM'
      end
      { 'name' => name, 'language' => language }
    end
    failures << 'receipt unit order/membership differs from objc-34/Makefile' unless
      receipt['units'] == expected_units
    failures << 'receipt input hashes differ from the original source and SDK' unless
      receipt['inputs'] == before_hashes.sort.to_h
    expected_objc_transforms = {
      'objc-sel.m: preserve exact frozen selector membership without a range' => 1,
      'objc-sel.m: initialize with or without a selector string range' => 1,
      'objc-runtime.m: validate frozen selector metadata and retain legacy path' => 1,
      'objc-runtime.m: validate and map old class references' => 1,
      'objc-runtime.m: class-reference mapping before selector initialization' => 2
    }
    expected_objc_transforms.each do |name, count|
      unless receipt.fetch('transform_counts', {})[name] == count
        failures << "adapter receipt lacks the expected transform count: #{name}"
      end
    end

    expected_entries = (SOURCE_INPUTS.reject { |name| name == 'Makefile' } +
                        %w[inputs.json .prepare-objc-fingerprint]).sort
    unless Dir.children(stage_dir).sort == expected_entries
      failures << "unexpected staged entries: #{(Dir.children(stage_dir).sort - expected_entries).join(', ')}"
    end

    staged = lambda { |name| File.read(File.join(stage_dir, name)) }
    unless staged.call('StreamTable.m').include?('value: &pickValue') &&
           staged.call('StreamTable.m').include?('pick = (Pickle *)pickValue;') &&
           !staged.call('StreamTable.m').include?('&((void *) pick)')
      failures << 'StreamTable cast-lvalue adaptation is missing or changed'
    end
    unless staged.call('objc-sel.m').include?('_maxSelector = (SEL)((unsigned int)_maxSelector + 1);') &&
           !staged.call('objc-sel.m').include?('++(unsigned int)_maxSelector')
      failures << 'selector increment adaptation is missing or changed'
    end
    unless staged.call('objc-runtime.m').include?('move.w %0,-(%%sp)') &&
           !staged.call('objc-runtime.m').include?('movew %0,sp@-')
      failures << 'inline assembly dialect adaptation is missing or changed'
    end
    unless staged.call('Object.h').match?(/@public\s+Class isa;/)
      failures << 'Object.isa visibility adaptation is missing'
    end
    expected_method_declaration =
      'method_getArgumentInfo(Method m, int arg, const char **type, int *offset);'
    unless staged.call('objc-class.h').include?(expected_method_declaration)
      failures << 'method_getArgumentInfo declaration does not match the SDK and implementation'
    end
    unless staged.call('typedstreamprivate.h').match?(/static _CodingStream \*_NXOpenEncodingStream/)
      failures << 'typedstream private declarations still conflict with file-local definitions'
    end
    %w[InternalWriteObject InternalReadObject NXWriteClass NXReadClass].each do |name|
      unless staged.call('typedstreamprivate.h').match?(/\bstatic\b[^;\n]*\b#{Regexp.escape(name)}\s*\(/)
        failures << "typedstream private declaration remains externally linked: #{name}"
      end
    end

    dispatch = staged.call('objc-msg.s')
    unless dispatch.include?('lea 8(%sp),%a0') &&
           dispatch.include?('lea 12(%sp),%a0') &&
           dispatch.include?('move.l %a0,-(%sp)') &&
           dispatch.include?('_objc_msgSendSuper:') &&
           !dispatch.match?(/\b(?:movl|movel|beqs|bnes|bras|bcss)\b|[ad][0-7]@|sp@/)
      failures << 'dispatch assembly was not translated through the exact supported dialect forms'
    end

    runtime = staged.call('objc-runtime.m')
    selector_adapter = staged.call('objc-sel.m')
    unless selector_adapter.include?('static int _sel_has_string_range = 1;') &&
           selector_adapter.include?('void _sel_initWithoutStringRange(void *frozenHashTable)') &&
           selector_adapter.include?('_sel_has_string_range = 0;') &&
           selector_adapter.include?('return _sel_is_registered_uid(sel);')
      failures << 'selector adapter does not switch from range checks to frozen-key membership'
    end
    unless runtime.match?(/if \(strsect\)\s*\{\s*_sel_init\(/m) &&
           runtime.match?(/objc_validate_frozen_selector_setup\(/) &&
           runtime.match?(/_sel_initWithoutStringRange\(opthashtable\)/)
      failures << 'runtime selector setup does not retain the legacy path and validate its fallback'
    end
    unless runtime.include?('frozen selector metadata rejected: %s') &&
           runtime.include?('non-selector __meth_var_names string was accepted')
      failures << 'runtime selector fallback lacks explicit malformed-metadata diagnostics or negative check'
    end
    if runtime.include?('OBJC_INIT_MARK') || runtime.include?('objc_class_debug_')
      failures << 'diagnostic-only runtime markers leaked into the maintained adapter'
    end
    classref_start = runtime.index('/* The objc-34 class template ends at cache:')
    classref_end = runtime.index('static NXHashTable *_objc_get_classes()', classref_start || 0)
    classref_helpers = classref_start && classref_end ?
      runtime[classref_start...classref_end] : nil
    unless classref_helpers &&
           classref_helpers.include?('#define OBJC_CLASSREF_LEGACY_PREFIX_SIZE 36UL') &&
           classref_helpers.include?('end - address < OBJC_CLASSREF_LEGACY_PREFIX_SIZE') &&
           !classref_helpers.include?('end - address < sizeof(struct objc_class)')
      failures << 'class-reference validator does not bound the 36-byte objc-34 class prefix'
    end
    unless classref_helpers &&
           classref_helpers.include?('class_object = (Class)symtab->defs[index]') &&
           classref_helpers.include?('(unsigned long)class_object != address') &&
           !classref_helpers.include?('% sizeof(struct objc_class)')
      failures << 'class-reference validation assumes a uniform class-record stride'
    end
    unless classref_helpers &&
           classref_helpers.include?("if (status == 1)\n\t\t\t\tcontinue;") &&
           classref_helpers.scan('references[index] = resolved_class;').length == 1
      failures << 'pre-resolved class references are not preserved before slot updates'
    end
    unless classref_helpers &&
           classref_helpers.scan('objc_getClassWithoutWarning(').length == 2 &&
           !classref_helpers.include?('objc_getClass(')
      failures << 'class-reference validation may invoke the user class-handler callback'
    end
    unless classref_helpers &&
           classref_helpers.include?('"__TEXT", "__OBJC"') &&
           classref_helpers.include?('"__cstring", "__class_names"') &&
           !classref_helpers.include?('"__meth_var_names"')
      failures << 'class-reference names are not restricted to actual class-name pools'
    end
    classref_sites = runtime.enum_for(:scan, /objc_map_class_references\(\);/).map do
      Regexp.last_match.begin(0)
    end
    selector_sites = runtime.enum_for(:scan, /_objc_map_selectors\(\);/).map do
      Regexp.last_match.begin(0)
    end
    unless classref_sites.length == 2 && selector_sites.length == 2 &&
           classref_sites.zip(selector_sites).all? { |classref, selector| classref < selector }
      failures << 'class references are not mapped after registry setup and before selectors'
    end


    # Compile the staged C helpers themselves with host Mach/runtime stubs.
    # The harness adapts only target-width assertions so it can run on this
    # 64-bit host; the full guest fixture remains the pinned 32-bit ABI gate.
    harness_ok, harness_result = compile_and_run_runtime_compat_checks(
      runtime, selector_adapter, work_dir
    )
    failures << harness_result unless harness_ok
  end
end

Dir.mktmpdir('objc-mutation-', File.dirname(work_dir)) do |mutation_root|
  mutation_source = File.join(mutation_root, 'objc-34')
  FileUtils.mkdir_p(mutation_source)
  SOURCE_INPUTS.each do |relative|
    FileUtils.copy_file(File.join(source_dir, relative), File.join(mutation_source, relative))
  end
  assembly_path = File.join(mutation_source, 'objc-msg.s')
  assembly = File.read(assembly_path)
  unless assembly.sub!(/\bmovl\s+sp@\(self\),d0/, 'unsupportedop sp@(self),d0')
    failures << 'could not construct the unknown-assembly mutation fixture'
  else
    File.write(assembly_path, assembly)
    mutation_stage = File.join(work_dir, 'mutation-stage')
    _stdout, mutation_stderr, mutation_status =
      invoke(mutation_source, sdk_header, work_dir, mutation_stage)
    unless !mutation_status.success? && mutation_stderr.include?('unsupported assembler instruction') &&
           !File.exist?(mutation_stage)
      failures << "unknown assembly syntax was not rejected before staging: #{mutation_stderr}"
    end
  end
end

after_hashes = source_hashes(source_dir, sdk_header)
failures << 'adapter changed the archived source or SDK header' unless before_hashes == after_hashes

unless failures.empty?
  warn "#{failures.length} Objective-C adapter check(s) failed:"
  failures.each { |failure| warn "  #{failure}" }
  exit 1
end

puts 'Original Objective-C adapter inputs, guarded transforms, runtime compatibility C checks, and read-only inputs passed.'
