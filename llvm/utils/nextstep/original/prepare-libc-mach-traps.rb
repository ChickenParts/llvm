#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build the archived libc-34.1/libc/mach mach_traps.s unit with LLVM MC.

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'

MACH_TRAPS_TRIPLE = 'm68k-next-nextstep'.freeze
MACH_TRAPS_CPU = 'M68040'.freeze
MACH_TRAPS_SOURCE = 'libc-34.1/libc/mach/mach_traps.s'.freeze
MACH_TRAPS_MAKEFILE = 'libc-34.1/libc/mach/Makefile'.freeze
MACH_TRAPS_ASSEMBLER_FLAGS = %w[-DASSEMBLER].freeze
MACH_TRAPS_PROFILE_COPTS = {
  'STD' => %w[-O -g],
  'PROF' => %w[-O -pg]
}.freeze
MACH_TRAPS_CFLAGS = %w[$(CDEFS) -I.. -I../../../usr.include].freeze
MACH_TRAPS_BUILD_LEVELS = %w[0 1 2 3 s z].freeze

class UnsupportedMachTrapsStatement < StandardError; end
class MachTrapsIntegrityError < StandardError; end
class MachTrapsBuildError < StandardError; end

def require_integrity(condition, message)
  raise MachTrapsIntegrityError, message unless condition
end

