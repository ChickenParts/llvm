#!/usr/bin/env ruby
# Build and run a bounded DOS startup probe through a real DOS EXEC parent.

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'
require_relative 'startup_contract'

MODELS = %w[tiny small medium compact large].freeze
ENVIRONMENT_PARAGRAPHS = 0x120
ENVIRONMENT_MAX_BYTES = 4096
PROGRAM_PATH_MAX_BYTES = 260
COMMAND_TAIL_MAX_BYTES = 126
CHILD_NAME = 'STARTUPX'
STAGING_NAME = 'STAGINGX'
SAVED_NAME = 'SAVEDXXX'
CHILD_DIRECTORY_COMPONENTS = %w[D0000001 D0000002 D0000003 D0000004
                                D0000005 D0000006 D0000007 D0000008].freeze
CHILD_DOS_DIRECTORY = CHILD_DIRECTORY_COMPONENTS.join('\\').freeze
CHILD_DOS_RELATIVE_DIRECTORY = CHILD_DIRECTORY_COMPONENTS.join('/').freeze
CHILD_DOS_PATH_PREFIX = "A:\\#{CHILD_DOS_DIRECTORY}\\".freeze
CHILD_DOS_PATH_COM = (CHILD_DOS_PATH_PREFIX + "#{CHILD_NAME}.COM").freeze

options = { toolchain: ENV['IA16_TOOLCHAIN'], output: ENV['IA16_OUTPUT'],
            newlib_source: ENV['IA16_NEWLIB_SOURCE'],
            freedos: ENV['FREEDOS_IMAGE'], jobs: 1 }
OptionParser.new do |parser|
  parser.banner = "Usage: #{$PROGRAM_NAME} --toolchain DIR --output DIR --newlib-source DIR --freedos IMAGE"
  parser.on('--toolchain DIR', 'Read-only IA-16 LLVM build') { |value| options[:toolchain] = value }
  parser.on('--output DIR', 'Build output directory') { |value| options[:output] = value }
  parser.on('--newlib-source DIR', 'Isolated IA-16 Newlib source worktree') { |value| options[:newlib_source] = value }
  parser.on('--freedos IMAGE', 'Bootable FreeDOS 1.4 floppy image') { |value| options[:freedos] = value }
  parser.on('--jobs N', Integer, 'Ninja jobs (default: 1)') { |value| options[:jobs] = value }
end.parse!
missing = %i[toolchain output newlib_source freedos] - options.keys.select { |key| options[key] }
abort "missing required values: #{missing.join(', ')}" unless missing.empty?

toolchain = Pathname(options[:toolchain]).realpath
output = Pathname(options[:output]).expand_path
newlib = Pathname(options[:newlib_source]).realpath
freedos = Pathname(options[:freedos]).realpath
source = Pathname(__dir__).realpath
clang = toolchain / 'bin/clang'
ld = toolchain / 'bin/ld.lld'
nasm = ENV.fetch('NASM', 'nasm')
mcopy = ENV.fetch('MCOPY', 'mcopy')
mmd = ENV.fetch('MMD', 'mmd')
qemu = ENV.fetch('QEMU', 'qemu-system-i386')
resource_path, resource_status = Open3.capture2(clang.to_s, '-print-resource-dir')
abort 'clang did not report a resource directory' unless resource_status.success?
resource = Pathname(resource_path.strip).realpath
abort "missing FreeDOS image #{freedos}" unless freedos.file?
abort "missing compiler #{clang}" unless clang.file?
abort "missing linker #{ld}" unless ld.file?
abort "missing Newlib CRT source #{newlib / 'libgloss/ia16/dos-models-crt0.S'}" unless
  (newlib / 'libgloss/ia16/dos-models-crt0.S').file?
abort 'jobs must be positive' unless options[:jobs].positive?
abort 'long DOS child pathname fixture must be 87 bytes before NUL' unless CHILD_DOS_PATH_COM.bytesize == 87

output.mkpath
build = output / 'startup-runtime'
build.mkpath
manifest = {
  'status' => 'running',
  'contract' => {
    'environment_max_bytes' => IA16DOSStartup::ENVIRONMENT_MAX_BYTES,
    'environment_max_entries' => IA16DOSStartup::ENVIRONMENT_MAX_ENTRIES,
    'program_path_max_bytes' => IA16DOSStartup::PROGRAM_PATH_MAX_BYTES,
    'command_tail_max_bytes' => IA16DOSStartup::COMMAND_TAIL_MAX_BYTES,
    'argument_count_max_including_argv0' => IA16DOSStartup::ARGUMENT_COUNT_MAX,
    'default_stack_reserve_bytes' => IA16DOSStartup::DEFAULT_STACK_RESERVE,
    'entry_stack_minimum_bytes' => IA16DOSStartup::ENTRY_STACK_MINIMUM
  },
  'freedos_image_sha256' => Digest::SHA256.file(freedos).hexdigest,
  'models' => {},
  'commands' => []
}

def command!(manifest, output, name, *argv)
  stdout, stderr, status = Open3.capture3(*argv.map(&:to_s))
  log = Pathname(output) / "#{name}.log"
  File.write(log, "$ #{Shellwords.join(argv.map(&:to_s))}\n#{stdout}#{stderr}\n[exit #{status.exitstatus.inspect}]\n")
  manifest['commands'] << { 'name' => name, 'argv' => argv.map(&:to_s),
                            'exit' => status.exitstatus, 'log' => log.to_s }
  File.write(Pathname(output) / 'manifest.json', JSON.pretty_generate(manifest) + "\n")
  abort "#{name} failed with #{status.exitstatus.inspect}; see #{log}" unless status.success?
  [stdout, stderr]
