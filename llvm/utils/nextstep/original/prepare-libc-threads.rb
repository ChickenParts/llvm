#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage and build the pinned NeXT libc-34.1/threads STD source recipe.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'

EXPECTED_CFILES = %w[
  cprocs.c cthreads.c threads_data.c mig_support.c stack.c cthreads_sync.c
  cthreads_time.c sched.c ipc.c unix.c spin.c thread.c
].freeze
EXPECTED_SFILES = %w[csw.s lock.s].freeze
MACHINE_SOURCES = {
  'spin.c' => 'next/spin.c',
  'thread.c' => 'next/thread.c',
  'csw.s' => 'next/null_csw.s',
  'lock.s' => 'next/lock.s'
}.freeze
EXPECTED_CDEFS = %w[-D$(IMPL) -I. -I..].freeze
EXPECTED_CFLAGS = %w[-S $(CDEFS) -I../../../usr.include].freeze
EXPECTED_STD_COPTS = %w[-O -g].freeze
EXPECTED_PROF_COPTS = %w[-O -pg].freeze
EXIT_DECLARATION_SOURCES = %w[cprocs.c cthreads.c mig_support.c stack.c].freeze
THREAD_SOURCE_SHA256 =
  '4b8a1ba20e778bd176988a59d65680478e4054674ae20e2681ff03b677672404'.freeze
BUILD_NUMBER = '34.1'.freeze

class UnsupportedLockSyntax < StandardError; end
class IntegrityError < StandardError; end

def fail_with(message)
  abort "libc threads adapter: #{message}"
end

def require_integrity(condition, message)
  raise IntegrityError, message unless condition
end

