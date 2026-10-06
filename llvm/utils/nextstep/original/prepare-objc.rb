#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the exact objc-34 Makefile inputs with guarded output-only adaptations.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'
require 'tempfile'

OUTPUT_ROOT = '/mnt/build/llvm'
STAMP = '.prepare-objc-fingerprint'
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
OUTPUT_FILES = (SOURCE_UNITS + LOCAL_HEADERS).freeze
EXPECTED_EQUATES = %w[
  isa super_class name version info instance_size ivars methods cache SZcache
  mask occupied buckets method_name method_types method_imp receiver class
  returnAddress self selector caller
].freeze
EXPECTED_MNEMONICS = {
  'movl' => 66, 'movel' => 3, 'moveml' => 1, 'moveq' => 1,
  'andl' => 4, 'asll' => 6, 'addl' => 6, 'addql' => 7, 'addw' => 2,
  'cmpl' => 6, 'beqs' => 9, 'bnes' => 2, 'bcss' => 2, 'bras' => 8,
  'jmp' => 6, 'jsr' => 4, 'pea' => 2, 'rts' => 1
}.freeze
EXPECTED_GLOBALS = %w[
  __cache_create __class_lookupMethodAndLoadCache
  _objc_msgSend _objc_msgSendSuper
].freeze

def inside?(path, parent)
  path == parent || path.start_with?(parent + File::SEPARATOR)
end

def reject_symlink_components(path, label)
  current = File::SEPARATOR
  File.expand_path(path).split(File::SEPARATOR).reject(&:empty?).each do |part|
    current = File.join(current, part)
    next unless File.exist?(current) || File.symlink?(current)
    abort "#{label} path contains symlink: #{current}" if File.lstat(current).symlink?
  end
end

def check_stage_entries(path)
  return unless File.exist?(path) || File.symlink?(path)
  abort "staging directory is a symlink: #{path}" if File.lstat(path).symlink?
  abort "staging path is not a directory: #{path}" unless File.directory?(path)
  expected = (OUTPUT_FILES + ['inputs.json', STAMP]).sort
  actual = Dir.children(path).sort
  extras = actual - expected
  abort "unexpected staging entries: #{extras.join(', ')}" unless extras.empty?
  actual.each do |name|
    entry = File.join(path, name)
    stat = File.lstat(entry)
    abort "staging entry is a symlink: #{entry}" if stat.symlink?
    abort "staging entry is not a regular file: #{entry}" unless stat.file?
    abort "staging entry has multiple links: #{entry}" unless stat.nlink == 1
  end
end

def write_stage_file(path, content)
  return if File.file?(path) && File.binread(path) == content && File.stat(path).nlink == 1
  temporary = Tempfile.new([".#{File.basename(path)}.", '.tmp'], File.dirname(path))
  begin
    temporary.binmode
    temporary.write(content)
    temporary.flush
    temporary.close
    File.chmod(0o644, temporary.path)
    File.rename(temporary.path, path)
  ensure
    temporary.close!
  end
end

class IntegerExpression
  def initialize(source, symbols)
    @tokens = source.scan(/[A-Za-z_][A-Za-z_0-9]*|[0-9]+|[+*()]/)
    abort "unsupported assembler expression: #{source.inspect}" unless
      @tokens.join == source.gsub(/\s+/, '')
    @index = 0
    @symbols = symbols
  end

  def evaluate
    value = sum
    abort 'trailing tokens in assembler expression' unless @index == @tokens.length
    value
  end

  private

  def peek
    @tokens[@index]
  end

  def take
    value = peek
    @index += 1
    value
  end

  def sum
    value = product
    while peek == '+'
      take
      value += product
    end
    value
  end

  def product
    value = atom
    while peek == '*'
      take
      value *= atom
    end
    value
  end

  def atom
    token = take
    abort 'incomplete assembler expression' unless token
    if token == '('
      value = sum
      abort 'unclosed assembler expression' unless take == ')'
      value
    elsif token.match?(/\A[0-9]+\z/)
      Integer(token, 10)
    elsif token.match?(/\A[A-Za-z_]/)
      @symbols.fetch(token) { abort "unknown or forward assembler constant: #{token}" }
    else
      abort "invalid assembler expression token: #{token}"
    end
  end
end

def register_name(token)
  return '%sp' if token == 'sp'
  return "%#{token}" if token.match?(/\A[ad][0-7]\z/)
  abort "unsupported 68k register: #{token}"
end

def renamed_label(token)
  token.match?(/\AL[12]\.[1-9]\z/) ? token.sub('.', '_') : token
end

def translate_operand(operand, equates, labels)
  value = operand.strip
  if value.start_with?('#')
    return "##{IntegerExpression.new(value.delete_prefix('#'), equates).evaluate}"
  end
  return register_name(value) if value.match?(/\A(?:d[0-7]|a[0-7]|sp)\z/)
  if (match = value.match(/\A(d[0-7]|a[0-7]|sp)@\+\z/))
    return "(#{register_name(match[1])})+"
  end
  if (match = value.match(/\A(d[0-7]|a[0-7]|sp)@-\z/))
    return "-(#{register_name(match[1])})"
  end
  if (match = value.match(/\A(a[0-7]|sp)@\(([^()]*)\)\z/))
    offset = IntegerExpression.new(match[2], equates).evaluate
    return "#{offset}(#{register_name(match[1])})"
  end
  if (match = value.match(/\A(a[0-7]|sp)@\z/))
    return "(#{register_name(match[1])})"
  end
  if value.include?('/')
    return value.split('/').map do |part|
      endpoints = part.split('-', -1)
      abort "unsupported register list: #{value}" unless endpoints.length.between?(1, 2)
      endpoints.map { |endpoint| register_name(endpoint) }.join('-')
    end.join('/')
  end
  if value.match?(/\AL[12]\.[1-9]\z/)
    abort "unknown local branch target: #{value}" unless labels.include?(value)
    return renamed_label(value)
  end
  if value.match?(/\A[A-Za-z_][A-Za-z_0-9]*\z/)
    return value if EXPECTED_GLOBALS.include?(value)
    abort "unknown assembler symbol: #{value}" unless labels.include?(value)
    return renamed_label(value)
  end
  abort "unsupported Motorola 68k operand: #{operand.inspect}"