end

def git_toplevel(path)
  stdout, status = Open3.capture2('git', '-C', path.to_s, 'rev-parse', '--show-toplevel')
  abort "cannot find Git root for #{path}" unless status.success?
  Pathname(stdout.strip)
end

def git_revision(path)
  stdout, status = Open3.capture2('git', '-C', path.to_s, 'rev-parse', 'HEAD')
  abort "cannot read Git revision for #{path}" unless status.success?
  stdout.strip
end

def source_hashes(root, paths)
  paths.to_h do |relative_path|
    path = Pathname(root) / relative_path
    abort "missing validation source #{path}" unless path.file?
    [relative_path, Digest::SHA256.file(path).hexdigest]
  end
end

def version_output(*argv)
  stdout, stderr, status = Open3.capture3(*argv.map(&:to_s))
  abort "cannot get tool version: #{argv.join(' ')}" unless status.success?
  (stdout.empty? ? stderr : stdout).lines.first.to_s.strip
end

def tool_artifact(command, *version_args)
  candidate = Pathname(command)
  if candidate.absolute?
    path = candidate.realpath
  else
    stdout, status = Open3.capture2('which', command)
    abort "cannot locate tool #{command}" unless status.success?
    path = Pathname(stdout.strip).realpath
  end
  { 'version' => version_output(command, *version_args),
    'sha256' => Digest::SHA256.file(path).hexdigest }
end

llvm_root = git_toplevel(source)
newlib_root = git_toplevel(newlib)
manifest['inputs'] = {
  'llvm_revision' => git_revision(llvm_root),
  'newlib_revision' => git_revision(newlib_root),
  'toolchain' => {
    'clang' => tool_artifact(clang, '--version'),
    'ld_lld' => tool_artifact(ld, '--version')
  },
  'qualification_tools' => {
    'ruby' => tool_artifact(RbConfig.ruby, '--version'),
    'ninja' => tool_artifact('ninja', '--version'),
    'nasm' => tool_artifact(nasm, '-v'),
    'mcopy' => tool_artifact(mcopy, '-V'),
    'mmd' => tool_artifact(mmd, '-V'),
    'qemu' => tool_artifact(qemu, '--version')
  },
  'llvm_test_sources_sha256' => source_hashes(source, %w[
    build.ninja exec-parent.asm path-boundary-entry.S probe.c run.rb startup_contract.rb test_contract.rb README.md
  ]),
  'newlib_runtime_sources_sha256' => source_hashes(newlib, %w[
    libgloss/ia16/dos-models-crt0.S
    libgloss/ia16/dos-clang-mz.ld.in
    libgloss/ia16/dos-mt.ld.in
    libgloss/ia16/tests/dos-startup/test.rb
    libgloss/ia16/tests/dos-startup/low-memory-parent.asm
    libgloss/ia16/tools/generate-dos-clang-mz.rb
  ])
}
File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")

kernel_copy = output / 'freedos-kernel.sys'
command!(manifest, output, 'extract-freedos-kernel', mcopy, '-o', '-i', freedos,
         '::KERNEL.SYS', kernel_copy)
manifest['freedos_kernel_sha256'] = Digest::SHA256.file(kernel_copy).hexdigest
File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")

def ninja_escape(path)
  path.to_s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def align_up(value, boundary)
  (value + boundary - 1) & -boundary
end

def maximum_environment
  entries = Array.new(127, 'A=1'.b) << ('X='.b + ('A'.b * 3584))
  block = entries.join("\0".b) + "\0\0".b
  block
end

def with_program_path(environment, path)
  environment + [1].pack('v') + path.b + "\0".b
end

def maximum_tail
  body = ('x '.b * 62) + 'xx'.b
  raise 'maximum PSP tail fixture has wrong size' unless body.bytesize == COMMAND_TAIL_MAX_BYTES
  [body.bytesize].pack('C') + body + "\r".b
end

def c_string_literal(value)
  escaped = value.each_char.map do |character|
    character == '\\' ? '\\\\' : character
  end.join
  "\"#{escaped}\""
end

def nasm_path_entry(label, value)
  "#{label}: db #{(value.bytes + [0]).join(', ')}"
end

def map_symbol_offset(map_path, symbol)
  line = File.readlines(map_path).find { |candidate| candidate.split.last == symbol }
  abort "link map lacks #{symbol}: #{map_path}" unless line
  Integer(line.split.first, 16)
end

def mcopy!(manifest, output, mcopy, disk, host_file, dos_name, label)
  command!(manifest, output, label, mcopy, '-o', '-i', disk.to_s,
           host_file.to_s, "::#{dos_name}")
end

def run_guest(manifest, output, qemu, disk, model)
  run_guest_lane(manifest, output, qemu, disk, model, 'exec')
end