# Translate only the archived Motorola-syntax lock.s source to LLVM MC's
# M68k syntax. The TAS instruction remains a mnemonic so LLVM MC validates
# and encodes it as a real 68000 instruction. Unknown source statements fail
# closed.
def translate_lock_assembly(contents)
  output = []
  contents.each_line do |line|
    next if line.match?(/\A\s*#\s*(?:\d+|line\b)/)

    line = line.chomp
    next if line.lstrip.start_with?('|')

    statement = line.sub(/\|.*\z/, '').strip
    next if statement.empty?

    case statement
    when '.text'
      output << statement
    when /\A\.globl\s+_(?:spin_lock|spin_unlock|mutex_try_lock|mutex_unlock_try)\z/
      output << ".globl #{statement.split.last}"
    when /\A(?:1|_spin_lock|_spin_unlock|_mutex_try_lock|_mutex_unlock_try):\z/
      output << statement
    when /\Amovl\s+sp@\(4\),\s*a0\z/
      output << 'move.l (4,%sp), %a0'
    when /\Atstb\s+a0@\z/
      output << 'tst.b (0,%a0)'
    when /\Aclrb\s+a0@\(1\)\z/
      output << 'clr.b (1,%a0)'
    when /\Atas\s+a0@\z/
      output << 'tas (%a0)'
    when /\Amovb\s+#0,\s*a0@\z/
      output << 'move.b #0, (0,%a0)'
    when /\Amoveq\s+#(0|1|80),\s*d0\z/
      output << "moveq ##{Regexp.last_match(1)}, %d0"
    when /\Aclrl\s+d1\z/
      output << 'clr.l %d1'
    when /\Acasb\s+d0,\s*d1,\s*a0@\z/
      output << 'cas.b %d0, %d1, (0,%a0)'
    when /\Asne\s+d0\z/
      output << 'sne %d0'
    when /\Abmi\s+1[bf]\z/, 'rts'
      output << statement
    else
      raise UnsupportedLockSyntax, "unsupported lock.s statement: #{statement.inspect}"
    end
  end

  required_exports = [
    '.globl _spin_lock', '.globl _spin_unlock', '.globl _mutex_try_lock',
    '.globl _mutex_unlock_try'
  ]
  unless output.grep(/^\.globl /) == required_exports
    raise UnsupportedLockSyntax, 'lock.s exported symbol list changed'
  end
  output.join("\n") + "\n"
end

def assignment_value(makefile, name)
  lines = makefile.lines
  assignments = lines.each_index.select do |index|
    lines[index].match?(/\A#{Regexp.escape(name)}\s*=/)
  end
  fail_with("expected one #{name} assignment, found #{assignments.length}") unless
    assignments.length == 1

  index = assignments.first
  chunks = [lines[index].sub(/\A#{Regexp.escape(name)}\s*=\s*/, '')]
  while chunks.last.rstrip.end_with?('\\')
    chunks[-1] = chunks.last.sub(/\\\s*\z/, '')
    index += 1
    fail_with("unterminated #{name} continuation") unless index < lines.length

    chunks << lines[index]
  end
  chunks.join(' ').split
end

def cmake_list(cmake_file, variable)
  contents = File.binread(cmake_file)
  match = contents.match(/set\(#{Regexp.escape(variable)}\s+(.*?)\)/m)
  fail_with("CMake file has no #{variable} list") unless match

  match[1].split
end

def original_recipe(source_dir, cmake_file)
  makefile_path = File.join(source_dir, 'Makefile')
  fail_with("missing archived Makefile #{makefile_path}") unless File.file?(makefile_path)

  makefile = File.binread(makefile_path)
  cfiles = assignment_value(makefile, 'CFILES')
  sfiles = assignment_value(makefile, 'SFILES')
  cdefs = assignment_value(makefile, 'CDEFS')
  cflags = assignment_value(makefile, 'CFLAGS')
  std_copts = assignment_value(makefile, 'STD_COPTS')
  prof_copts = assignment_value(makefile, 'PROF_COPTS')
  fail_with('original CFILES changed') unless cfiles == EXPECTED_CFILES
  fail_with('original SFILES changed') unless sfiles == EXPECTED_SFILES
  fail_with('original MACHINE is no longer next') unless
    assignment_value(makefile, 'MACHINE') == ['next']
  fail_with('original IMPL is no longer MTHREAD') unless
    assignment_value(makefile, 'IMPL') == ['MTHREAD']
  fail_with('original BUILDS no longer include STD and PROF') unless
    assignment_value(makefile, 'BUILDS') == %w[STD PROF]
  fail_with('original CDEFS changed') unless cdefs == EXPECTED_CDEFS
  fail_with('original CFLAGS changed') unless cflags == EXPECTED_CFLAGS
  fail_with('original STD_COPTS changed') unless std_copts == EXPECTED_STD_COPTS
  fail_with('original PROF_COPTS changed') unless prof_copts == EXPECTED_PROF_COPTS
  fail_with('original INLINE path changed') unless
    assignment_value(makefile, 'INLINE') == ['../cthread_inline']
  fail_with('original archive command no longer uses lorder | tsort') unless
    makefile.lines.any? { |line| line.include?('$(AR) cr $@ `lorder $(OBJS) | tsort`') }
  fail_with('original C compile recipe no longer invokes the inline filter') unless
    makefile.include?("$(MV) $*.s $*.S\n\t$(INLINE) $*.S > $*.s")
  fail_with('original assembly compile recipe no longer invokes the inline filter') unless
    makefile.include?("$(MV) x.s x.S\n\t$(INLINE) x.S > x.s")

  wrapper = File.binread(File.join(source_dir, 'cthread_inline'))
  fail_with('archived inline wrapper no longer selects machine/cthread_inline.awk') unless
    wrapper.include?("set dir=../machine\n") &&
    wrapper.include?('awk -f $dir/cthread_inline.awk $*')

  cmake_cfiles = cmake_list(cmake_file, 'NEXT_THREADS_CFILES')
  cmake_sfiles = cmake_list(cmake_file, 'NEXT_THREADS_SFILES')
  fail_with('CMake CFILES differ from archived Makefile CFILES') unless cmake_cfiles == cfiles
  fail_with('CMake SFILES differ from archived Makefile SFILES') unless cmake_sfiles == sfiles
  cmake_text = File.binread(cmake_file)
  fail_with('CMake does not select archived machine inline AWK') unless
    cmake_text.include?('threads/machine/cthread_inline.awk')
  fail_with('CMake selected the unreferenced next-specific inline AWK') if
    cmake_text.include?('threads/next/cthread_inline.awk')

  {
    'makefile_bytes' => makefile,
    'recipe' => {
      'machine' => 'next',
      'implementation' => 'MTHREAD',
      'builds' => %w[STD PROF],
      'cfiles' => cfiles,
      'sfiles' => sfiles,
      'cdefs' => cdefs,
      'cflags' => cflags,
      'std_copts' => std_copts,
      'prof_copts' => prof_copts,
      'inline' => '../cthread_inline',
      'inline_awk' => 'machine/cthread_inline.awk',
      'archive_rule' => 'lorder $(OBJS) | tsort'
    }
  }
end

def compiler_provenance(compiler)
  compiler_path = File.realpath(compiler)
  fail_with("compiler is not executable: #{compiler_path}") unless
    File.file?(compiler_path) && File.executable?(compiler_path)

  stdout, stderr, status = Open3.capture3(compiler_path, '--version')
  fail_with("compiler --version failed: #{stderr.strip}") unless status.success?

  {
    'path' => compiler_path,
    'sha256' => Digest::SHA256.file(compiler_path).hexdigest,
    'version' => (stdout + stderr).strip
  }
end

def profile_c_flags(flags, profile)
  profile ? flags + %w[-pg -fno-omit-frame-pointer] : flags.dup
end

def profile_assembly_flags(flags, profile)
  profile ? flags + ['-pg'] : flags.dup
end

def archive_member_source(manifest, member)
  source = manifest.fetch('source_map').keys.find do |name|
    name.sub(/\.[cs]\z/, '.o') == member
  end
  require_integrity(!source.nil?, "archive member is absent from source recipe: #{member}")
  source
end

def archive_member_object_path(manifest, member, object_dir, profile_object_dir = nil)
  return File.join(object_dir, member) unless profile_object_dir

  source = archive_member_source(manifest, member)
  File.join(profile_object_dir, member)
end

def resolve_archive_object_directories(object_dir, profile_object_dir = nil)
  if profile_object_dir
    [nil, File.realpath(profile_object_dir)]
  else
    [File.realpath(object_dir), nil]
  end
end

def input_source_map(recipe)
  all = recipe.fetch('cfiles') + recipe.fetch('sfiles')
  all.to_h do |name|
    [name, MACHINE_SOURCES.fetch(name, name)]
  end
end

def adapt_source(staged_name, original_bytes)
  bytes = original_bytes.dup
  edits = []
  if EXIT_DECLARATION_SOURCES.include?(staged_name)
    declaration = 'extern void exit(int);'
    count = bytes.scan(declaration).length
    require_integrity(count == 1,
      "expected one pinned exit declaration in #{staged_name}, found #{count}")
    replacement = 'extern volatile void exit(int);'
    bytes.sub!(declaration, replacement)
    edits << {
      'file' => staged_name,
      'symbol' => 'exit declaration qualifier matching original libc header',
      'from' => declaration,
      'to' => replacement
    }
  end
  if staged_name == 'thread.c'
    require_integrity(Digest::SHA256.hexdigest(original_bytes) == THREAD_SOURCE_SHA256,
      'archived next/thread.c differs from the pinned MTHREAD source')
    {
      "asm(\"movl\t%1,d0\"" => "asm(\"move.l\t%1,%%d0\"",
      "asm(\"movl\td0,%0\"" => "asm(\"move.l\t%%d0,%0\""
    }.each do |from, to|
      count = bytes.scan(from).length
      require_integrity(count == 1,
        "expected one pinned #{from.inspect} inline-assembly template in thread.c, found #{count}")
      bytes.sub!(from, to)
      edits << {
        'file' => staged_name,
        'symbol' => 'old Motorola inline-assembly spelling translated for LLVM MC',
        'from' => from,
        'to' => to
      }
    end

    # This archived function stores trap #5's D0 in ret but has no C return.
    # Clang therefore leaves the function result undefined; make the intended
    # return explicit in the staged copy and record the exact transformation.
    from = "asm(\"move.l\t%%d0,%0\" : \"=dm\" (ret));\n}"
    count = bytes.scan(from).length
    require_integrity(count == 1,
      "expected one pinned ur_cthread_self result capture in thread.c, found #{count}")
    replacement = "asm(\"move.l\t%%d0,%0\" : \"=dm\" (ret));\n\treturn ret;\n}"
    bytes.sub!(from, replacement)
    edits << {
      'file' => staged_name,
      'symbol' => 'ur_cthread_self returns the value captured from trap #5',
      'from' => from,
      'to' => replacement
    }
  end
  [bytes, edits]
end

def verify_compiler_identity!(compiler_record, compiler_path)
  require_integrity(File.file?(compiler_path) && File.executable?(compiler_path),
    "compiler is not executable: #{compiler_path}")
  compiler = File.realpath(compiler_path)
  require_integrity(compiler == compiler_record.fetch('path'),
    'build compiler path differs from staged compiler provenance')
  actual_hash = Digest::SHA256.file(compiler).hexdigest
  require_integrity(actual_hash == compiler_record.fetch('sha256'),
    'build compiler bytes differ from staged compiler provenance')
  true
end

def verify_recipe_manifest!(manifest)
  expected_source_map = input_source_map(
    'cfiles' => EXPECTED_CFILES, 'sfiles' => EXPECTED_SFILES)
  expected_members = (EXPECTED_CFILES + EXPECTED_SFILES)
    .map { |name| name.sub(/\.[cs]\z/, '.o') }
  require_integrity(manifest.fetch('source_map') == expected_source_map,
    'manifest source map differs from the archived recipe')
  require_integrity(manifest.fetch('archive_members') == expected_members,
    'manifest archive members differ from the archived recipe')
end

def verify_staged_source!(manifest, source_dir, stage_dir, staged_name)
  verify_recipe_manifest!(manifest)
  original_relative = manifest.fetch('source_map').fetch(staged_name)
  original_path = File.join(source_dir, original_relative)
  require_integrity(File.file?(original_path),
    "archived source is missing during integrity check: #{original_path}")
  original_bytes = File.binread(original_path)
  original_hash = Digest::SHA256.hexdigest(original_bytes)
  require_integrity(original_hash == manifest.fetch('original_input_sha256').fetch(original_relative),
    "original source changed after staging: #{original_relative}")

  expected_bytes, expected_edits = adapt_source(staged_name, original_bytes)
  expected_hash = Digest::SHA256.hexdigest(expected_bytes)
  staged_path = File.join(stage_dir, staged_name)
  require_integrity(File.file?(staged_path), "staged source is missing: #{staged_path}")
  staged_bytes = File.binread(staged_path)
  staged_hashes = manifest.fetch('staged_output_sha256')
  staged_hash = staged_hashes[staged_name] if staged_hashes.is_a?(Hash)
  require_integrity(staged_hash.is_a?(String) && !staged_hash.empty?,
    "manifest has no staged source hash for #{staged_name}")
  require_integrity(staged_hash == expected_hash,
    "manifest staged hash is not the expected adapter output for #{staged_name}")
  require_integrity(staged_bytes == expected_bytes,
    "staged source bytes do not match the expected adapter output for #{staged_name}")
  recorded_edits = manifest.fetch('adapter_edits').select do |edit|
    edit.fetch('file') == staged_name
  end
  require_integrity(recorded_edits == expected_edits,
    "manifest adapter edits differ from the expected source edits for #{staged_name}")
  true
end

def verify_staged_inline_awk!(manifest, source_dir, stage_dir)
  original_relative = 'machine/cthread_inline.awk'
  original_path = File.join(source_dir, original_relative)
  require_integrity(File.file?(original_path),
    "original machine inline AWK is missing: #{original_path}")
  original_bytes = File.binread(original_path)
  require_integrity(Digest::SHA256.hexdigest(original_bytes) ==
    manifest.fetch('original_input_sha256').fetch(original_relative),
    'original machine inline AWK changed after staging')
  replacement_count = original_bytes.scan(/\bcontinue\b/).length
  require_integrity(replacement_count == 3,
    "expected three legacy inline AWK continue statements, found #{replacement_count}")
  expected_bytes = original_bytes.gsub(/\bcontinue\b/, 'next')
  expected_hash = Digest::SHA256.hexdigest(expected_bytes)
  staged_path = File.join(stage_dir, 'cthread_inline.awk')
  require_integrity(File.file?(staged_path), 'staged machine inline AWK is missing')
  staged_bytes = File.binread(staged_path)
  staged_hashes = manifest.fetch('staged_output_sha256')
  staged_hash = staged_hashes['cthread_inline.awk'] if staged_hashes.is_a?(Hash)
  require_integrity(staged_hash == expected_hash && staged_bytes == expected_bytes,
    'staged machine inline AWK does not match the expected compatibility adapter')
  adaptation = manifest.fetch('guarded_adaptations').find do |edit|
    edit.fetch('staged_file') == 'cthread_inline.awk'
  end
  require_integrity(adaptation == {
    'file' => original_relative,
    'staged_file' => 'cthread_inline.awk',
    'transformation' => 'legacy AWK continue-to-next statement translation',
    'replacement_count' => replacement_count
  }, 'manifest inline AWK adapter provenance is incorrect')
  true
end

def verify_all_staged_inputs!(manifest, source_dir, stage_dir)
  verify_recipe_manifest!(manifest)
  expected_source_map = input_source_map(
    'cfiles' => EXPECTED_CFILES, 'sfiles' => EXPECTED_SFILES)
  expected_source_map.each_key do |staged_name|
    verify_staged_source!(manifest, source_dir, stage_dir, staged_name)
  end
  verify_staged_inline_awk!(manifest, source_dir, stage_dir)
  true
end

def stage(options)
  source_dir = File.realpath(options.fetch(:source_dir))
  cmake_file = File.realpath(options.fetch(:cmake_file))
  output_dir = File.expand_path(options.fetch(:output_dir))
  source_prefix = source_dir.end_with?(File::SEPARATOR) ? source_dir : "#{source_dir}/"
  fail_with('output directory overlaps the archived source tree') if
    output_dir == source_dir || output_dir.start_with?(source_prefix)

  overlay_hash = options.fetch(:overlay_git_hash)
  fail_with('overlay Git revision must be a full lowercase 40-character SHA-1') unless
    overlay_hash.match?(/\A[0-9a-f]{40}\z/)

  recipe = original_recipe(source_dir, cmake_file)
  FileUtils.mkdir_p(output_dir)
  original_hashes = {
    'Makefile' => Digest::SHA256.hexdigest(recipe.fetch('makefile_bytes'))
  }
  staged_hashes = {}
  adapter_edits = []
  input_source_map(recipe.fetch('recipe')).each do |staged_name, original_relative|
    original_path = File.join(source_dir, original_relative)
    fail_with("missing archived source #{original_path}") unless File.file?(original_path)

    original_bytes = File.binread(original_path)
    original_hashes[original_relative] = Digest::SHA256.hexdigest(original_bytes)
    bytes, edits = adapt_source(staged_name, original_bytes)
    adapter_edits.concat(edits)
    destination = File.join(output_dir, staged_name)
    File.binwrite(destination, bytes)
    staged_hashes[staged_name] = Digest::SHA256.hexdigest(bytes)
  end

  inline_wrapper = File.join(source_dir, 'cthread_inline')
  inline_awk = File.join(source_dir, 'machine/cthread_inline.awk')
  inline_awk_bytes = File.binread(inline_awk)
  continue_count = inline_awk_bytes.scan(/\bcontinue\b/).length
  fail_with("expected three legacy AWK continue statements, found #{continue_count}") unless
    continue_count == 3
  adapted_inline_awk = inline_awk_bytes.gsub(/\bcontinue\b/, 'next')
  adapted_inline_awk_path = File.join(output_dir, 'cthread_inline.awk')
  File.binwrite(adapted_inline_awk_path, adapted_inline_awk)

  original_hashes['cthread_inline'] = Digest::SHA256.file(inline_wrapper).hexdigest
  original_hashes['machine/cthread_inline.awk'] = Digest::SHA256.hexdigest(inline_awk_bytes)
  staged_hashes['cthread_inline.awk'] = Digest::SHA256.hexdigest(adapted_inline_awk)

  source_release = File.basename(File.dirname(File.dirname(source_dir)))
  fail_with("unexpected libc source release path #{source_release}") unless
    source_release == "libc-#{BUILD_NUMBER}"

  build_number = File.basename(File.dirname(source_dir))
  fail_with("unexpected libc group path #{build_number}") unless build_number == 'libc'

  manifest = {
    'component' => 'libc/threads',
    'source_release' => BUILD_NUMBER,
    'overlay_git_hash' => overlay_hash,
    'recipe' => recipe.fetch('recipe'),
    'source_map' => input_source_map(recipe.fetch('recipe')),
    'archive_members' => (recipe.fetch('recipe').fetch('cfiles') +
      recipe.fetch('recipe').fetch('sfiles')).map { |name| name.sub(/\.[cs]\z/, '.o') },
    'original_input_sha256' => original_hashes,
    'staged_output_sha256' => staged_hashes,
    'adapter_edits' => adapter_edits,
    'guarded_adaptations' => [{
      'file' => 'machine/cthread_inline.awk',
      'staged_file' => 'cthread_inline.awk',
      'transformation' => 'legacy AWK continue-to-next statement translation',
      'replacement_count' => continue_count
    }],
    'compiler' => options[:compiler] ? compiler_provenance(options.fetch(:compiler)) : nil,
    'build_configuration' => {
      'target' => 'm68k-next-nextstep',
      'optimization_level' => options[:optimization_level],
      'sysroot' => options[:sysroot],
      'public_include_dir' => options[:public_include_dir],
      'compiler_include_dir' => options[:compiler_include_dir],
      'mach_include_dir' => options[:mach_include_dir]
    }
  }
  manifest_path = File.join(output_dir, 'inputs.json')
  File.write(manifest_path, JSON.pretty_generate(manifest) + "\n")
  File.write(File.join(output_dir, '.prepare-libc-threads-fingerprint'),
    Digest::SHA256.file(manifest_path).hexdigest + "\n")
end

def dependency_paths(depfile)
  contents = File.binread(depfile).gsub(/\\\r?\n/, ' ')
  separator = contents.index(':')
  fail_with("invalid compiler dependency file #{depfile}") unless separator

  Shellwords.split(contents[(separator + 1)..]).map do |path|
    File.expand_path(path)
  end.uniq
end

def run_checked(command, label)
  stdout, stderr, status = Open3.capture3(*command)
  fail_with("#{label} failed:\n#{(stdout + stderr).strip}\ncommand: #{command.shelljoin}") unless
    status.success?

  [stdout, stderr]
end

def build_one(options)
  manifest_path = File.join(options.fetch(:stage_dir), 'inputs.json')
  manifest = JSON.parse(File.binread(manifest_path))
  source_name = options.fetch(:source_name)
  fail_with("source #{source_name} is not in the archived recipe") unless
    manifest.fetch('source_map').key?(source_name)
  source_dir = File.realpath(options.fetch(:source_dir))
  stage_dir = File.realpath(options.fetch(:stage_dir))
  compiler = File.realpath(options.fetch(:compiler))
  verify_compiler_identity!(manifest.fetch('compiler'), compiler)
  verify_staged_source!(manifest, source_dir, stage_dir, source_name)
  verify_staged_inline_awk!(manifest, source_dir, stage_dir)
  level = options.fetch(:optimization_level)
  fail_with("unsupported optimization level #{level}") unless %w[0 1 2 3 s z].include?(level)

  mode = options.fetch(:mode)
  profile = options.fetch(:profile, false)
  expected_mode = source_name.end_with?('.c') ? 'c' : 'asm'
  fail_with("#{source_name} must use #{expected_mode} mode") unless mode == expected_mode

  source_path = File.join(stage_dir, source_name)
  assembly_path = File.expand_path(options.fetch(:assembly_path))
  object_path = File.expand_path(options.fetch(:object_path))
  depfile_path = File.expand_path(options.fetch(:depfile))
  provenance_path = File.expand_path(options.fetch(:provenance_path))
  %w[public_include_dir compiler_include_dir mach_include_dir sysroot].each do |key|
    fail_with("missing --#{key.tr('_', '-')}") unless options[key.to_sym]
  end
  public_include = File.realpath(options.fetch(:public_include_dir))
  compiler_include = File.realpath(options.fetch(:compiler_include_dir))
  mach_include = File.realpath(options.fetch(:mach_include_dir))
  sysroot = File.realpath(options.fetch(:sysroot))
  inline_awk = File.join(stage_dir, 'cthread_inline.awk')
  FileUtils.mkdir_p(File.dirname(assembly_path))
  FileUtils.mkdir_p(File.dirname(object_path))
  FileUtils.mkdir_p(File.dirname(depfile_path))
  FileUtils.mkdir_p(File.dirname(provenance_path))

  raw_path = "#{assembly_path}.raw"
  if mode == 'c'
    flags = [
      '--target=m68k-next-nextstep', "--sysroot=#{sysroot}", '-mcpu=M68040',
      '-msoft-float', '-std=gnu89', '-fcommon', '-fwritable-strings',
      '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-unwind-tables',
      '-fno-asynchronous-unwind-tables', "-O#{level}", '-g', '-DMTHREAD',
      "-I#{stage_dir}", "-I#{source_dir}", "-I#{public_include}",
      "-I#{compiler_include}", "-I#{mach_include}", "-I#{mach_include}/kern",
      "-I#{sysroot}/usr/include",
      "-I#{sysroot}/usr/include/ansi", "-I#{sysroot}/usr/include/bsd",
      "-I#{sysroot}/usr/include/defaults", "-I#{sysroot}/usr/include/mach"
    ]
    flags = profile_c_flags(flags, profile)
    flags << options.fetch(:resource_dir_flag) if options[:resource_dir_flag] &&
      !options.fetch(:resource_dir_flag).empty?
    compile_command = [
      compiler, *flags, '-S', '-MD', '-MF', depfile_path, '-MT', object_path,
      source_path, '-o', raw_path
    ]
  else
    flags = ['--target=m68k-next-nextstep', "--sysroot=#{sysroot}", "-O#{level}"]
    flags = profile_assembly_flags(flags, profile)
    flags << '-g' unless profile
    flags << '-DASSEMBLER'
    compile_command = [
      compiler, *flags, '-E', '-x', 'assembler-with-cpp', '-MD', '-MF',
      depfile_path, '-MT', object_path, source_path, '-o', raw_path
    ]
  end

  run_checked(compile_command, "compile/preprocess #{source_name}")
  inline_command = ['awk', '-f', inline_awk, raw_path]
  inline_output, inline_error, inline_status = Open3.capture3(*inline_command)
  fail_with("inline pass failed for #{source_name}: #{inline_error.strip}") unless
    inline_status.success?
  inline_output = translate_lock_assembly(inline_output) if source_name == 'lock.s'
  File.binwrite(assembly_path, inline_output)
  FileUtils.rm_f(raw_path)

  assemble_command = [
    compiler, '--target=m68k-next-nextstep', "--sysroot=#{sysroot}",
    '-mcpu=M68040', '-msoft-float', '-g', '-c', '-x', 'assembler',
    assembly_path, '-o', object_path
  ]
  run_checked(assemble_command, "assemble #{source_name}")

  dependencies = dependency_paths(depfile_path)
  dependency_hashes = dependencies.to_h do |path|
    fail_with("compiler dependency does not exist: #{path}") unless File.file?(path)

    [path, Digest::SHA256.file(path).hexdigest]
  end
  original_relative = manifest.fetch('source_map').fetch(source_name)
  source_sha256 = manifest.fetch('original_input_sha256').fetch(original_relative)
  File.write(provenance_path, JSON.pretty_generate({
    'component' => manifest.fetch('component'),
    'source_release' => manifest.fetch('source_release'),
    'overlay_git_hash' => manifest.fetch('overlay_git_hash'),
    'source' => { 'staged_name' => source_name, 'original_path' => original_relative,
                  'sha256' => source_sha256,
                  'adapter_edits' => manifest.fetch('adapter_edits').select do |edit|
                    edit.fetch('file') == source_name
                  end },
    'profile_c_translation_unit' => profile && mode == 'c',
    'profile_assembly_translation_unit' => profile && mode == 'asm',
    'compiler' => manifest.fetch('compiler'),
    'compile_mode' => mode,
    'compile_flags' => flags,
    'assembly_adapter' => source_name == 'lock.s' ? {
      'transformation' => 'pinned NeXT Motorola-syntax lock.s to LLVM M68k syntax',
      'tas_instruction' => 'tas (%a0), assembled by LLVM MC as 0x4ad0 (TAS.B (A0))',
      'inline_pass_applied_before_translation' => true
    } : nil,
    'inline_awk' => {
      'path' => inline_awk,
      'sha256' => manifest.fetch('original_input_sha256').fetch('machine/cthread_inline.awk')
    },
    'dependencies_sha256' => dependency_hashes,
    'outputs_sha256' => {
      File.basename(assembly_path) => Digest::SHA256.file(assembly_path).hexdigest,
      File.basename(object_path) => Digest::SHA256.file(object_path).hexdigest
    },
    'commands' => [compile_command, inline_command, assemble_command]
  }) + "\n")
end

def verify_archive_objects!(manifest, object_dir, profile_object_dir = nil)
  object_receipts = manifest.fetch('archive_members').to_h do |member|
    source_name = archive_member_source(manifest, member) if profile_object_dir
    path = archive_member_object_path(manifest, member, object_dir,
                                      profile_object_dir)
    provenance_path = "#{path}.provenance.json"
    require_integrity(File.file?(path), "missing object member #{path}")
    require_integrity(File.file?(provenance_path),
      "missing object provenance #{provenance_path}")
    provenance = JSON.parse(File.binread(provenance_path))
    require_integrity(provenance.fetch('compiler') == manifest.fetch('compiler'),
      "object compiler provenance differs from staged compiler for #{member}")
    if profile_object_dir && source_name.end_with?('.c')
      flags = provenance.fetch('compile_flags')
      require_integrity(provenance.fetch('profile_c_translation_unit') == true &&
                        flags.include?('-pg') && flags.include?('-fno-omit-frame-pointer'),
        "PROF thread C object lacks the archived profiling flags: #{member}")
    elsif profile_object_dir
      flags = provenance.fetch('compile_flags')
      require_integrity(provenance.fetch('profile_assembly_translation_unit') == true &&
                        flags.include?('-pg') && !flags.include?('-fno-omit-frame-pointer'),
        "PROF thread assembly member lacks the archived preprocessing flags: #{member}")
    end
    expected_hash = provenance.fetch('outputs_sha256').fetch(member)
    actual_hash = Digest::SHA256.file(path).hexdigest
    require_integrity(actual_hash == expected_hash,
      "object bytes differ from their provenance receipt for #{member}")
    [member, provenance]
  end
  object_receipts
end

def build_archive(options)
  manifest = JSON.parse(File.binread(options.fetch(:manifest)))
  archive = File.expand_path(options.fetch(:archive))
  receipt_path = File.expand_path(options.fetch(:receipt))
  object_dir, profile_object_dir = resolve_archive_object_directories(
    options.fetch(:object_dir), options[:profile_object_dir])
  ar = File.realpath(options.fetch(:ar))
  # Keep llvm-ranlib's symlink path as argv[0]; resolving it to llvm-ar
  # makes the multicall binary parse the archive path as an ar operation.
  ranlib = File.expand_path(options.fetch(:ranlib))
  fail_with("ranlib is not executable: #{ranlib}") unless
    File.file?(ranlib) && File.executable?(ranlib)
  object_receipts = verify_archive_objects!(manifest, object_dir,
                                            profile_object_dir)
  object_paths = manifest.fetch('archive_members').map do |member|
    archive_member_object_path(manifest, member, object_dir, profile_object_dir)
  end
  FileUtils.mkdir_p(File.dirname(archive))
  FileUtils.mkdir_p(File.dirname(receipt_path))
  FileUtils.rm_f(archive)
  run_checked([ar, 'qc', archive, *object_paths], 'create threads archive')
  run_checked([ranlib, archive], 'index threads archive')
  members, stderr, status = Open3.capture3(ar, 't', archive)
  fail_with("could not inspect threads archive: #{stderr.strip}") unless status.success?
  actual_members = members.lines.map(&:strip).reject(&:empty?)
  fail_with("archive members differ from original recipe: #{actual_members.inspect}") unless
    actual_members == manifest.fetch('archive_members')

  receipt = {
    'component' => manifest.fetch('component'),
    'source_release' => manifest.fetch('source_release'),
    'overlay_git_hash' => manifest.fetch('overlay_git_hash'),
    'input_manifest_sha256' => Digest::SHA256.file(options.fetch(:manifest)).hexdigest,
    'compiler' => manifest.fetch('compiler'),
    'archive' => {
      'path' => archive,
      'sha256' => Digest::SHA256.file(archive).hexdigest,
      'member_order' => 'original CFILES then SFILES manifest order; llvm-ar symbol index',
      'archive_note' => 'The archived recipe uses lorder|tsort; this reproducibility build records the exact source manifest order and does not claim the historical dependency order.',
      'profile_c_units' => !profile_object_dir.nil?,
      'profile_s_units' => !profile_object_dir.nil?,
      'members' => actual_members
    },
    'objects' => object_receipts
  }
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
end

if $PROGRAM_NAME == __FILE__
options = {}
OptionParser.new do |parser|
  parser.on('--action ACTION') { |value| options[:action] = value }
  parser.on('--source-dir PATH') { |value| options[:source_dir] = value }
  parser.on('--cmake-file PATH') { |value| options[:cmake_file] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
  parser.on('--overlay-git-hash HASH') { |value| options[:overlay_git_hash] = value }
  parser.on('--compiler PATH') { |value| options[:compiler] = value }
  parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
  parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
  parser.on('--public-include-dir PATH') { |value| options[:public_include_dir] = value }
  parser.on('--compiler-include-dir PATH') { |value| options[:compiler_include_dir] = value }
  parser.on('--mach-include-dir PATH') { |value| options[:mach_include_dir] = value }
  parser.on('--resource-dir-flag FLAG') { |value| options[:resource_dir_flag] = value }
  parser.on('--profile') { options[:profile] = true }
  parser.on('--stage-dir PATH') { |value| options[:stage_dir] = value }
  parser.on('--source-name NAME') { |value| options[:source_name] = value }
  parser.on('--mode MODE') { |value| options[:mode] = value }
  parser.on('--assembly-path PATH') { |value| options[:assembly_path] = value }
  parser.on('--object-path PATH') { |value| options[:object_path] = value }
  parser.on('--depfile PATH') { |value| options[:depfile] = value }
  parser.on('--provenance-path PATH') { |value| options[:provenance_path] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
  parser.on('--receipt PATH') { |value| options[:receipt] = value }
  parser.on('--object-dir PATH') { |value| options[:object_dir] = value }
  parser.on('--profile-object-dir PATH') { |value| options[:profile_object_dir] = value }
  parser.on('--manifest PATH') { |value| options[:manifest] = value }
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--ranlib PATH') { |value| options[:ranlib] = value }
end.parse!

begin
case options[:action]
when nil, 'stage'
  %i[source_dir cmake_file output_dir overlay_git_hash].each do |key|
    fail_with("missing --#{key.to_s.tr('_', '-')}") unless options[key]
  end
  stage(options)
when 'build-one'
  %i[source_dir stage_dir source_name mode assembly_path object_path depfile
     provenance_path compiler optimization_level sysroot public_include_dir
     compiler_include_dir mach_include_dir].each do |key|
    fail_with("missing --#{key.to_s.tr('_', '-')}") unless options[key]
  end
  build_one(options)
when 'verify-integrity'
  %i[source_dir stage_dir compiler].each do |key|
    fail_with("missing --#{key.to_s.tr('_', '-')}") unless options[key]
  end
  manifest = JSON.parse(File.binread(File.join(options.fetch(:stage_dir), 'inputs.json')))
  verify_compiler_identity!(manifest.fetch('compiler'), options.fetch(:compiler))
  verify_all_staged_inputs!(manifest, File.realpath(options.fetch(:source_dir)),
                           File.realpath(options.fetch(:stage_dir)))
when 'archive'
  %i[manifest archive receipt object_dir ar ranlib].each do |key|
    fail_with("missing --#{key.to_s.tr('_', '-')}") unless options[key]
  end
  build_archive(options)
else
  fail_with("unknown action #{options[:action].inspect}")
end
rescue IntegrityError => error
  fail_with(error.message)
end
end