end

def translate_dispatch_assembly(source)
  raw_equates = {}
  duplicate_equates = []
  labels = []
  globals = []
  instructions = []
  source.lines.each_with_index do |line, index|
    code = line.split('|', 2).first.to_s.strip
    next if code.empty?
    if (match = code.match(/\A([A-Za-z_][A-Za-z_0-9.]*)\s*:\s*(.*)\z/))
      label = match[1]
      abort "duplicate assembler label at line #{index + 1}: #{label}" if labels.include?(label)
      labels << label
      code = match[2].strip
      if code.empty?
        instructions << [:label, label, index + 1]
        next
      end
      instructions << [:label, label, index + 1]
    end
    if (match = code.match(/\A([A-Za-z_][A-Za-z_0-9]*)\s*=\s*(.+)\z/))
      name = match[1]
      expression = match[2].strip
      if raw_equates.key?(name)
        duplicate_equates << [name, expression, index + 1]
      else
        raw_equates[name] = expression
      end
      next
    end
    if code.start_with?('.')
      match = code.match(/\A\.globl\s+([A-Za-z_][A-Za-z_0-9]*)\z/)
      abort "unsupported assembler directive at line #{index + 1}: #{code}" unless match
      globals << match[1]
      next
    end
    match = code.match(/\A([A-Za-z]+)\s*(.*)\z/)
    abort "unrecognized assembler syntax at line #{index + 1}: #{code}" unless match
    instructions << [match[1].downcase, match[2].strip, index + 1]
  end

  unless raw_equates.keys.sort == EXPECTED_EQUATES.sort
    abort "unexpected assembler constants: #{raw_equates.keys.sort}"
  end
  abort "unexpected assembler globals: #{globals.sort}" unless globals.sort == EXPECTED_GLOBALS.sort
  expected_labels = (1..9).map { |number| "L1.#{number}" } +
    (1..8).map { |number| "L2.#{number}" } + EXPECTED_GLOBALS.grep(/^_objc_/)
  abort "unexpected assembler labels: #{labels.sort}" unless labels.sort == expected_labels.sort
  equates = {}
  raw_equates.each do |name, expression|
    equates[name] = IntegerExpression.new(expression, equates).evaluate
  end
  duplicate_equates.each do |name, expression, line_number|
    duplicate_value = IntegerExpression.new(expression, equates).evaluate
    abort "conflicting duplicate assembler constant at line #{line_number}: #{name}" unless
      duplicate_value == equates.fetch(name)
  end
  unless equates.values_at('self', 'selector', 'caller') == [4, 8, 4]
    abort 'objc_msgSend stack offsets changed'
  end
  unless equates.values_at('cache', 'buckets', 'method_imp') == [32, 8, 8]
    abort 'objc class/cache offsets changed'
  end

  counts = Hash.new(0)
  translated = equates.map { |name, value| ".set #{name}, #{value}" }
  translated.concat(globals.map { |name| ".globl #{name}" })
  instructions.each do |mnemonic, operand_text, line_number|
    if mnemonic == :label
      translated << "#{renamed_label(operand_text)}:"
      next
    end
    counts[mnemonic] += 1
    unless EXPECTED_MNEMONICS.key?(mnemonic)
      abort "unsupported assembler instruction at line #{line_number}: #{mnemonic}"
    end
    operands = operand_text.empty? ? [] : operand_text.split(',', -1).map(&:strip)
    output = case mnemonic
    when 'movl', 'movel', 'moveml', 'moveq', 'andl', 'asll'
      abort "#{mnemonic} expects two operands at line #{line_number}" unless operands.length == 2
      opcode = { 'movl' => 'move.l', 'movel' => 'move.l', 'moveml' => 'movem.l',
        'andl' => 'and.l', 'asll' => 'lsl.l' }.fetch(mnemonic, mnemonic)
      translated_operands = operands.map do |operand|
        translate_operand(operand, equates, labels)
      end
      "#{opcode} #{translated_operands.join(',')}"
    when 'addl'
      abort "addl expects two operands at line #{line_number}" unless operands.length == 2
      source_operand, destination_operand = operands
      opcode = destination_operand.match?(/\A(?:a[0-7]|sp)\z/) ? 'adda.l' : 'add.l'
      source = translate_operand(source_operand, equates, labels)
      destination = translate_operand(destination_operand, equates, labels)
      "#{opcode} #{source},#{destination}"
    when 'addql'
      abort "addql operand shape changed at line #{line_number}" unless
        operands.length == 2 && operands[0].start_with?('#') &&
        operands[1].match?(/\A(?:d[0-7]|a[0-7]|sp)\z/)
      amount = IntegerExpression.new(operands[0].delete_prefix('#'), equates).evaluate
      destination = operands[1]
      if destination == 'sp'
        "lea #{amount}(%sp),%sp"
      elsif destination.match?(/\Aa[0-7]\z/)
        "adda.l ##{amount},#{register_name(destination)}"
      else
        "add.l ##{amount},#{register_name(destination)}"
      end
    when 'addw'
      unless operands == ['#3*4', 'sp']
        abort "only the historical 3*4 stack adjustment is supported at line #{line_number}"
      end
      'lea 12(%sp),%sp'
    when 'cmpl'
      abort "cmpl expects two operands at line #{line_number}" unless operands.length == 2
      if operands[1].match?(/\Aa[0-7]\z/)
        unless operands == ['d1', 'a1']
          abort 'address-register compare lowering only supports the historical d1/a1 pair'
        end
        # In both collision loops, the selector-derived d0 value has already
        # been consumed; either successor reloads d0 before it is read again.
        ['move.l %a1,%d0', 'cmp.l %d1,%d0']
      else
        source = translate_operand(operands[0], equates, labels)
        destination = translate_operand(operands[1], equates, labels)
        "cmp.l #{source},#{destination}"
      end
    when 'beqs', 'bnes', 'bcss', 'bras'
      abort "#{mnemonic} expects one branch target at line #{line_number}" unless operands.length == 1
      opcode = { 'beqs' => 'beq', 'bnes' => 'bne', 'bcss' => 'bcs', 'bras' => 'bra' }.fetch(mnemonic)
      "#{opcode} #{translate_operand(operands.first, equates, labels)}"
    when 'jmp', 'jsr'
      abort "#{mnemonic} expects one operand at line #{line_number}" unless operands.length == 1
      "#{mnemonic} #{translate_operand(operands.first, equates, labels)}"
    when 'pea'
      abort "pea only accepts a stack-relative address at line #{line_number}" unless
        operands.length == 1 && (match = operands.first.match(/\Asp@\(([^()]*)\)\z/))
      offset = IntegerExpression.new(match[1], equates).evaluate
      ["lea #{offset}(%sp),%a0", 'move.l %a0,-(%sp)']
    when 'rts'
      abort "rts takes no operands at line #{line_number}" unless operands.empty?
      'rts'
    else
      abort "unsupported assembler instruction at line #{line_number}: #{mnemonic}"
    end
    translated.concat(Array(output))
  end
  unless counts.sort.to_h == EXPECTED_MNEMONICS.sort.to_h
    abort "unexpected assembler instruction counts: #{counts.sort.to_h}"
  end
  [translated.join("\n") + "\n", counts.sort.to_h]