def run_guest_lane(manifest, output, qemu, disk, model, lane,
                   expected_output: "STARTUP-PASS\r\n")
  guest_key = lane == 'exec' ? model : "#{model}-#{lane}"
  guest_root = Pathname(output) / 'guests' / guest_key
  guest_root.mkpath
  debug_log = guest_root / 'debugcon.log'
  qemu_log = guest_root / 'qemu.log'
  ownership_path = guest_root / 'ownership.json'
  command = [qemu, '-machine', 'pc', '-m', '16', '-display', 'none',
             '-monitor', 'none', '-serial', 'none', '-no-reboot',
             '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
             '-debugcon', "file:#{debug_log}", '-global', 'isa-debugcon.iobase=0xe9',
             '-drive', "file=#{disk},format=raw,if=floppy", '-boot', 'order=a']
  pid = Process.spawn(*command, out: qemu_log.to_s, err: [:child, :out])
  ownership = { 'state' => 'running', 'pid' => pid, 'model' => model,
                'lane' => lane,
                'image' => disk.to_s, 'command' => command }
  File.write(ownership_path, JSON.pretty_generate(ownership) + "\n")
  _waited_pid, status = Process.wait2(pid)
  output_text = debug_log.file? ? File.binread(debug_log) : ''
  qemu_code = status.exitstatus
  ownership['state'] = qemu_code == 33 ? 'passed' : 'exited'
  ownership['exit_status'] = qemu_code
  ownership['guest_output_bytes'] = output_text.bytes
  ownership['guest_output_ascii'] = output_text.bytes.map do |byte|
    byte.between?(0x20, 0x7e) ? byte.chr : format('\\x%02x', byte)
  end.join
  File.write(ownership_path, JSON.pretty_generate(ownership) + "\n")
  File.write(qemu_log, "$ #{Shellwords.join(command)}\n#{File.read(qemu_log)}\n[exit #{qemu_code.inspect}]\n")
  guest_key = lane == 'exec' ? 'guest' : "#{lane.tr('-', '_')}_guest"
  manifest['models'][model][guest_key] = ownership

  host_processes = IO.popen(['ps', '-eo', 'pid=,args='], &:read)
  lingering = host_processes.lines.find do |line|
    line.include?(disk.to_s) && line.include?('qemu-system-i386')
  end
  abort "guest #{model} (pid #{pid}) remains in host process list: #{lingering}" if lingering
  abort "#{model} guest exited #{qemu_code.inspect}; output #{output_text.inspect}; see #{qemu_log}" unless
    qemu_code == 33 && output_text.include?(expected_output)

  puts "PASS #{model} #{lane}: headless FreeDOS guest PID #{pid} exited and cleaned up"
end

require File.join(newlib, 'libgloss/ia16/tools/generate-dos-clang-mz')
linker_template = newlib / 'libgloss/ia16/dos-clang-mz.ld.in'
tiny_template = newlib / 'libgloss/ia16/dos-mt.ld.in'
tiny_script, tiny_error, tiny_status = Open3.capture3('sh', tiny_template.to_s,
                                                       '-nostdlib', '-mclang-runtime')
abort "tiny linker script generation failed: #{tiny_error}" unless tiny_status.success?
File.write(build / 'tiny.ld', tiny_script)

env_block = maximum_environment
tail = maximum_tail
ordinary_body = 'one "two words" a\\"b'.b
ordinary_psp_tail = [ordinary_body.bytesize].pack('C') + ordinary_body + "\r".b
maximum_psp_tail = tail

graph = [
  'ninja_required_version = 1.3',
  "clang = #{ninja_escape(clang)}",
  "ld = #{ninja_escape(ld)}",
  "newlib = #{ninja_escape(newlib)}",
  "include_path = #{ninja_escape(newlib / 'newlib/libc/include')}",
  "resource = #{ninja_escape(resource / 'include')}",
  "runtime_source = #{ninja_escape(source)}",
  "out = #{ninja_escape(build)}",
  'rule startup_cc',
  '  command = $clang --target=ia16-pc-msdos -march=8086 -mmemory-model=$model -Os -femulated-tls -ffreestanding -fno-builtin -fno-stack-protector -nostdinc -I$newlib/libgloss/ia16 -I$include_path -isystem $resource -D$model_macro -MMD -MF $out.d -c $in -o $out',
  '  depfile = $out.d',
  '  deps = gcc',
  '  description = AS $out',
  'rule boundary_entry_cc',
  '  command = $clang --target=ia16-pc-msdos -march=8086 -mmemory-model=$model -DIA16_TEST_PATH_VISIBLE_BYTES=$visible_bytes -MMD -MF $out.d -c $in -o $out',
  '  depfile = $out.d',
  '  deps = gcc',
  '  description = AS $out',
  'rule probe_cc',
  '  command = $clang --target=ia16-pc-msdos -march=8086 -mmemory-model=$model -Oz -femulated-tls -ffreestanding -fno-builtin -fno-stack-protector -nostdinc $probe_flags -include $expected_path_header -MMD -MF $out.d -c $in -o $out',
  '  depfile = $out.d',
  '  deps = gcc',
  '  description = CC $out',
  'rule link_probe',
  '  command = $ld -m elf_ia16 --oformat=$format -T $config -T $script -T $assert -Map=$map $entry_flag $in -o $out',
  '  description = LINK $out',
  'rule link_low_memory_probe',
  '  command = $ld -m elf_ia16 --oformat=binary --defsym=__ia16_startup_stack_floor=0xe000 -T $script -T $assert -Map=$map $in -o $out',
  '  description = LINK $out'
]