# Translate only the pinned macro-expanded Motorola source. In particular,
# split preprocessor-emitted semicolon chains before passing instructions to
# LLVM MC; MC otherwise accepts the globals and silently drops the code.
def translate_preprocessed(contents)
  output = ['.text']
  contents.each_line do |line|
    next if line.match?(/\A\s*#(?:\s*\d+|line\b)/)

    line.split(';').each do |raw_statement|
      statement = raw_statement.strip
      next if statement.empty?

      if (match = statement.match(/\A(_[A-Za-z][A-Za-z0-9_]*):\s*(.*)\z/))
        output << "#{match[1]}:"
        statement = match[2]
        next if statement.empty?
      end

      case statement
      when /\A\.globl\s+_[A-Za-z][A-Za-z0-9_]*\z/
        output << statement
      when /\Amovl\s+sp,a0\z/
        output << 'move.l %sp, %a0'
      when /\Amovl\s+a0@\((4|8|12|16|20|24)\),d([1-6])\z/
        output << "move.l (#{Regexp.last_match(1)},%a0), %d#{Regexp.last_match(2)}"
      when /\Amovl\s+d2,sp@-\z/
        output << 'move.l %d2, -(%sp)'
      when /\Amoveml\s+\\#(0x(?:3000|3800|3c00|3e00|3f00)),sp@-\z/
        highest_register = {
          '0x3000' => 3, '0x3800' => 4, '0x3c00' => 5,
          '0x3e00' => 6, '0x3f00' => 7
        }.fetch(Regexp.last_match(1))
        output << "movem.l %d2-%d#{highest_register}, -(%sp)"
      when /\Amoveml\s+sp@\+,\\#(0x(?:c|1c|3c|7c|fc))\z/i
        highest_register = {
          '0xc' => 3, '0x1c' => 4, '0x3c' => 5,
          '0x7c' => 6, '0xfc' => 7
        }.fetch(Regexp.last_match(1).downcase)
        output << "movem.l (%sp)+, %d2-%d#{highest_register}"
      when /\Amovl\s+\\#-\s*(-?\d+),d0\z/
        value = -Integer(Regexp.last_match(1), 10)
        output << "move.l ##{value}, %d0"
      when /\Atrap\s+\\#3\z/
        output << 'trap #3'
      when 'rts'
        output << statement
      else
        raise UnsupportedMachTrapsStatement,
          "unsupported mach_traps statement: #{statement.inspect}"
      end
    end
  end
  output.join("\n") + "\n"
end

def parse_manifest(path)
  inputs = []
  traps = []
  File.readlines(path, chomp: true).each do |line|
    next if line.empty? || line.start_with?('#')

    fields = line.split('|', -1)
    case fields.first
    when 'input'
      require_integrity(fields.length == 3 && !fields[1].empty? &&
        fields[2].match?(/\A[0-9a-f]{64}\z/), "invalid input manifest row #{line.inspect}")
      inputs << { 'path' => fields[1], 'sha256' => fields[2] }
    when 'trap'
      require_integrity(fields.length == 4 && fields[1].match?(/\A[a-z][a-z0-9_]*\z/),
        "invalid trap manifest row #{line.inspect}")
      begin
        number = Integer(fields[2], 10)
        argument_count = Integer(fields[3], 10)
      rescue ArgumentError
        raise MachTrapsIntegrityError, "invalid numeric trap manifest row #{line.inspect}"
      end
      require_integrity(argument_count.between?(0, 6),
        "invalid trap argument count in #{line.inspect}")
      traps << { 'name' => fields[1], 'number' => number,
                 'argument_count' => argument_count }
    else
      raise MachTrapsIntegrityError, "unknown input manifest row #{line.inspect}"
    end
  end
  require_integrity(inputs.map { |row| row.fetch('path') }.uniq.length == inputs.length,
    'input manifest contains duplicate paths')
  require_integrity(traps.length == 20 && traps.map { |row| row.fetch('name') }.uniq.length == 20,
    'input manifest must pin the 20 archived mach traps')
  require_integrity(inputs.any? { |row| row.fetch('path') == MACH_TRAPS_MAKEFILE } &&
    inputs.any? { |row| row.fetch('path') == MACH_TRAPS_SOURCE },
    'input manifest omits the archived mach recipe or assembly source')
  [inputs, traps]
end

def assignment_tokens(makefile, variable)
  lines = makefile.lines.grep(/\A#{Regexp.escape(variable)}\s*=/)
  require_integrity(lines.length == 1,
    "expected one #{variable} assignment, found #{lines.length}")
  lines.first.split('=', 2).last.split
end

def verify_archived_recipe!(source_root)
  makefile_path = File.join(source_root, MACH_TRAPS_MAKEFILE)
  makefile = File.binread(makefile_path)
  require_integrity(assignment_tokens(makefile, 'SFILES') == ['mach_traps.s'],
    'archived mach SFILES must contain only mach_traps.s')
  require_integrity(assignment_tokens(makefile, 'CDEFS').empty?,
    'archived mach CDEFS changed')
  require_integrity(assignment_tokens(makefile, 'CFLAGS') == MACH_TRAPS_CFLAGS,
    'archived mach CFLAGS changed')
  MACH_TRAPS_PROFILE_COPTS.each do |profile, copts|
    require_integrity(assignment_tokens(makefile, "#{profile}_COPTS") == copts,
      "archived mach #{profile}_COPTS changed")
  end
  require_integrity(makefile.include?('$(CC) -MD -E $(CFLAGS) $(COPTS) -DASSEMBLER $< >x.s') &&
    makefile.include?('$(AS) x.s -o $@'),
    'archived mach assembler preprocessing or assembly recipe changed')
end

def resolved_manifest_inputs(source_root, inputs)
  inputs.to_h do |entry|
    path = File.realpath(File.join(source_root, entry.fetch('path')))
    require_integrity(File.file?(path), "pinned mach_traps input is not a file: #{path}")
    digest = Digest::SHA256.file(path).hexdigest
    require_integrity(digest == entry.fetch('sha256'),
      "pinned source hash changed for #{entry.fetch('path')}")
    [entry.fetch('path'), path]
  end
end

def tool_record(path)
  require_integrity(File.file?(path) && File.executable?(path),
    "tool is not executable: #{path}")
  real_path = File.realpath(path)
  version, stderr, status = Open3.capture3(real_path, '--version')
  require_integrity(status.success?, "could not query tool version for #{real_path}: #{stderr}")
  {
    'path' => real_path,
    'sha256' => Digest::SHA256.file(real_path).hexdigest,
    'version' => version.strip
  }
end

def capture_tools(options)
  %w[clang llvm_mc llvm_objdump llvm_nm llvm_ar].to_h do |name|
    [name, tool_record(options.fetch(name.to_sym))]
  end
end

def validate_layout!(source_root, mach_root, sysroot)
  expected_mach_root = File.realpath(File.join(source_root, '../NeXTMach/mk-108.1'))
  require_integrity(File.realpath(mach_root) == expected_mach_root,
    "NeXTMach include root differs from the archived source tree: #{mach_root}")
  require_integrity(File.directory?(sysroot), "missing NeXTSTEP sysroot: #{sysroot}")
  require_integrity(File.directory?(File.join(source_root, 'libc-34.1/usr.include')),
    'missing original libc public include directory')
end

def validate_translated_stubs!(translated, traps)
  sections = {}
  current_symbol = nil
  translated.lines.map(&:strip).each do |line|
    next if line == '.text'

    if line.start_with?('.globl ')
      current_symbol = line.split.last
      require_integrity(!sections.key?(current_symbol),
        "duplicate mach trap export #{current_symbol}")
      sections[current_symbol] = []
    elsif line.match?(/\A_[A-Za-z][A-Za-z0-9_]*:\z/)
      symbol = line.delete_suffix(':')
      require_integrity(symbol == current_symbol,
        "mach trap label does not match its export #{symbol}")
    elsif current_symbol
      sections.fetch(current_symbol) << line
    else
      raise MachTrapsIntegrityError, "translated code precedes its export: #{line.inspect}"
    end
  end

  expected_symbols = traps.map { |trap| "_#{trap.fetch('name')}" }
  require_integrity(sections.keys == expected_symbols,
    'translated mach trap exports differ from the pinned source table')

  traps.each do |trap|
    symbol = "_#{trap.fetch('name')}"
    actual_body = sections.fetch(symbol)
    expected_body = expected_stub_body(trap)
    require_integrity(actual_body == expected_body,
      "translated body does not preserve the archived syscall ABI for #{symbol}: " \
      "expected #{expected_body.inspect}, got #{actual_body.inspect}")
  end
end

def stage(options)
  source_root = File.realpath(options.fetch(:source_root))
  mach_root = File.realpath(options.fetch(:mach_root))
  sysroot = File.realpath(options.fetch(:sysroot))
  manifest_path = File.realpath(options.fetch(:manifest))
  output_dir = File.expand_path(options.fetch(:output_dir))
  archive_path = File.expand_path(options.fetch(:archive_path))
  profile = options.fetch(:profile, 'STD')
  require_integrity(MACH_TRAPS_PROFILE_COPTS.key?(profile),
    "unsupported mach_traps profile #{profile.inspect}")
  overlay_git_hash = options.fetch(:overlay_git_hash)
  optimization_level = options.fetch(:optimization_level)
  require_integrity(overlay_git_hash.match?(/\A[0-9a-f]{40}\z/),
    'overlay Git hash must be a full 40-character revision')
  require_integrity(MACH_TRAPS_BUILD_LEVELS.include?(optimization_level),
    "unsupported optimization level #{optimization_level.inspect}")
  validate_layout!(source_root, mach_root, sysroot)

  inputs, traps = parse_manifest(manifest_path)
  verify_archived_recipe!(source_root)
  source_input_paths = resolved_manifest_inputs(source_root, inputs)
  tool_inputs = capture_tools(options)
  helper_path = File.realpath(__FILE__)
  build_root = File.dirname(output_dir)
  require_integrity(archive_path.start_with?("#{build_root}/"),
    'mach_traps archive must remain under the private CMake build directory')

  record = {
    'component' => 'libc/mach/mach_traps.s',
    'source_release' => '34.1',
    'overlay_git_hash' => overlay_git_hash,
    'manifest_path' => manifest_path,
    'manifest_sha256' => Digest::SHA256.file(manifest_path).hexdigest,
    'source_root' => source_root,
    'mach_root' => mach_root,
    'sysroot' => sysroot,
    'output_dir' => output_dir,
    'archive_path' => archive_path,
    'optimization_level' => optimization_level,
    'profile' => profile,
    'inputs_sha256' => inputs.to_h { |entry| [entry.fetch('path'), entry.fetch('sha256')] },
    'resolved_input_paths' => source_input_paths,
    'traps' => traps,
    'tools' => tool_inputs,
    'adapter_helper' => {
      'path' => helper_path,
      'sha256' => Digest::SHA256.file(helper_path).hexdigest
    },
    'build_configuration' => {
      'target' => MACH_TRAPS_TRIPLE,
      'cpu' => MACH_TRAPS_CPU,
      'mode' => profile,
      'defines' => MACH_TRAPS_ASSEMBLER_FLAGS,
      'original_cflags' => MACH_TRAPS_CFLAGS,
      'original_profile_copts' => MACH_TRAPS_PROFILE_COPTS.fetch(profile),
      'source_include_dir' => File.join(source_root, 'libc-34.1/libc/mach'),
      'public_include_dir' => File.join(source_root, 'libc-34.1/usr.include'),
      'mach_include_dir' => mach_root
    }
  }

  FileUtils.mkdir_p(output_dir)
  File.write(File.join(output_dir, 'inputs.json'), JSON.pretty_generate(record) + "\n")
end

def verify_tool_records!(record)
  record.fetch('tools').each do |name, tool|
    path = File.realpath(tool.fetch('path'))
    require_integrity(path == tool.fetch('path'), "#{name} tool path changed")
    require_integrity(File.file?(path) && File.executable?(path), "#{name} is unavailable: #{path}")
    require_integrity(Digest::SHA256.file(path).hexdigest == tool.fetch('sha256'),
      "#{name} tool bytes changed: #{path}")
    version, stderr, status = Open3.capture3(path, '--version')
    require_integrity(status.success? && version.strip == tool.fetch('version'),
      "#{name} tool version changed: #{stderr}")
  end
end

def verify_staged_inputs!(options)
  record = JSON.parse(File.binread(options.fetch(:inputs_json)))
  source_root = File.realpath(options.fetch(:source_root))
  mach_root = File.realpath(options.fetch(:mach_root))
  manifest_path = File.realpath(options.fetch(:manifest))
  require_integrity(record.fetch('source_root') == source_root &&
    record.fetch('mach_root') == mach_root,
    'build source roots differ from the staged input provenance')
  require_integrity(record.fetch('manifest_path') == manifest_path &&
    Digest::SHA256.file(manifest_path).hexdigest == record.fetch('manifest_sha256'),
    'pinned mach_traps manifest changed after staging')
  inputs, traps = parse_manifest(manifest_path)
  verify_archived_recipe!(source_root)
  resolved = resolved_manifest_inputs(source_root, inputs)
  require_integrity(record.fetch('resolved_input_paths') == resolved,
    'resolved source paths differ from staged mach_traps provenance')
  require_integrity(record.fetch('inputs_sha256') ==
    inputs.to_h { |entry| [entry.fetch('path'), entry.fetch('sha256')] },
    'staged source hashes differ from the checked-in manifest')
  require_integrity(record.fetch('traps') == traps,
    'staged trap table differs from the checked-in manifest')
  profile = record.fetch('profile')
  require_integrity(MACH_TRAPS_PROFILE_COPTS.key?(profile) &&
    record.dig('build_configuration', 'mode') == profile &&
    record.dig('build_configuration', 'original_profile_copts') ==
      MACH_TRAPS_PROFILE_COPTS.fetch(profile),
    'staged mach_traps profile differs from the archived compiler recipe')
  helper = record.fetch('adapter_helper')
  require_integrity(File.realpath(helper.fetch('path')) == helper.fetch('path') &&
    Digest::SHA256.file(helper.fetch('path')).hexdigest == helper.fetch('sha256'),
    'mach_traps adapter changed after staging')
  verify_tool_records!(record)
  verify_existing_outputs!(record, options.fetch(:inputs_json))
  record
end

def verify_existing_outputs!(record, inputs_json)
  receipt_path = File.join(record.fetch('output_dir'), 'build-receipt.json')
  return true unless File.file?(receipt_path)

  receipt = JSON.parse(File.binread(receipt_path))
  return true unless receipt.fetch('inputs_manifest_sha256') ==
    Digest::SHA256.file(inputs_json).hexdigest

  receipt.fetch('artifacts').each do |name, artifact|
    path = artifact.fetch('path')
    require_integrity(File.file?(path), "built mach_traps artifact disappeared: #{name}")
    require_integrity(Digest::SHA256.file(path).hexdigest == artifact.fetch('sha256'),
      "built mach_traps artifact bytes changed: #{name}")
  end
  true
end

def run_command!(command, label, stdin_data: '')
  stdout, stderr, status = Open3.capture3(*command, stdin_data: stdin_data)
  raise MachTrapsBuildError,
    "#{label} failed (#{status.exitstatus}):\n#{stderr}#{stdout}" unless status.success?
  [stdout, stderr]
end

def parsed_depfile_paths(depfile)
  contents = File.binread(depfile).gsub(/\\\r?\n/, ' ')
  _target, dependencies = contents.split(':', 2)
  raise MachTrapsIntegrityError, 'Clang did not produce a usable dependency file' unless dependencies
  Shellwords.split(dependencies).map { |path| File.realpath(path) }.uniq.sort
end

def expected_stub_body(trap)
  args = trap.fetch('argument_count')
  body = ['move.l %sp, %a0']
  if args == 2
    body << 'move.l %d2, -(%sp)'
  elsif args >= 3
    body << "movem.l %d2-%d#{args}, -(%sp)"
  end
  (1..args).each { |index| body << "move.l (#{index * 4},%a0), %d#{index}" }
  body << "move.l ##{-trap.fetch('number')}, %d0"
  body << 'trap #3'
  if args == 2
    body << 'move.l (%sp)+, %d2'
  elsif args >= 3
    body << "movem.l (%sp)+, %d2-%d#{args}"
  end
  body << 'rts'
end

def verify_object!(record, object_path)
  tools = record.fetch('tools')
  defined, = run_command!([tools.fetch('llvm_nm').fetch('path'), '--defined-only', object_path],
    'llvm-nm defined-symbol check')
  symbols = defined.lines.filter_map do |line|
    match = line.match(/\A[0-9a-fA-F]+\s+[A-Za-z]\s+(_[A-Za-z][A-Za-z0-9_]*)\s*\z/)
    match[1] if match
  end
  expected_symbols = record.fetch('traps').map { |trap| "_#{trap.fetch('name')}" }
  require_integrity(symbols.sort == expected_symbols.sort,
    'assembled mach_traps object does not define exactly the 20 pinned syscall stubs')

  undefined, = run_command!([tools.fetch('llvm_nm').fetch('path'), '--undefined-only', object_path],
    'llvm-nm undefined-symbol check')
  require_integrity(undefined.lines.none? { |line| line.match?(/\bU\s+_/) },
    'assembled mach_traps object contains undefined references')

  disassembly, = run_command!([
    tools.fetch('llvm_objdump').fetch('path'), '-d', "--mcpu=#{MACH_TRAPS_CPU}", object_path
  ], 'llvm-objdump mach_traps validation')
  labels = {}
  current = nil
  disassembly.each_line do |line|
    if (match = line.match(/\A[0-9a-fA-F]+\s+(<_[A-Za-z][A-Za-z0-9_]*>):\s*\z/))
      current = match[1][1...-1]
      labels[current] = +''
    elsif current
      labels[current] << line
    end
  end
  require_integrity(labels.keys.sort == expected_symbols.sort,
    'disassembly does not contain all pinned mach trap entries')
  trap_lines = disassembly.lines.select { |line| line.match?(/\btrap\s+#3\b/) }
  require_integrity(trap_lines.length == 20 &&
    trap_lines.all? { |line| line.match?(/:\s+4e 43\s+trap\s+#3\b/) },
    'each syscall stub must contain raw 0x4e43 (trap #3), matching GNU as')

  record.fetch('traps').each do |trap|
    symbol = "_#{trap.fetch('name')}"
    body = labels.fetch(symbol)
    args = trap.fetch('argument_count')
    expected_immediate = (-trap.fetch('number')) & 0xffff_ffff
    require_integrity(body.match?(/move\.l\s+%sp,\s+%a0/),
      "#{symbol} does not capture the original stack pointer")
    require_integrity(body.match?(/move\.l\s+##{expected_immediate},\s+%d0/),
      "#{symbol} does not load its archived syscall number")
    require_integrity(body.lines.count { |line| line.match?(/\btrap\s+#3\b/) } == 1,
      "#{symbol} does not contain exactly one kernel trap")
    argument_loads = body.lines.count { |line| line.match?(/\(\d+,%a0\)/) }
    require_integrity(argument_loads == args,
      "#{symbol} does not load exactly #{args} stack arguments")
    (1..args).each do |index|
      expected_load = /move\.l\s+\(#{index * 4},%a0\),\s+%d#{index}\b/
      require_integrity(body.match?(expected_load),
        "#{symbol} is missing argument #{index} in d#{index}")
    end
    if args == 2
      require_integrity(body.match?(/move\.l\s+%d2,\s+-\(%sp\)/) &&
        body.match?(/move\.l\s+\(%sp\)\+,\s+%d2/),
        "#{symbol} does not preserve d2 around the trap")
    elsif args >= 3
      highest_register = args
      require_integrity(body.match?(/movem\.l\s+%d2-%d#{highest_register},\s+-\(%sp\)/) &&
        body.match?(/movem\.l\s+\(%sp\)\+,\s+%d2-%d#{highest_register}/),
        "#{symbol} does not preserve d2-d#{highest_register} around the trap")
    end
    require_integrity(body.lines.count { |line| line.match?(/\brts\b/) } == 1,
      "#{symbol} must return exactly once")
  end
  true
end

def verify_trap_encoding!(llvm_mc)
  source = ".text\ntrap #3\n"
  stdout, = run_command!([
    llvm_mc, '--triple=m68k-next-nextstep', '-mcpu=M68040', '-show-encoding'
  ], 'LLVM MC raw trap check', stdin_data: source)
  require_integrity(stdout.match?(/trap\s+#3\s+; encoding: \[0x4e,0x43\]/),
    'LLVM MC vector-3 trap bytes differ from the GNU-verified 0x4e43 opcode')
  source
end

def build(options)
  record = verify_staged_inputs!(options)
  tools = record.fetch('tools')
  output_dir = record.fetch('output_dir')
  archive_path = record.fetch('archive_path')
  object_path = File.join(output_dir, 'mach_traps.o')
  preprocessed_path = File.join(output_dir, 'mach_traps.preprocessed.s')
  translated_path = File.join(output_dir, 'mach_traps.translated.s')
  depfile_path = File.join(output_dir, 'mach_traps.d')
  source_root = record.fetch('source_root')
  source_dir = File.join(source_root, 'libc-34.1/libc/mach')
  public_include_dir = File.join(source_root, 'libc-34.1/usr.include')
  mach_root = record.fetch('mach_root')
  sysroot = record.fetch('sysroot')
  FileUtils.mkdir_p(output_dir)

  clang_command = [
    tools.fetch('clang').fetch('path'), "--target=#{MACH_TRAPS_TRIPLE}",
    "--sysroot=#{sysroot}", "-mcpu=#{MACH_TRAPS_CPU}", '-Wno-extra-tokens',
    '-MD', '-E', "-I#{source_dir}", "-I#{public_include_dir}", "-I#{mach_root}",
    *MACH_TRAPS_PROFILE_COPTS.fetch(record.fetch('profile')),
    *MACH_TRAPS_ASSEMBLER_FLAGS,
    '-x', 'assembler-with-cpp', '-MF', depfile_path, '-MT', object_path,
    File.join(source_dir, 'mach_traps.s'), '-o', preprocessed_path
  ]
  _clang_stdout, = run_command!(clang_command, 'Clang mach_traps preprocessing')

  manifest_inputs, traps = parse_manifest(options.fetch(:manifest))
  depfile_paths = parsed_depfile_paths(depfile_path)
  expected_dependencies = manifest_inputs.reject do |entry|
    entry.fetch('path') == MACH_TRAPS_MAKEFILE
  end.map { |entry| record.fetch('resolved_input_paths').fetch(entry.fetch('path')) }.sort
  require_integrity(depfile_paths == expected_dependencies,
    'Clang dependency list differs from the pinned mach_traps assembly inputs')
  dependency_hashes = depfile_paths.to_h do |path|
    [path, Digest::SHA256.file(path).hexdigest]
  end

  translated = translate_preprocessed(File.binread(preprocessed_path))
  validate_translated_stubs!(translated, traps)
  File.binwrite(translated_path, translated)
  verify_trap_encoding!(tools.fetch('llvm_mc').fetch('path'))
  mc_command = [
    tools.fetch('llvm_mc').fetch('path'), "--triple=#{MACH_TRAPS_TRIPLE}",
    "-mcpu=#{MACH_TRAPS_CPU}", '-filetype=obj', translated_path, '-o', object_path
  ]
  _mc_stdout, = run_command!(mc_command, 'LLVM MC mach_traps assembly')
  verify_object!(record, object_path)

  FileUtils.mkdir_p(File.dirname(archive_path))
  FileUtils.rm_f(archive_path)
  ar_command = [tools.fetch('llvm_ar').fetch('path'), 'rcs', archive_path, object_path]
  _ar_stdout, = run_command!(ar_command, 'llvm-ar mach_traps archive')
  member_output, = run_command!([tools.fetch('llvm_ar').fetch('path'), 't', archive_path],
    'llvm-ar member validation')
  members = member_output.lines.map(&:strip).reject(&:empty?)
  require_integrity(members == ['mach_traps.o'],
    "mach_traps archive contains unexpected members: #{members.inspect}")

  inputs_json_path = options.fetch(:inputs_json)
  artifacts = {
    'preprocessed' => preprocessed_path,
    'translated' => translated_path,
    'depfile' => depfile_path,
    'object' => object_path,
    'archive' => archive_path
  }.to_h do |name, path|
    [name, { 'path' => path, 'sha256' => Digest::SHA256.file(path).hexdigest }]
  end
  receipt = {
    'component' => record.fetch('component'),
    'source_release' => record.fetch('source_release'),
    'overlay_git_hash' => record.fetch('overlay_git_hash'),
    'inputs_manifest_sha256' => Digest::SHA256.file(inputs_json_path).hexdigest,
    'source_inputs_sha256' => record.fetch('inputs_sha256'),
    'dependency_inputs_sha256' => dependency_hashes,
    'tools' => tools,
    'profile' => record.fetch('profile'),
    'build_configuration' => record.fetch('build_configuration'),
    'optimization_level' => record.fetch('optimization_level'),
    'commands' => [clang_command, mc_command, ar_command],
    'archive_members' => members,
    'trap_vector_encoding' => 'trap #3 => 0x4e43 (GNU m68k-as oracle)',
    'artifacts' => artifacts
  }
  File.write(File.join(output_dir, 'build-receipt.json'), JSON.pretty_generate(receipt) + "\n")
end

def fail_with(message)
  abort "libc mach_traps adapter: #{message}"
end

options = {}
OptionParser.new do |parser|
  parser.on('--action ACTION') { |value| options[:action] = value }
  parser.on('--source-root PATH') { |value| options[:source_root] = value }
  parser.on('--mach-root PATH') { |value| options[:mach_root] = value }
  parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
  parser.on('--manifest PATH') { |value| options[:manifest] = value }
  parser.on('--inputs-json PATH') { |value| options[:inputs_json] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
  parser.on('--archive-path PATH') { |value| options[:archive_path] = value }
  parser.on('--profile PROFILE') { |value| options[:profile] = value }
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--llvm-mc PATH') { |value| options[:llvm_mc] = value }
  parser.on('--llvm-objdump PATH') { |value| options[:llvm_objdump] = value }
  parser.on('--llvm-nm PATH') { |value| options[:llvm_nm] = value }
  parser.on('--llvm-ar PATH') { |value| options[:llvm_ar] = value }
  parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
  parser.on('--overlay-git-hash HASH') { |value| options[:overlay_git_hash] = value }
  parser.on('--preprocessed PATH') { |value| options[:preprocessed] = value }
  parser.on('--translated PATH') { |value| options[:translated] = value }
end.parse!

begin
  case options[:action]
  when 'translate'
    %i[preprocessed translated].each do |key|
      fail_with("missing --#{key}") unless options[key]
    end
    translated = translate_preprocessed(File.binread(options.fetch(:preprocessed)))
    File.binwrite(options.fetch(:translated), translated)
  when 'stage'
    %i[source_root mach_root sysroot manifest output_dir archive_path clang llvm_mc
       llvm_objdump llvm_nm llvm_ar optimization_level overlay_git_hash].each do |key|
      fail_with("missing --#{key.to_s.tr('_', '-')}") unless options[key]
    end
    stage(options)
  when 'verify-integrity'
    %i[source_root mach_root manifest inputs_json].each do |key|
      fail_with("missing --#{key.to_s.tr('_', '-')}") unless options[key]
    end
    verify_staged_inputs!(options)
  when 'build'
    %i[source_root mach_root manifest inputs_json].each do |key|
      fail_with("missing --#{key.to_s.tr('_', '-')}") unless options[key]
    end
    build(options)
  else
    fail_with("unknown action #{options[:action].inspect}")
  end
rescue UnsupportedMachTrapsStatement, MachTrapsIntegrityError, MachTrapsBuildError => error
  fail_with(error.message)
end