end

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: prepare-objc.rb --source-dir DIR --sdk-header FILE ' \
    '--work-dir DIR --staging-dir DIR'
  parser.on('--source-dir DIR') { |value| options[:source_dir] = value }
  parser.on('--sdk-header FILE') { |value| options[:sdk_header] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
  parser.on('--staging-dir DIR') { |value| options[:staging_dir] = value }
end.parse!
required = %i[source_dir sdk_header work_dir staging_dir]
unless required.all? { |key| options.key?(key) }
  abort 'source-dir, sdk-header, work-dir and staging-dir are required'
end
unless required.all? { |key| Pathname.new(options.fetch(key)).absolute? }
  abort 'all input and output paths must be absolute'
end
abort 'unexpected arguments' unless ARGV.empty?

source_arg = File.expand_path(options.fetch(:source_dir))
sdk_header_arg = File.expand_path(options.fetch(:sdk_header))
work_arg = File.expand_path(options.fetch(:work_dir))
staging_arg = File.expand_path(options.fetch(:staging_dir))
reject_symlink_components(source_arg, 'source')
reject_symlink_components(sdk_header_arg, 'SDK header')
reject_symlink_components(work_arg, 'work directory')
reject_symlink_components(File.dirname(staging_arg), 'staging parent')
abort "missing source directory: #{source_arg}" unless File.directory?(source_arg)
abort "missing SDK Objective-C header: #{sdk_header_arg}" unless File.file?(sdk_header_arg)
abort "missing work directory: #{work_arg}" unless File.directory?(work_arg)
unless File.directory?(File.dirname(staging_arg))
  abort "missing staging parent: #{File.dirname(staging_arg)}"
end

source_dir = File.realpath(source_arg)
sdk_header = File.realpath(sdk_header_arg)
work_dir = File.realpath(work_arg)
staging_dir = File.join(File.realpath(File.dirname(staging_arg)), File.basename(staging_arg))
sdk_sysroot = File.dirname(File.dirname(File.dirname(File.dirname(sdk_header))))
expected_sdk_header = File.join(sdk_sysroot, 'usr', 'include', 'objc', 'objc-class.h')
abort "SDK header must be usr/include/objc/objc-class.h within a sysroot: #{sdk_header}" unless
  sdk_header == expected_sdk_header
output_root = File.realpath(OUTPUT_ROOT)
abort "work directory must be below #{output_root}" unless inside?(work_dir, output_root)
abort 'work directory must not be the output root' if work_dir == output_root
if inside?(work_dir, source_dir) || inside?(source_dir, work_dir)
  abort 'work directory overlaps original source'
end
if inside?(work_dir, sdk_sysroot) || inside?(sdk_sysroot, work_dir)
  abort 'work directory overlaps SDK sysroot'
end
unless inside?(staging_dir, work_dir) && staging_dir != work_dir
  abort 'staging directory must be below the work directory'
end
if inside?(staging_dir, source_dir) || inside?(source_dir, staging_dir)
  abort 'staging directory overlaps original source'
end
if inside?(staging_dir, sdk_sysroot) || inside?(sdk_sysroot, staging_dir)
  abort 'staging directory overlaps SDK sysroot'
end
check_stage_entries(staging_dir)

source_files = {}
SOURCE_INPUTS.each do |relative|
  path = File.join(source_dir, relative)
  reject_symlink_components(path, 'source input')
  abort "missing source input: #{path}" unless File.file?(path)
  abort "source input is not a regular file: #{path}" unless File.lstat(path).file?
  source_files[relative] = File.binread(path)
end
sdk_bytes = File.binread(sdk_header)
adapter_bytes = File.binread(File.realpath(__FILE__))

makefile_lines = source_files.fetch('Makefile').lines
variables = {}
index = 0
while index < makefile_lines.length
  line = makefile_lines[index].chomp
  if (match = line.match(/\A(MRTIME|MNEWLIB|MFUNC|CFILES|SFILES)\s*=\s*(.*)\z/))
    name = match[1]
    abort "duplicate objc-34 Makefile variable: #{name}" if variables.key?(name)
    value = match[2].sub(/#.*\z/, '')
    while value.rstrip.end_with?('\\')
      value = value.rstrip.delete_suffix('\\')
      index += 1
      abort "unterminated #{name} continuation" unless makefile_lines[index]
      value += ' ' + makefile_lines[index].strip
    end
    variables[name] = value.split
  end
  index += 1
end
expected_recipe = {
  'MRTIME' => ['Object.m'],
  'MNEWLIB' => %w[HashTable.m List.m Storage.m StreamTable.m NXStringTable.m],
  'MFUNC' => %w[
    objc-runtime.m objc-class.m hashtable.m typedstream.m objc-globaltext.m
    objc-globaldata.m objc-utils.m objc-sel.m objc-load.m
  ],
  'CFILES' => ['except.c'], 'SFILES' => ['objc-msg.s']
}
unless variables == expected_recipe
  abort "objc-34 Makefile recipe differs from the audited list: #{variables}"
end
abort 'objc-34 Makefile unit order/membership differs from audited source list' unless
  variables.values_at('MRTIME', 'MNEWLIB', 'MFUNC', 'CFILES', 'SFILES').flatten == SOURCE_UNITS

staged = SOURCE_INPUTS.reject { |name| name == 'Makefile' }.to_h do |relative|
  [relative, source_files.fetch(relative).dup]
end
transform_counts = {}

stream = staged.fetch('StreamTable.m')
old_decl = "    Pickle\t*pick;"
old_value = '    while ([self nextState: &state key: &key value: &((void *) pick)]) {'
write_start = stream.index("- write:(NXTypedStream *) stream\n{")
write_end = stream.index("\n- read:(NXTypedStream *) stream", write_start || 0)
abort 'StreamTable.m typed-stream write method shape changed' unless write_start && write_end
write_method = stream[write_start...write_end]
unless write_method.scan(old_decl).length == 1 && write_method.scan(old_value).length == 1 &&
    stream.scan(old_value).length == 1
  abort 'StreamTable.m cast-lvalue shape changed'
end
write_method.sub!(old_decl, "    Pickle\t*pick;\n    void\t*pickValue;")
new_value = "    while ([self nextState: &state key: &key value: &pickValue]) {\n"
new_value += "\tpick = (Pickle *)pickValue;"
write_method.sub!(old_value, new_value)
stream[write_start...write_end] = write_method
staged['StreamTable.m'] = stream
transform_counts['StreamTable.m: local temporary for GNU cast-lvalue output'] = 1

selector = staged.fetch('objc-sel.m')
old_selector = '++(unsigned int)_maxSelector;'
abort 'objc-sel.m selector increment shape changed' unless selector.scan(old_selector).length == 1
selector.sub!(old_selector, '_maxSelector = (SEL)((unsigned int)_maxSelector + 1);')

old_range_state = "static SEL _sel_min = 0, _sel_max = 0;"
abort 'objc-sel.m selector range state shape changed' unless
  selector.scan(old_range_state).length == 1
selector.sub!(old_range_state,
              old_range_state + "\nstatic int _sel_has_string_range = 1;")

old_is_mapped = <<'OBJC_SEL_IS_MAPPED'
BOOL sel_isMapped(SEL sel)
{
	return ((sel >= _minSelector && sel <= _maxSelector) ||
	        (sel >= _sel_min && sel <= _sel_max));
}
OBJC_SEL_IS_MAPPED
new_is_mapped = <<'OBJC_SEL_IS_MAPPED'
static BOOL _sel_is_registered_uid(SEL sel)
{
	PHASH target;
	POHASH otarget;
	int n;

	for (n = 0; n < nHashLists; n++) {
		if (opthashList)
			for (otarget = opthashList[n]; otarget;
			     otarget = otarget->next)
				if ((SEL)otarget->key_uid == sel)
					return YES;
		if (hashList)
			for (target = hashList[n]; target; target = target->next)
				if (target->uid == sel)
					return YES;
	}
	return NO;
}

BOOL sel_isMapped(SEL sel)
{
	if (sel >= _minSelector && sel <= _maxSelector)
		return YES;
	if (_sel_has_string_range)
		return (sel >= _sel_min && sel <= _sel_max);
	return _sel_is_registered_uid(sel);
}
OBJC_SEL_IS_MAPPED
abort 'objc-sel.m sel_isMapped implementation shape changed' unless
  selector.scan(old_is_mapped).length == 1
selector.sub!(old_is_mapped, new_is_mapped)

old_fast_path = 'if ((SEL)key >= _sel_min && (SEL)key <= _sel_max) {'
new_fast_path = "if (_sel_has_string_range &&\n\t    (SEL)key >= _sel_min && (SEL)key <= _sel_max) {"
abort 'objc-sel.m selector string-range fast path shape changed' unless
  selector.scan(old_fast_path).length == 1
selector.sub!(old_fast_path, new_fast_path)

old_init_start = "void _sel_init(SEL min, SEL max, void *frozenHashTable)\n{"
init_start = selector.index(old_init_start)
init_end = selector.index("\n}\n", init_start || 0)
abort 'objc-sel.m selector initialization shape changed' unless init_start && init_end
new_init = <<'OBJC_SEL_INIT'
static void _sel_init_common(void *frozenHashTable)
{
	int i;

	freezeDriedHashList = frozenHashTable;
	nHashLists = SIZEHASHTABLE;

	hashList = (PHASH *)malloc(nHashLists * sizeof(PHASH));
	for (i = 0; i < nHashLists; i++)
		hashList[i] = 0;

	if (freezeDriedHashList)
		opthashList = freezeDriedHashList;
	else {
		opthashList = (POHASH *)malloc(nHashLists * sizeof(POHASH));
		for (i = 0; i < nHashLists; i++)
			opthashList[i] = 0;
	}

	if (!hashList || !opthashList)
		perror("unable to allocate space");
}

void _sel_init(SEL min, SEL max, void *frozenHashTable)
{
	_sel_min = min;
	_sel_max = max;
	_sel_has_string_range = 1;
	_sel_init_common(frozenHashTable);
}

void _sel_initWithoutStringRange(void *frozenHashTable)
{
	/* Use frozen-hash content lookup when the SDK has no selector range. */
	_sel_has_string_range = 0;
	_sel_init_common(frozenHashTable);
}
OBJC_SEL_INIT
selector[init_start...init_end + 3] = new_init
staged['objc-sel.m'] = selector
transform_counts['objc-sel.m: increment selector tag in integer representation'] = 1
transform_counts['objc-sel.m: preserve exact frozen selector membership without a range'] = 1
transform_counts['objc-sel.m: initialize with or without a selector string range'] = 1

runtime = staged.fetch('objc-runtime.m')
old_asm = 'asm volatile ("movew %0,sp@-"'
abort 'objc-runtime.m inline assembly shape changed' unless runtime.scan(old_asm).length == 1
runtime.sub!(old_asm, 'asm volatile ("move.w %0,-(%%sp)"')

selector_runtime_compat = <<'OBJC_FROZEN_SELECTOR_COMPAT'
void _sel_initWithoutStringRange(void *);

#define OBJC_FROZEN_SELECTOR_BUCKET_COUNT 821

struct objc_frozen_selector_entry {
	struct objc_frozen_selector_entry *next;
	char *key_uid;
};

static int objc_frozen_node_index(unsigned long address,
		unsigned long nodes_begin, unsigned long nodes_end,
		unsigned long node_size, int *index)
{
	if (address < nodes_begin || address >= nodes_end ||
	    ((address - nodes_begin) % node_size) != 0)
		return 0;
	*index = (address - nodes_begin) / node_size;
	return 1;
}

static int objc_frozen_contains_key(void *table, int node_count,
		unsigned long address, SEL *first_key)
{
	void **buckets = (void **)table;
	struct objc_frozen_selector_entry *entry;
	int i, index, traversed;
	unsigned long current;

	for (i = 0; i < OBJC_FROZEN_SELECTOR_BUCKET_COUNT; i++) {
		current = (unsigned long)buckets[i];
		for (traversed = 0; current && traversed < node_count;
		     traversed++) {
			entry = (struct objc_frozen_selector_entry *)current;
			if ((unsigned long)entry->key_uid == address) {
				if (first_key && !*first_key)
					*first_key = (SEL)entry->key_uid;
				return 1;
			}
			current = (unsigned long)entry->next;
		}
		if (current)
			return 0;
	}
	return 0;
}

static int objc_validate_frozen_selector_setup(void *table, int table_size,
		const struct section *setup_section,
		const struct section *pool_section, int *node_count_out,
		SEL *first_key_out, SEL *nonkey_out, const char **failure_out)
{
	unsigned long table_begin, table_end, nodes_begin, nodes_end;
	unsigned long pool_begin, pool_end, bucket_bytes, node_size, node_count;
	unsigned long address, key_address, next_address;
	void **buckets;
	struct objc_frozen_selector_entry *entry;
	unsigned char *visited;
	char *cursor;
	int i, index, chain_steps, visited_count;

	*failure_out = "invalid frozen selector metadata";
	*node_count_out = 0;
	*first_key_out = (SEL)0;
	*nonkey_out = (SEL)0;
	if (!table || table_size <= 0 || !setup_section || !pool_section) {
		*failure_out = "missing __runtime_setup or __meth_var_names section";
		return 0;
	}
	if (sizeof(void *) != 4 || sizeof(unsigned long) != 4 ||
	    sizeof(struct objc_frozen_selector_entry) != 8) {
		*failure_out = "unsupported pointer or frozen-node width";
		return 0;
	}
	if ((unsigned long)table != setup_section->addr ||
	    (unsigned long)table_size != setup_section->size) {
		*failure_out = "runtime setup data does not match its section bounds";
		return 0;
	}
	if (setup_section->addr + setup_section->size < setup_section->addr ||
	    pool_section->addr + pool_section->size < pool_section->addr ||
	    pool_section->size == 0) {
		*failure_out = "section address range overflow or empty string pool";
		return 0;
	}
	table_begin = (unsigned long)table;
	table_end = table_begin + (unsigned long)table_size;
	pool_begin = pool_section->addr;
	pool_end = pool_begin + pool_section->size;
	bucket_bytes = OBJC_FROZEN_SELECTOR_BUCKET_COUNT * sizeof(void *);
	node_size = sizeof(struct objc_frozen_selector_entry);
	if ((unsigned long)table_size < bucket_bytes ||
	    (((unsigned long)table_size - bucket_bytes) % node_size) != 0) {
		*failure_out = "runtime setup size does not match the 821-bucket layout";
		return 0;
	}
	node_count = ((unsigned long)table_size - bucket_bytes) / node_size;
	if (node_count == 0 || node_count > 0x7fffffffUL) {
		*failure_out = "runtime setup has an invalid frozen-node count";
		return 0;
	}
	nodes_begin = table_begin + bucket_bytes;
	nodes_end = table_end;
	if (nodes_begin > nodes_end) {
		*failure_out = "runtime setup node range overflow";
		return 0;
	}
	buckets = (void **)table;
	visited = (unsigned char *)malloc((unsigned int)node_count);
	if (!visited) {
		*failure_out = "unable to allocate frozen-node validation bitmap";
		return 0;
	}
	memset(visited, 0, (unsigned int)node_count);

	/* Validate every physical node field before following any links. */
	for (i = 0; i < (int)node_count; i++) {
		address = nodes_begin + (unsigned long)i * node_size;
		entry = (struct objc_frozen_selector_entry *)address;
		next_address = (unsigned long)entry->next;
		if (next_address &&
		    !objc_frozen_node_index(next_address, nodes_begin, nodes_end,
					    node_size, &index)) {
			*failure_out = "frozen node link is outside or misaligned in __runtime_setup";
			free(visited);
			return 0;
		}
		key_address = (unsigned long)entry->key_uid;
		if (key_address < pool_begin || key_address >= pool_end ||
		    (key_address > pool_begin &&
		     *((char *)key_address - 1) != '\0')) {
			*failure_out = "frozen selector key is outside or misaligned in __meth_var_names";
			free(visited);
			return 0;
		}
		cursor = (char *)key_address;
		while ((unsigned long)cursor < pool_end && *cursor)
			cursor++;
		if ((unsigned long)cursor >= pool_end) {
			*failure_out = "frozen selector key is not terminated within __meth_var_names";
			free(visited);
			return 0;
		}
		if (!*first_key_out)
			*first_key_out = (SEL)key_address;
	}

	/* Every bucket must be null or point to a node in the node array. */
	visited_count = 0;
	for (i = 0; i < OBJC_FROZEN_SELECTOR_BUCKET_COUNT; i++) {
		address = (unsigned long)buckets[i];
		if (address && !objc_frozen_node_index(address, nodes_begin,
						       nodes_end, node_size, &index)) {
			*failure_out = "bucket pointer is outside or misaligned in __runtime_setup";
			free(visited);
			return 0;
		}
		chain_steps = 0;
		while (address) {
			if (!objc_frozen_node_index(address, nodes_begin, nodes_end,
						    node_size, &index) ||
			    chain_steps++ >= (int)node_count || visited[index]) {
				*failure_out = "frozen bucket chain cycles or shares an invalid node";
				free(visited);
				return 0;
			}
			visited[index] = 1;
			visited_count++;
			entry = (struct objc_frozen_selector_entry *)address;
			address = (unsigned long)entry->next;
		}
	}
	free(visited);
	if (visited_count != (int)node_count) {
		*failure_out = "not every frozen node is reachable from exactly one bucket";
		return 0;
	}

	/* Choose a real non-key pool string for a negative membership check. */
	cursor = (char *)pool_begin;
	while ((unsigned long)cursor < pool_end) {
		if (!*cursor) {
			cursor++;
			continue;
		}
		address = (unsigned long)cursor;
		if (!objc_frozen_contains_key(table, (int)node_count, address, 0)) {
			*nonkey_out = (SEL)cursor;
			break;
		}
		while ((unsigned long)cursor < pool_end && *cursor)
			cursor++;
		if ((unsigned long)cursor >= pool_end)
			break;
		cursor++;
	}
	if (!*first_key_out || !*nonkey_out) {
		*failure_out = "frozen pool lacks a key or a non-key string test case";
		return 0;
	}
	*node_count_out = (int)node_count;
	return 1;
}
OBJC_FROZEN_SELECTOR_COMPAT

selector_anchor = "static void _objc_map_selectors()\n{"
unless runtime.scan(selector_anchor).length == 1
  abort 'objc-runtime.m selector initialization insertion point changed'
end
runtime.sub!(selector_anchor) do
  selector_runtime_compat + "\n" + selector_anchor
end

selector_declarations = "\tconst struct section *strsect, *selsect, *msgsect;"
selector_declarations_new =
  "\tconst struct section *strsect, *selsect, *msgsect;\n" \
  "\tconst struct section *setupsect, *methsect;\n" \
  "\tint validated_nodes;\n" \
  "\tconst char *validation_error;\n" \
  "\tSEL frozen_key_test, nonkey_test;"
unless runtime.scan(selector_declarations).length == 1
  abort 'objc-runtime.m selector metadata declarations changed'
end
runtime.sub!(selector_declarations, selector_declarations_new)

old_selector_init = <<'OBJC_SELECTOR_INIT'
	strsect = getsectbynamefromheader(header_vector[0].mhdr,
			SEG_OBJC, SECT_OBJC_STRINGS);

	opthashtable = (Module)getsectdatafromheader(header_vector[0].mhdr,
			SEG_OBJC, "__runtime_setup", &opthashtable_size);

	_sel_init(strsect->addr, strsect->addr + strsect->size, opthashtable);
OBJC_SELECTOR_INIT
new_selector_init = <<'OBJC_SELECTOR_INIT'
	opthashtable_size = -1;
	strsect = getsectbynamefromheader(header_vector[0].mhdr,
			SEG_OBJC, SECT_OBJC_STRINGS);

	opthashtable = (Module)getsectdatafromheader(header_vector[0].mhdr,
			SEG_OBJC, "__runtime_setup", &opthashtable_size);
	setupsect = getsectbynamefromheader(header_vector[0].mhdr,
			SEG_OBJC, "__runtime_setup");

	if (strsect) {
		_sel_init(strsect->addr, strsect->addr + strsect->size,
			  opthashtable);
	} else {
		methsect = getsectbynamefromheader(header_vector[0].mhdr,
				SEG_OBJC, "__meth_var_names");
		if (!objc_validate_frozen_selector_setup(opthashtable,
				opthashtable_size, setupsect, methsect,
				&validated_nodes, &frozen_key_test, &nonkey_test,
				&validation_error)) {
			fprintf(stderr, "objc: frozen selector metadata rejected: %s\n",
				validation_error);
			_objc_fatal("incompatible frozen Objective-C selector metadata");
		}
		_sel_initWithoutStringRange(opthashtable);
		if (!sel_isMapped(frozen_key_test))
			_objc_fatal("validated frozen selector key was not recognized");
		if (sel_isMapped(nonkey_test))
			_objc_fatal("non-selector __meth_var_names string was accepted");
	}
OBJC_SELECTOR_INIT
unless runtime.scan(old_selector_init).length == 1
  abort 'objc-runtime.m selector initialization sequence changed'
end
runtime.sub!(old_selector_init) { new_selector_init }
transform_counts['objc-runtime.m: validate frozen selector metadata and retain legacy path'] = 1

classref_compat = <<'OBJC_CLASSREF_COMPAT'
/* The objc-34 class template ends at cache: nine 32-bit words (36 bytes).
 * The SDK header appends protocols, so sizeof(struct objc_class) is not the
 * bound of the historical record prefix stored in old class sections. */
#define OBJC_CLASSREF_LEGACY_PREFIX_SIZE 36UL

static int objc_classref_section_bounds(struct mach_header *header,
		char *segment, char *section, unsigned long *begin,
		unsigned long *end)
{
	void *contents;
	int size;

	size = 0;
	contents = getsectdatafromheader(header, segment, section, &size);
	if (!contents && size == 0)
		return 0;
	if (!contents || size < 0)
		return -1;
	if (size == 0)
		return 0;
	*begin = (unsigned long)contents;
	*end = *begin + (unsigned long)size;
	if (*end < *begin)
		return -1;
	return 1;
}

/* Validate a class name against actual old-SDK/Clang string sections. */
static int objc_classref_name(unsigned long address, char **name_out)
{
	static char *segments[] = { "__TEXT", "__OBJC" };
	static char *sections[] = { "__cstring", "__class_names" };
	unsigned long begin, end, cursor;
	char *name;
	int hidx, pool, status;

	*name_out = 0;
	for (hidx = 0; hidx < header_count; hidx++) {
		if (!header_vector[hidx].mhdr)
			continue;
		for (pool = 0; pool < 2; pool++) {
			status = objc_classref_section_bounds(
				header_vector[hidx].mhdr, segments[pool],
				sections[pool], &begin, &end);
			if (status < 0)
				return -1;
			if (!status || address < begin || address >= end)
				continue;
			if (address != begin && *((char *)address - 1) != '\0')
				return -1;
			name = (char *)address;
			cursor = address;
			while (cursor < end && *name) {
				cursor++;
				name++;
			}
			if (cursor >= end)
				return -1;
			*name_out = (char *)address;
			return 1;
		}
	}
	return 0;
}

/* Return 1 for a registered class record, 0 outside class sections, -1 bad. */
static int objc_classref_is_registered_class(unsigned long address)
{
	unsigned long begin, end;
	Module modules;
	Symtab symtab;
	char *name;
	Class class_object;
	int hidx, midx, index, status, name_status, in_class_section;

	in_class_section = 0;
	for (hidx = 0; hidx < header_count; hidx++) {
		if (!header_vector[hidx].mhdr)
			continue;
		status = objc_classref_section_bounds(header_vector[hidx].mhdr,
				"__OBJC", "__class", &begin, &end);
		if (status < 0)
			return -1;
		if (!status || address < begin || address >= end)
			continue;
		if (end - address < OBJC_CLASSREF_LEGACY_PREFIX_SIZE ||
		    address % __alignof__(struct objc_class))
			return -1;
		in_class_section = 1;
	}
	if (!in_class_section)
		return 0;

	/* Module definitions identify record starts; records need not have one
	 * stride because SDK and Clang class layouts may differ. */
	for (hidx = 0; hidx < header_count; hidx++) {
		if (!header_vector[hidx].mhdr)
			continue;
		modules = header_vector[hidx].mod_ptr;
		if (!modules && header_vector[hidx].mod_count)
			return -1;
		for (midx = 0; midx < header_vector[hidx].mod_count; midx++) {
			symtab = modules[midx].symtab;
			if (!symtab)
				return -1;
			for (index = 0; index < symtab->cls_def_cnt; index++) {
				class_object = (Class)symtab->defs[index];
				if ((unsigned long)class_object != address)
					continue;
				if (!CLS_GETINFO(class_object, CLS_CLASS) ||
				    !class_object->name)
					return -1;
				name_status = objc_classref_name(
					(unsigned long)class_object->name, &name);
				if (name_status != 1 ||
				    strcmp(name, class_object->name) != 0)
					return -1;
				return (Class)objc_getClassWithoutWarning(name) ==
					class_object ? 1 : -1;
			}
		}
	}
	return -1;
}

/* Resolve class-name slots after the old runtime has populated class_hash. */
static void objc_map_class_references(void)
{
	int hidx, section_size, status, count, index;
	Class *references;
	Class resolved_class;
	unsigned long raw_value, section_end;
	char *class_name;

	if (!header_vector || header_count <= 0)
		return;
	for (hidx = 0; hidx < header_count; hidx++) {
		if (!header_vector[hidx].mhdr)
			continue;
		section_size = 0;
		references = (Class *)getsectdatafromheader(
			header_vector[hidx].mhdr, "__OBJC", "__cls_refs",
			&section_size);
		if (!references && section_size == 0)
			continue;
		if (!references || section_size < 0 ||
		    sizeof(Class) != 4 || sizeof(void *) != 4 ||
		    section_size % (int)sizeof(Class) != 0 ||
		    (unsigned long)references % __alignof__(Class) != 0 ||
		    (unsigned long)references + (unsigned long)section_size <
		    (unsigned long)references)
			_objc_fatal("invalid Objective-C __cls_refs section bounds");
		if (section_size == 0)
			continue;
		section_end = (unsigned long)references +
			(unsigned long)section_size;
		count = section_size / (int)sizeof(Class);
		for (index = 0; index < count; index++) {
			raw_value = (unsigned long)references[index];
			if (!raw_value)
				_objc_fatal("null Objective-C class reference");
			status = objc_classref_is_registered_class(raw_value);
			if (status == 1)
				continue;
			if (status < 0)
				_objc_fatal("invalid Objective-C class-record reference");
			status = objc_classref_name(raw_value, &class_name);
			if (status != 1)
				_objc_fatal("Objective-C class reference is outside known name pools");
			resolved_class = (Class)objc_getClassWithoutWarning(class_name);
			if (!resolved_class)
				_objc_fatal("Objective-C class reference names an unregistered class");
			if (objc_classref_is_registered_class(
					(unsigned long)resolved_class) != 1)
				_objc_fatal("class lookup returned an invalid class record");
			if ((unsigned long)&references[index] < (unsigned long)references ||
			    (unsigned long)&references[index] + sizeof(Class) > section_end)
				_objc_fatal("Objective-C class reference slot exceeds section bounds");
			references[index] = resolved_class;
		}
	}
}
OBJC_CLASSREF_COMPAT

classref_anchor = "static NXHashTable *_objc_get_classes()\n{"
unless runtime.scan(classref_anchor).length == 1
  abort 'objc-runtime.m class-registry insertion point changed'
end
runtime.sub!(classref_anchor) { classref_compat + "\n" + classref_anchor }
classref_calls = "\t_objc_map_selectors();"
unless runtime.scan(classref_calls).length == 2
  abort 'objc-runtime.m selector initialization call sites changed'
end
runtime.gsub!(classref_calls,
              "\tobjc_map_class_references();\n" + classref_calls)
staged['objc-runtime.m'] = runtime
transform_counts['objc-runtime.m: supported inline stack-push syntax'] = 1
transform_counts['objc-runtime.m: validate and map old class references'] = 1
transform_counts['objc-runtime.m: class-reference mapping before selector initialization'] = 2

object_header = staged.fetch('Object.h')
old_isa = "{\n\tClass isa;\t/* A pointer to the instance's class structure */"
abort 'Object.h isa declaration shape changed' unless object_header.scan(old_isa).length == 1
object_header.sub!(old_isa, "{\n@public\n\tClass isa;\t/* A pointer to the instance's class structure */")
staged['Object.h'] = object_header
transform_counts['Object.h: expose existing isa field without changing layout'] = 1

class_header = staged.fetch('objc-class.h')
old_decl = 'unsigned method_getArgumentInfo(Method m, int arg, char **type, int *offset);'
new_decl = 'unsigned method_getArgumentInfo(Method m, int arg, const char **type, int *offset);'
unless class_header.lines.count { |line| line.strip == old_decl } == 1
  abort 'source objc-class.h declaration shape changed'
end
abort 'SDK objc-class.h type differs from expected declaration' unless
  sdk_bytes.lines.any? { |line| line.strip.sub(/\Aextern\s+/, '') == new_decl }
implementation_signature = /
  method_getArgumentInfo\s*\(
  \s*Method\s+\w+\s*,\s*int\s+\w+\s*,
  \s*const\s+char\s*\*\*\s*\w+\s*,
  \s*int\s*\*\s*\w+\s*
  \)
/x
unless staged.fetch('objc-class.m').match?(implementation_signature)
  abort 'objc-class.m definition differs from SDK declaration'
end
class_header.sub!(old_decl, new_decl)
staged['objc-class.h'] = class_header
transform_counts['objc-class.h: match implementation and SDK pointer qualifier'] = 1

typed_header = staged.fetch('typedstreamprivate.h')
typed_source = staged.fetch('typedstream.m')
prototype_names = typed_header.lines.filter_map do |line|
  line[/\A\s*extern\b.*?\b([A-Za-z_][A-Za-z_0-9]*)\s*\(/, 1]
end
definition_names = typed_source.lines.filter_map do |line|
  line[/\A\s*static\b[^;\n]*?\b([A-Za-z_][A-Za-z_0-9]*)\s*\(/, 1]
end
matched_private = prototype_names & definition_names
unless prototype_names.length == 30 && prototype_names.uniq == prototype_names &&
    (prototype_names - definition_names) == ['_NXEncode'] && matched_private.length == 29
  abort 'typedstream private prototype set changed'
end
matched_private.each do |name|
  lines = typed_header.lines
  declaration = /\A\s*extern\b.*?\b#{Regexp.escape(name)}\s*\(/
  positions = lines.each_index.select { |i| lines[i].match?(declaration) }
  abort "typedstream private declaration changed: #{name}" unless positions.length == 1
  lines[positions.first] = lines[positions.first].sub(/\bextern\b/, 'static')
  typed_header = lines.join
end
staged['typedstreamprivate.h'] = typed_header
transform_counts['typedstreamprivate.h: match private prototypes to local definitions'] =
  matched_private.length

staged['objc-msg.s'], assembly_counts = translate_dispatch_assembly(staged.fetch('objc-msg.s'))
transform_counts['objc-msg.s: exact NeXT Motorola syntax conversion'] = 1
transform_counts['objc-msg.s: source instruction counts'] = assembly_counts

input_hashes = SOURCE_INPUTS.to_h do |relative|
  [relative, Digest::SHA256.hexdigest(source_files.fetch(relative))]
end
input_hashes['sdk/usr/include/objc/objc-class.h'] = Digest::SHA256.hexdigest(sdk_bytes)
adapter_sha256 = Digest::SHA256.hexdigest(adapter_bytes)
fingerprint_inputs = input_hashes.merge('prepare-objc.rb' => adapter_sha256).sort.to_h
fingerprint = Digest::SHA256.hexdigest(JSON.generate(fingerprint_inputs))
units = SOURCE_UNITS.map do |name|
  language = if name.end_with?('.m')
    'OBJC'
  elsif name.end_with?('.c')
    'C'
  else
    'ASM'
  end
  { 'name' => name, 'language' => language }
end
receipt = {
  'schema' => 'llvm-nextstep-objc-adapter-v1',
  'source_dir' => source_dir,
  'sdk_header' => sdk_header,
  'units' => units,
  'inputs' => input_hashes.sort.to_h,
  'adapter_sha256' => adapter_sha256,
  'outputs' => staged.transform_values { |content| Digest::SHA256.hexdigest(content) }.sort.to_h,
  'transform_counts' => transform_counts
}
receipt_bytes = JSON.pretty_generate(receipt) + "\n"
expected_files = staged.merge('inputs.json' => receipt_bytes)
if File.directory?(staging_dir)
  expected_names = (expected_files.keys + [STAMP]).sort
  matches = Dir.children(staging_dir).sort == expected_names &&
    File.file?(File.join(staging_dir, STAMP)) &&
    File.read(File.join(staging_dir, STAMP)).strip == fingerprint &&
    expected_files.all? do |relative, content|
      path = File.join(staging_dir, relative)
      File.file?(path) && File.stat(path).nlink == 1 &&
        Digest::SHA256.file(path).hexdigest == Digest::SHA256.hexdigest(content)
    end
  exit 0 if matches
end
FileUtils.mkdir_p(staging_dir)
check_stage_entries(staging_dir)
expected_files.each do |relative, content|
  write_stage_file(File.join(staging_dir, relative), content)
end
write_stage_file(File.join(staging_dir, STAMP), "#{fingerprint}\n")
check_stage_entries(staging_dir)
puts "Staged objc-34 exact 17-unit recipe with guarded output-only adaptations in #{staging_dir}"