profiles = {}
MODELS.each do |model|
  extension = model == 'tiny' ? 'COM' : 'EXE'
  child_path = CHILD_DOS_PATH_PREFIX + "#{CHILD_NAME}.#{extension}"
  accounting_environment = with_program_path(env_block, child_path)
  account = IA16DOSStartup.account(model: model.to_sym, environment: accounting_environment,
                                  dos_major: 7, psp_command_tail: maximum_psp_tail)
  alignment = model == 'tiny' ? 8 : 16
  reserve = IA16DOSStartup::DEFAULT_STACK_RESERVE +
    ((-account.required_stack_bytes) % alignment)
  required = account.startup_stack_bytes + reserve
  top = model == 'tiny' ? 0xfffe : IA16DOSStartup::SEGMENT_BYTES
  floor = top - required
  abort "#{model} computed an invalid exact stack floor" unless floor.positive? && floor <= 0xffff

  boundary_path = 'P'.b * (PROGRAM_PATH_MAX_BYTES - 1)
  boundary_environment = with_program_path(env_block, boundary_path)
  boundary_account = IA16DOSStartup.account(model: model.to_sym,
                                             environment: boundary_environment,
                                             dos_major: 7,
                                             psp_command_tail: maximum_psp_tail)
  boundary_reserve = IA16DOSStartup::DEFAULT_STACK_RESERVE +
    ((-boundary_account.required_stack_bytes) % alignment)
  boundary_required = boundary_account.startup_stack_bytes + boundary_reserve
  boundary_floor = top - boundary_required
  abort "#{model} computed an invalid 260-byte path stack floor" unless
    boundary_floor.positive? && boundary_floor <= 0xffff

  profile_root = build / model
  profile_root.mkpath
  expected_path_header = profile_root / 'expected-program-path.h'
  File.write(expected_path_header,
             "#define IA16_EXPECTED_PROGRAM_PATH #{c_string_literal(child_path)}\n")
  File.write(profile_root / 'exec-paths.inc', [
    nasm_path_entry('startup_name', child_path),
    nasm_path_entry('staging_name', CHILD_DOS_PATH_PREFIX + "#{STAGING_NAME}.#{extension}"),
    nasm_path_entry('saved_name', CHILD_DOS_PATH_PREFIX + "#{SAVED_NAME}.#{extension}")
  ].join("\n") + "\n")
  boundary_expected_path_header = profile_root / 'boundary-expected-program-path.h'
  File.write(boundary_expected_path_header,
             "#define IA16_EXPECTED_PROGRAM_PATH #{c_string_literal(boundary_path)}\n")
  script = profile_root / 'linker.ld'
  if model == 'tiny'
    FileUtils.cp(build / 'tiny.ld', script)
    format = 'binary'
    image_extension = 'COM'
    data_segment = 0
    load_delta = 0
  else
    File.write(script, IA16ClangSysroot.dos_clang_mz_script(File.read(linker_template)))
    format = 'mz'
    image_extension = 'EXE'
    data_segment = nil
    load_delta = 0x10
  end

  exact_config = profile_root / 'exact-config.ld'
  over_config = profile_root / 'over-config.ld'
  default_config = profile_root / 'default-config.ld'
  File.write(exact_config, "__ia16_startup_stack_floor = #{floor};\n__ia16_startup_stack_reserve = #{reserve};\n")
  File.write(over_config, "__ia16_startup_stack_floor = #{floor};\n__ia16_startup_stack_reserve = #{reserve + 1};\n")
  File.write(default_config, "/* use the linker-provided startup stack defaults */\n")
  exact_assert = profile_root / 'exact-assert.ld'
  over_assert = profile_root / 'over-assert.ld'
  default_assert = profile_root / 'default-assert.ld'
  File.write(exact_assert, "ASSERT(__ia16_startup_stack_floor == #{floor}, \"exact floor mismatch\")\nASSERT(__ia16_startup_stack_reserve == #{reserve}, \"exact reserve mismatch\")\n")
  File.write(over_assert, "ASSERT(__ia16_startup_stack_floor == #{floor}, \"over floor mismatch\")\nASSERT(__ia16_startup_stack_reserve == #{reserve + 1}, \"over reserve mismatch\")\n")
  default_floor_symbol = model == 'tiny' ? '__heap_end_minimum' : '__stack_start'
  default_top = model == 'tiny' ? 0xfffe : 0
  File.write(default_assert, [
    "ASSERT(__ia16_startup_stack_floor == #{default_floor_symbol}, \"default floor source mismatch\")",
    'ASSERT(__ia16_startup_stack_reserve == 0x400, "default reserve mismatch")',
    "ASSERT(__ia16_startup_stack_top == #{default_top}, \"default stack top mismatch\")"
  ].join("\n") + "\n")

  boundary_config = profile_root / 'path-boundary-config.ld'
  boundary_assert = profile_root / 'path-boundary-assert.ld'
  boundary_entry_address = model == 'tiny' ? 0x100 : 0
  File.write(boundary_config,
             "__ia16_startup_stack_floor = #{boundary_floor};\n__ia16_startup_stack_reserve = #{boundary_reserve};\n")
  File.write(boundary_assert, [
    "ASSERT(__ia16_startup_stack_floor == #{boundary_floor}, \"260-byte path floor mismatch\")",
    "ASSERT(__ia16_startup_stack_reserve == #{boundary_reserve}, \"260-byte path reserve mismatch\")",
    "ASSERT(__ia16_startup_path_boundary_entry == #{boundary_entry_address}, \"path shim is not first in the load image\")"
  ].join("\n") + "\n")

  startup = profile_root / 'dos-c0.o'
  probe = profile_root / 'probe.o'
  boundary_probe = profile_root / 'boundary-probe.o'
  boundary_entry_exact = profile_root / 'path-boundary-exact-entry.o'
  boundary_entry_over = profile_root / 'path-boundary-over-entry.o'
  graph << "build #{ninja_escape(startup)}: startup_cc #{ninja_escape(newlib / 'libgloss/ia16/dos-models-crt0.S')} | #{ninja_escape(clang)}"
  graph << "  model = #{model}"
  graph << "  model_macro = #{model.upcase}"
  graph << "build #{ninja_escape(probe)}: probe_cc #{ninja_escape(source / 'probe.c')} | #{ninja_escape(clang)} #{ninja_escape(expected_path_header)}"
  graph << "  model = #{model}"
  graph << "  expected_path_header = #{ninja_escape(expected_path_header)}"
  graph << "build #{ninja_escape(boundary_probe)}: probe_cc #{ninja_escape(source / 'probe.c')} | #{ninja_escape(clang)} #{ninja_escape(boundary_expected_path_header)}"
  graph << "  model = #{model}"
  graph << '  probe_flags = -DIA16_STARTUP_PATH_BOUNDARY_PROBE=1'
  graph << "  expected_path_header = #{ninja_escape(boundary_expected_path_header)}"
  [ [boundary_entry_exact, PROGRAM_PATH_MAX_BYTES - 1],
    [boundary_entry_over, PROGRAM_PATH_MAX_BYTES] ].each do |entry_object, visible_bytes|
    graph << "build #{ninja_escape(entry_object)}: boundary_entry_cc #{ninja_escape(source / 'path-boundary-entry.S')} | #{ninja_escape(clang)}"
    graph << "  model = #{model}"
    graph << "  visible_bytes = #{visible_bytes}"
  end
  %w[default exact over].each do |variant|
    config = { 'default' => default_config, 'exact' => exact_config,
               'over' => over_config }.fetch(variant)
    assertion = { 'default' => default_assert, 'exact' => exact_assert,
                  'over' => over_assert }.fetch(variant)
    executable = profile_root / "#{variant}.#{image_extension.downcase}"
    map_path = profile_root / "#{variant}.map"
    graph << "build #{ninja_escape(executable)}: link_probe #{ninja_escape(startup)} #{ninja_escape(probe)} | #{ninja_escape(script)} #{ninja_escape(config)} #{ninja_escape(assertion)}"
    graph << "  format = #{format}"
    graph << "  config = #{ninja_escape(config)}"
    graph << "  script = #{ninja_escape(script)}"
    graph << "  assert = #{ninja_escape(assertion)}"
    graph << "  map = #{ninja_escape(map_path)}"
  end
  [ ['path-exact', boundary_entry_exact], ['path-over', boundary_entry_over] ].each do |variant, entry_object|
    executable = profile_root / "#{variant}.#{image_extension.downcase}"
    map_path = profile_root / "#{variant}.map"
    graph << "build #{ninja_escape(executable)}: link_probe #{ninja_escape(entry_object)} #{ninja_escape(startup)} #{ninja_escape(boundary_probe)} | #{ninja_escape(script)} #{ninja_escape(boundary_config)} #{ninja_escape(boundary_assert)}"
    graph << "  format = #{format}"
    graph << "  config = #{ninja_escape(boundary_config)}"
    graph << "  script = #{ninja_escape(script)}"
    graph << "  assert = #{ninja_escape(boundary_assert)}"
    graph << "  map = #{ninja_escape(map_path)}"
    graph << "  entry_flag = -e __ia16_startup_path_boundary_entry"
  end
  variants = %w[default exact over path-exact path-over]
  if model == 'tiny'
    low_memory_assert = profile_root / 'low-memory-assert.ld'
    File.write(low_memory_assert,
               "ASSERT(__ia16_startup_stack_floor == 0xe000, \"low-memory stack floor mismatch\")\n")
    low_memory_image = profile_root / 'low-memory.com'
    low_memory_map = profile_root / 'low-memory.map'
    graph << "build #{ninja_escape(low_memory_image)}: link_low_memory_probe #{ninja_escape(startup)} #{ninja_escape(probe)} | #{ninja_escape(script)} #{ninja_escape(low_memory_assert)}"
    graph << "  script = #{ninja_escape(script)}"
    graph << "  assert = #{ninja_escape(low_memory_assert)}"
    graph << "  map = #{ninja_escape(low_memory_map)}"
    variants << 'low-memory'
  end
  graph << "build #{ninja_escape(profile_root / 'profiles')} : phony #{variants.map { |variant| ninja_escape(profile_root / "#{variant}.#{image_extension.downcase}") }.join(' ')}"
  profiles[model] = {
    'environment_entries' => account.environment_entries,
    'environment_bytes' => account.environment_bytes,
    'program_path_bytes' => account.program_path_bytes,
    'program_path' => child_path,
    'argc' => account.argc,
    'argument_scratch_bytes' => account.argument_scratch_bytes,
    'startup_stack_bytes' => account.startup_stack_bytes,
    'reserve_bytes' => reserve,
    'one_byte_larger_reserve_bytes' => reserve + 1,
    'required_stack_bytes' => required,
    'default_stack_floor_symbol' => default_floor_symbol,
    'default_stack_reserve_bytes' => 0x400,
    'default_stack_top' => default_top,
    'stack_top' => top == 65_536 ? 0 : top,
    'stack_floor' => floor,
    'path_boundary' => {
      'visible_path_bytes' => PROGRAM_PATH_MAX_BYTES - 1,
      'stored_path_bytes' => PROGRAM_PATH_MAX_BYTES,
      'one_past_visible_path_bytes' => PROGRAM_PATH_MAX_BYTES,
      'one_past_stored_path_bytes' => PROGRAM_PATH_MAX_BYTES + 1,
      'path_value' => boundary_path,
      'environment_entries' => boundary_account.environment_entries,
      'environment_bytes' => boundary_account.environment_bytes,
      'startup_stack_bytes' => boundary_account.startup_stack_bytes,
      'reserve_bytes' => boundary_reserve,
      'required_stack_bytes' => boundary_required,
      'stack_floor' => boundary_floor,
      'entry_address' => boundary_entry_address,
      'entry_symbol' => '__ia16_startup_path_boundary_entry'
    },
    'data_segment' => data_segment,
    'load_segment_delta' => load_delta,
    'format' => format,
    'image_extension' => image_extension,
    'build_dir' => profile_root.to_s
  }
  if model == 'tiny'
    profiles[model]['low_memory'] = {
      'stack_floor' => 0xe000,
      'stack_reserve_bytes' => IA16DOSStartup::DEFAULT_STACK_RESERVE,
      'image' => (profile_root / 'low-memory.com').to_s,
      'link_map' => (profile_root / 'low-memory.map').to_s
    }
  end
  manifest['models'][model] = profiles.fetch(model)
end
graph << "build build-startup-profiles: phony #{MODELS.map { |model| ninja_escape(build / model / 'profiles') }.join(' ')}"
graph << 'default build-startup-profiles'
build_ninja = build / 'build.ninja'
File.write(build_ninja, graph.join("\n") + "\n")
command!(manifest, build, 'ninja-build-startup-profiles', 'ninja', '-f', build_ninja.to_s,
         '-j', options[:jobs].to_s, 'build-startup-profiles')

# Load exact map symbols and MZ stack selectors into the manifest.
MODELS.each do |model|
  profile = profiles.fetch(model)
  model_dir = Pathname(profile.fetch('build_dir'))
  exact_extension = profile.fetch('image_extension').downcase
  exact_map = model_dir / "exact.map"
  boundary_map = model_dir / 'path-exact.map'
  bss_offset = map_symbol_offset(exact_map, 'ia16_startup_bss_probe')
  profile['bss_offset'] = bss_offset
  boundary_bss_offset = map_symbol_offset(boundary_map, 'ia16_startup_bss_probe')
  boundary_entry_offset = map_symbol_offset(boundary_map,
                                             '__ia16_startup_path_boundary_entry')
  boundary_entry_address = profile.fetch('path_boundary').fetch('entry_address')
  abort "#{model} path shim is not first in the load image" unless
    boundary_entry_offset == boundary_entry_address
  profile['path_boundary']['bss_offset'] = boundary_bss_offset
  profile['path_boundary']['load_segment_delta'] = profile.fetch('load_segment_delta')
  profile['path_boundary']['default_stack_floor_symbol'] =
    profile.fetch('default_stack_floor_symbol')
  if model == 'tiny'
    profile['data_segment'] = 0
    profile['path_boundary']['data_segment'] = 0
  else
    header = File.binread(model_dir / "exact.#{exact_extension}")
    abort "#{model} exact image has no MZ signature" unless header.byteslice(0, 2) == 'MZ'
    init_ss = header.byteslice(14, 2).unpack1('v')
    init_sp = header.byteslice(16, 2).unpack1('v')
    abort "#{model} MZ image must encode its 64KB stack top as SP=0" unless init_sp.zero?
    profile['data_segment'] = init_ss
    profile['mz_initial_ss'] = init_ss
    profile['mz_initial_sp'] = init_sp
    boundary_header = File.binread(model_dir / "path-exact.#{exact_extension}")
    abort "#{model} path-exact image has no MZ signature" unless
      boundary_header.byteslice(0, 2) == 'MZ'
    boundary_ss = boundary_header.byteslice(14, 2).unpack1('v')
    boundary_sp = boundary_header.byteslice(16, 2).unpack1('v')
    boundary_ip = boundary_header.byteslice(20, 2).unpack1('v')
    boundary_cs = boundary_header.byteslice(22, 2).unpack1('v')
    abort "#{model} path image must encode its stack top as SP=0" unless boundary_sp.zero?
    abort "#{model} MZ entry does not target the test shim" unless
      boundary_ip + boundary_cs * 16 == boundary_entry_offset
    profile['path_boundary']['data_segment'] = boundary_ss
    profile['path_boundary']['mz_initial_ss'] = boundary_ss
    profile['path_boundary']['mz_initial_sp'] = boundary_sp
    profile['path_boundary']['mz_entry_ip'] = boundary_ip
    profile['path_boundary']['mz_entry_cs'] = boundary_cs
  end
  profile['path_boundary']['entry_offset'] = boundary_entry_offset
  profile['path_boundary']['path_over_entry_offset'] =
    map_symbol_offset(model_dir / 'path-over.map', '__ia16_startup_path_boundary_entry')
  abort "#{model} one-past shim entry address changed" unless
    profile['path_boundary']['path_over_entry_offset'] == boundary_entry_address
  profile['artifacts'] = {
    'startup_object_sha256' => Digest::SHA256.file(model_dir / 'dos-c0.o').hexdigest,
    'probe_object_sha256' => Digest::SHA256.file(model_dir / 'probe.o').hexdigest,
    'linker_script_sha256' => Digest::SHA256.file(model_dir / 'linker.ld').hexdigest,
    'expected_path_header_sha256' => Digest::SHA256.file(model_dir / 'expected-program-path.h').hexdigest,
    'exec_path_include_sha256' => Digest::SHA256.file(model_dir / 'exec-paths.inc').hexdigest,
    'exact_config_sha256' => Digest::SHA256.file(model_dir / 'exact-config.ld').hexdigest,
    'over_config_sha256' => Digest::SHA256.file(model_dir / 'over-config.ld').hexdigest,
    'default_config_sha256' => Digest::SHA256.file(model_dir / 'default-config.ld').hexdigest,
    'default_assert_sha256' => Digest::SHA256.file(model_dir / 'default-assert.ld').hexdigest,
    'default_image_sha256' => Digest::SHA256.file(model_dir / "default.#{exact_extension}").hexdigest,
    'default_link_map_sha256' => Digest::SHA256.file(model_dir / 'default.map').hexdigest,
    'exact_image_sha256' => Digest::SHA256.file(model_dir / "exact.#{exact_extension}").hexdigest,
    'over_image_sha256' => Digest::SHA256.file(model_dir / "over.#{exact_extension}").hexdigest,
    'exact_link_map_sha256' => Digest::SHA256.file(exact_map).hexdigest,
    'over_link_map_sha256' => Digest::SHA256.file(model_dir / 'over.map').hexdigest,
    'boundary_probe_object_sha256' => Digest::SHA256.file(model_dir / 'boundary-probe.o').hexdigest,
    'boundary_expected_path_header_sha256' => Digest::SHA256.file(model_dir / 'boundary-expected-program-path.h').hexdigest,
    'boundary_entry_exact_object_sha256' => Digest::SHA256.file(model_dir / 'path-boundary-exact-entry.o').hexdigest,
    'boundary_entry_over_object_sha256' => Digest::SHA256.file(model_dir / 'path-boundary-over-entry.o').hexdigest,
    'boundary_config_sha256' => Digest::SHA256.file(model_dir / 'path-boundary-config.ld').hexdigest,
    'boundary_assert_sha256' => Digest::SHA256.file(model_dir / 'path-boundary-assert.ld').hexdigest,
    'boundary_exact_image_sha256' => Digest::SHA256.file(model_dir / "path-exact.#{exact_extension}").hexdigest,
    'boundary_over_image_sha256' => Digest::SHA256.file(model_dir / "path-over.#{exact_extension}").hexdigest,
    'boundary_exact_link_map_sha256' => Digest::SHA256.file(model_dir / 'path-exact.map').hexdigest,
    'boundary_over_link_map_sha256' => Digest::SHA256.file(model_dir / 'path-over.map').hexdigest
  }
  if model == 'tiny'
    profile['low_memory']['image_sha256'] =
      Digest::SHA256.file(model_dir / 'low-memory.com').hexdigest
    profile['low_memory']['link_map_sha256'] =
      Digest::SHA256.file(model_dir / 'low-memory.map').hexdigest
    profile['low_memory']['assert_sha256'] =
      Digest::SHA256.file(model_dir / 'low-memory-assert.ld').hexdigest
  end
  manifest['models'][model] = profile
end
File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")

# Check the Ruby reference and Newlib source ordering/linker contract in the
# same named acceptance run that builds and executes the five real profiles.
command!(manifest, output, 'ruby-contract', RbConfig.ruby,
         source / 'test_contract.rb')
command!(manifest, output, 'newlib-startup-source', RbConfig.ruby,
         newlib / 'libgloss/ia16/tests/dos-startup/test.rb')

MODELS.each do |model|
  profile = profiles.fetch(model)
  model_dir = Pathname(profile.fetch('build_dir'))
  extension = profile.fetch('image_extension')
  parent = model_dir / 'parent.com'
  nasm_args = [nasm, '-f', 'bin', "-DCHILD_DATA_SEG=#{profile.fetch('data_segment')}",
               "-DCHILD_LOAD_DELTA=#{profile.fetch('load_segment_delta')}",
               "-DCHILD_BSS_OFFSET=#{profile.fetch('bss_offset')}",
               "-DCHILD_STACK_FLOOR=#{profile.fetch('stack_floor')}"]
  nasm_args << '-DTINY_PROFILE=1' if model == 'tiny'
  nasm_args << "-I#{model_dir}/"
  nasm_args.concat([source / 'exec-parent.asm', '-o', parent])
  command!(manifest, model_dir, 'assemble-exec-parent', *nasm_args)
  profile['artifacts']['exec_parent_com_sha256'] = Digest::SHA256.file(parent).hexdigest

  guest_dir = build / 'guests' / model
  guest_dir.mkpath
  disk = guest_dir / 'freedos.img'
  FileUtils.cp(freedos, disk)
  autoexec = guest_dir / 'FDAUTO.BAT'
  parent_name = 'STARTUPP.COM'
  File.binwrite(autoexec, "@ECHO OFF\r\n#{parent_name}\r\n")
  dos_directory = ''
  CHILD_DIRECTORY_COMPONENTS.each_with_index do |component, index|
    dos_directory = dos_directory.empty? ? component : "#{dos_directory}/#{component}"
    command!(manifest, model_dir, "create-child-directory-#{index + 1}", mmd,
             '-i', disk.to_s, "::#{dos_directory}")
  end
  mcopy!(manifest, model_dir, mcopy, disk, parent, parent_name, 'install-parent')
  exact = model_dir / "exact.#{extension.downcase}"
  over = model_dir / "over.#{extension.downcase}"
  mcopy!(manifest, model_dir, mcopy, disk, exact,
         "#{CHILD_DOS_RELATIVE_DIRECTORY}/#{CHILD_NAME}.#{extension}", 'install-exact-child')
  mcopy!(manifest, model_dir, mcopy, disk, over,
         "#{CHILD_DOS_RELATIVE_DIRECTORY}/#{STAGING_NAME}.#{extension}", 'install-over-child')
  mcopy!(manifest, model_dir, mcopy, disk, autoexec, 'FDAUTO.BAT', 'install-autoexec')
  profile['disk_sha256'] = Digest::SHA256.file(disk).hexdigest
  manifest['models'][model] = profile
  File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")
  run_guest(manifest, output, qemu, disk, model)
  File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")

  boundary_parent = model_dir / 'path-boundary-parent.com'
  boundary_profile = profile.fetch('path_boundary')
  boundary_nasm_args = [nasm, '-f', 'bin', '-DPATH_BOUNDARY_ONLY=1',
                        "-DCHILD_DATA_SEG=#{boundary_profile.fetch('data_segment')}",
                        "-DCHILD_LOAD_DELTA=#{boundary_profile.fetch('load_segment_delta')}",
                        "-DCHILD_BSS_OFFSET=#{boundary_profile.fetch('bss_offset')}",
                        "-DCHILD_STACK_FLOOR=#{boundary_profile.fetch('stack_floor')}"
  ]
  boundary_nasm_args << '-DTINY_PROFILE=1' if model == 'tiny'
  boundary_nasm_args << "-I#{model_dir}/"
  boundary_nasm_args.concat([source / 'exec-parent.asm', '-o', boundary_parent])
  command!(manifest, model_dir, 'assemble-path-boundary-parent', *boundary_nasm_args)
  profile['artifacts']['path_boundary_parent_com_sha256'] =
    Digest::SHA256.file(boundary_parent).hexdigest

  boundary_guest_dir = build / 'guests' / "#{model}-path-boundary"
  boundary_guest_dir.mkpath
  boundary_disk = boundary_guest_dir / 'freedos.img'
  FileUtils.cp(freedos, boundary_disk)
  boundary_autoexec = boundary_guest_dir / 'FDAUTO.BAT'
  File.binwrite(boundary_autoexec, "@ECHO OFF\r\n#{parent_name}\r\n")
  dos_directory = ''
  CHILD_DIRECTORY_COMPONENTS.each_with_index do |component, index|
    dos_directory = dos_directory.empty? ? component : "#{dos_directory}/#{component}"
    command!(manifest, model_dir, "create-boundary-child-directory-#{index + 1}", mmd,
             '-i', boundary_disk.to_s, "::#{dos_directory}")
  end
  mcopy!(manifest, model_dir, mcopy, boundary_disk, boundary_parent,
         parent_name, 'install-path-boundary-parent')
  path_exact = model_dir / "path-exact.#{extension.downcase}"
  path_over = model_dir / "path-over.#{extension.downcase}"
  mcopy!(manifest, model_dir, mcopy, boundary_disk, path_exact,
         "#{CHILD_DOS_RELATIVE_DIRECTORY}/#{CHILD_NAME}.#{extension}",
         'install-path-boundary-exact-child')
  mcopy!(manifest, model_dir, mcopy, boundary_disk, path_over,
         "#{CHILD_DOS_RELATIVE_DIRECTORY}/#{STAGING_NAME}.#{extension}",
         'install-path-boundary-over-child')
  mcopy!(manifest, model_dir, mcopy, boundary_disk, boundary_autoexec,
         'FDAUTO.BAT', 'install-path-boundary-autoexec')
  boundary_profile['disk_sha256'] = Digest::SHA256.file(boundary_disk).hexdigest
  manifest['models'][model] = profile
  File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")
  run_guest_lane(manifest, output, qemu, boundary_disk, model, 'path-boundary')
  File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")
end

tiny_profile = profiles.fetch('tiny')
tiny_dir = Pathname(tiny_profile.fetch('build_dir'))
low_memory = tiny_profile.fetch('low_memory')
low_memory_parent_source = newlib / 'libgloss/ia16/tests/dos-startup/low-memory-parent.asm'
low_memory_parent = tiny_dir / 'low-memory-parent.com'
command!(manifest, tiny_dir, 'assemble-low-memory-parent', nasm, '-f', 'bin',
         low_memory_parent_source, '-o', low_memory_parent)
low_memory['parent_image_sha256'] = Digest::SHA256.file(low_memory_parent).hexdigest

low_memory_guest_dir = build / 'guests' / 'tiny-low-memory'
low_memory_guest_dir.mkpath
low_memory_disk = low_memory_guest_dir / 'freedos.img'
FileUtils.cp(freedos, low_memory_disk)
low_memory_autoexec = low_memory_guest_dir / 'FDAUTO.BAT'
File.binwrite(low_memory_autoexec, "@ECHO OFF\r\nPARENT.COM\r\n")
mcopy!(manifest, tiny_dir, mcopy, low_memory_disk, low_memory_parent,
       'PARENT.COM', 'install-low-memory-parent')
mcopy!(manifest, tiny_dir, mcopy, low_memory_disk,
       Pathname(low_memory.fetch('image')), 'LOW.COM', 'install-low-memory-child')
mcopy!(manifest, tiny_dir, mcopy, low_memory_disk, low_memory_autoexec,
       'FDAUTO.BAT', 'install-low-memory-autoexec')
low_memory['disk_sha256'] = Digest::SHA256.file(low_memory_disk).hexdigest
manifest['models']['tiny'] = tiny_profile
File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")
run_guest_lane(manifest, output, qemu, low_memory_disk, 'tiny', 'low-memory',
               expected_output: "LOW-MEMORY-PASS\n")
File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")

manifest['status'] = 'pass'
File.write(output / 'manifest.json', JSON.pretty_generate(manifest) + "\n")
puts "PASS all five IA-16 DOS startup profiles, 260-byte pathname boundaries and tiny low-memory guard; evidence: #{output / 'manifest.json'}"
