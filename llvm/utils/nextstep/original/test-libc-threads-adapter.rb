#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Check the maintained staging contract for the archived libc/threads recipe.
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

EXPECTED_TEST_CFILES = %w[
  cprocs.c cthreads.c threads_data.c mig_support.c stack.c cthreads_sync.c
  cthreads_time.c sched.c ipc.c unix.c spin.c thread.c
].freeze
EXPECTED_TEST_SFILES = %w[csw.s lock.s].freeze
EXPECTED_EXIT_ADAPTATIONS = %w[cprocs.c cthreads.c mig_support.c stack.c].freeze
EXPECTED_THREAD_INLINE_ASM = {
  "asm(\"movl\t%1,d0\"" => "asm(\"move.l\t%1,%%d0\"",
  "asm(\"movl\td0,%0\"" => "asm(\"move.l\t%%d0,%0\""
}.freeze
EXPECTED_THREAD_SOURCE_SHA256 =
  '4b8a1ba20e778bd176988a59d65680478e4054674ae20e2681ff03b677672404'.freeze
EXPECTED_THREAD_RETURN_ADAPTATION = {
  'from' => "asm(\"move.l\t%%d0,%0\" : \"=dm\" (ret));\n}",
  'to' => "asm(\"move.l\t%%d0,%0\" : \"=dm\" (ret));\n\treturn ret;\n}"
}.freeze
EXPECTED_MACHINE_SOURCES = {
  'spin.c' => 'next/spin.c',
  'thread.c' => 'next/thread.c',
  'csw.s' => 'next/null_csw.s',
  'lock.s' => 'next/lock.s'
}.freeze

def fail_with(message)
  abort "libc threads adapter test: #{message}"
end

options = {}
OptionParser.new do |parser|
  parser.on('--helper PATH') { |value| options[:helper] = value }
  parser.on('--source-dir PATH') { |value| options[:source_dir] = value }
  parser.on('--cmake-file PATH') { |value| options[:cmake_file] = value }
  parser.on('--inline-awk PATH') { |value| options[:inline_awk] = value }
end.parse!

%i[helper source_dir cmake_file inline_awk].each do |key|
  fail_with("missing --#{key.to_s.tr('_', '-')}") unless options[key]
end

source_dir = File.realpath(options.fetch(:source_dir))
require File.expand_path(options.fetch(:helper))
base_thread_flags = %w[-O1 -g -DMTHREAD]
fail_with('STD thread compile flags changed by profile support') unless
  profile_c_flags(base_thread_flags, false) == base_thread_flags
fail_with('PROF thread compile flags omit the historical -pg contract') unless
  profile_c_flags(base_thread_flags, true) ==
    base_thread_flags + %w[-pg -fno-omit-frame-pointer]
fail_with('PROF thread assembly preprocessing omits historical -pg') unless
  profile_assembly_flags(base_thread_flags, true) == base_thread_flags + ['-pg']
thread_archive_manifest = {
  'source_map' => { 'thread.c' => 'next/thread.c', 'lock.s' => 'next/lock.s' }
}
fail_with('profile thread C object did not select the PROF output directory') unless
  archive_member_object_path(thread_archive_manifest, 'thread.o', '/std', '/prof') ==
    '/prof/thread.o'
fail_with('thread assembly object did not select the PROF output directory') unless
  archive_member_object_path(thread_archive_manifest, 'lock.o', '/std', '/prof') ==
    '/prof/lock.o'
Dir.mktmpdir('next-libc-threads-profile-dirs-') do |temporary_directory|
  std_object_dir = File.join(temporary_directory, 'unused-std-objects')
  profile_object_dir = File.join(temporary_directory, 'prof-objects')
  Dir.mkdir(profile_object_dir)
  resolved_std_dir, resolved_profile_dir = resolve_archive_object_directories(
    std_object_dir, profile_object_dir)
  fail_with('PROF archive selection resolved the absent STD object directory') unless
    resolved_std_dir.nil? && resolved_profile_dir == File.realpath(profile_object_dir)
end
thread_source = File.binread(File.join(source_dir, 'next/thread.c'))
makefile_path = File.join(source_dir, 'Makefile')
makefile = File.binread(makefile_path)
cmake = File.binread(options.fetch(:cmake_file))

def cmake_list(contents, variable)
  match = contents.match(/set\(#{Regexp.escape(variable)}\s+(.*?)\)/m)
  fail_with("CMake file has no #{variable} list") unless match

  match[1].split
end

def expect_integrity_failure(label)
  yield
  fail_with("#{label} was not rejected")
rescue StandardError => error
  raise unless error.class.name == 'IntegrityError'

  true
end

expect_integrity_failure('modified archived next/thread.c') do
  adapt_source('thread.c', thread_source + "\n/* altered source */\n")
end

Dir.mktmpdir('next-libc-threads-compiler-') do |temporary_directory|
  compiler_path = File.join(temporary_directory, 'clang')
  File.binwrite(compiler_path, "compiler bytes v1\n")
  File.chmod(0o700, compiler_path)
  record = {
    'path' => File.realpath(compiler_path),
    'sha256' => Digest::SHA256.file(compiler_path).hexdigest
  }
  fail_with('unchanged compiler bytes failed provenance validation') unless
    verify_compiler_identity!(record, compiler_path)

  original_stat = File.stat(compiler_path)
  File.binwrite(compiler_path, "compiler bytes v2\n")
  File.utime(original_stat.atime, original_stat.mtime, compiler_path)
  expect_integrity_failure('same-path compiler replacement with preserved mtime') do
    verify_compiler_identity!(record, compiler_path)
  end
end

lock_source = File.binread(File.join(source_dir, 'next/lock.s'))
translated_lock = translate_lock_assembly(lock_source)
[
  'move.l (4,%sp), %a0',
  'tst.b (0,%a0)',
  'clr.b (1,%a0)',
  'tas (%a0)',
  'move.b #0, (0,%a0)',
  'moveq #80, %d0',
  'clr.l %d1',
  'cas.b %d0, %d1, (0,%a0)',
  'sne %d0'
].each do |instruction|
  fail_with("lock assembly translation omitted #{instruction.inspect}") unless
    translated_lock.include?(instruction)
end
fail_with('lock assembly translation bypassed LLVM TAS encoding with raw data') if
  translated_lock.match?(/^\s*\.short\s+0x4ad0\s*$/i)
fail_with('lock assembly translation changed exported symbols') unless
  translated_lock.scan(/^\.globl _[a-z_]+$/) == [
    '.globl _spin_lock', '.globl _spin_unlock', '.globl _mutex_try_lock',
    '.globl _mutex_unlock_try'
  ]
begin
  translate_lock_assembly(".text\n.globl _spin_lock\n_spin_lock:\nunsupported a0@\n")
  fail_with('lock assembly translator accepted an unsupported instruction')
rescue UnsupportedLockSyntax
  # The conversion is deliberately limited to the audited lock.s dialect.
end

fail_with('CFILES differ from the archived Makefile order') unless
  cmake_list(cmake, 'NEXT_THREADS_CFILES') == EXPECTED_TEST_CFILES
fail_with('SFILES differ from the archived Makefile order') unless
  cmake_list(cmake, 'NEXT_THREADS_SFILES') == EXPECTED_TEST_SFILES
fail_with('CMake does not select the archived MACHINE=next inline recipe') unless
  cmake.include?('threads/machine/cthread_inline.awk')
fail_with('CMake unexpectedly selected the next-specific inline AWK file') if
  cmake.include?('threads/next/cthread_inline.awk')
fail_with('compiler integrity gate is not wired for no-op builds') unless
  cmake.include?('--action verify-integrity') &&
  cmake.include?('add_dependencies(next_original_libc_threads') &&
  cmake.include?('NEXT_THREADS_COMPILER_BINARY')
fail_with('CMake does not track the actual compiler binary for reconfigure and rebuild') unless
  cmake.include?('CMAKE_CONFIGURE_DEPENDS') &&
  cmake.include?('DEPENDS "${NEXT_THREADS_COMPILER_BINARY}"')

Dir.mktmpdir('next-libc-threads-stage-') do |temporary_directory|
  output_dir = File.join(temporary_directory, 'stage')
  command = [
    RbConfig.ruby, options.fetch(:helper),
    '--source-dir', source_dir,
    '--cmake-file', File.realpath(options.fetch(:cmake_file)),
    '--output-dir', output_dir,
    '--overlay-git-hash', 'a' * 40
  ]
  stdout, stderr, status = Open3.capture3(*command)
  fail_with("staging failed: #{stdout}#{stderr}") unless status.success?

  manifest_path = File.join(output_dir, 'inputs.json')
  fail_with('staging did not write inputs.json') unless File.file?(manifest_path)

  manifest = JSON.parse(File.binread(manifest_path))
  fail_with('freshly staged inputs failed independent integrity validation') unless
    verify_all_staged_inputs!(manifest, source_dir, output_dir)
  forged_membership = JSON.parse(JSON.generate(manifest))
  forged_membership.fetch('source_map').delete('cthreads.c')
  expect_integrity_failure('manifest omitting an archived source') do
    verify_all_staged_inputs!(forged_membership, source_dir, output_dir)
  end
  expected_members = (EXPECTED_TEST_CFILES.map { |name| name.sub(/\.c\z/, '.o') } +
                      EXPECTED_TEST_SFILES.map { |name| name.sub(/\.s\z/, '.o') })
  fail_with('manifest component name is wrong') unless
    manifest.fetch('component') == 'libc/threads'
  fail_with('manifest did not record the source release') unless
    manifest.fetch('source_release') == '34.1'
  fail_with('manifest archive member order differs from the original recipe') unless
    manifest.fetch('archive_members') == expected_members
  fail_with('manifest does not record the overlay Git revision') unless
    manifest.fetch('overlay_git_hash') == 'a' * 40
  adaptation = manifest.fetch('guarded_adaptations').fetch(0)
  fail_with('legacy AWK compatibility rewrite was not recorded') unless
    adaptation.fetch('replacement_count') == 3 &&
    adaptation.fetch('staged_file') == 'cthread_inline.awk'
  adapted_inline_awk = File.binread(File.join(output_dir, 'cthread_inline.awk'))
  fail_with('staged inline AWK still contains unsupported continue statements') if
    adapted_inline_awk.match?(/\bcontinue\b/)
  fail_with('staged inline AWK hash is wrong') unless
    manifest.fetch('staged_output_sha256').fetch('cthread_inline.awk') ==
      Digest::SHA256.hexdigest(adapted_inline_awk)

  EXPECTED_TEST_CFILES.each do |name|
    original_relative = EXPECTED_MACHINE_SOURCES.fetch(name, name)
    original = File.binread(File.join(source_dir, original_relative))
    expected_staged = original.dup
    if EXPECTED_EXIT_ADAPTATIONS.include?(name)
      declaration = 'extern void exit(int);'
      fail_with('cthreads.c no longer has one pinned exit declaration') unless
        expected_staged.scan(declaration).length == 1
      expected_staged.sub!(declaration, 'extern volatile void exit(int);')
    end
    if name == 'thread.c'
      fail_with('archived next/thread.c differs from its pinned source') unless
        Digest::SHA256.hexdigest(original) == EXPECTED_THREAD_SOURCE_SHA256
      EXPECTED_THREAD_INLINE_ASM.each do |from, to|
        fail_with("thread.c no longer has one pinned #{from.inspect} inline assembly template") unless
          expected_staged.scan(from).length == 1
        expected_staged.sub!(from, to)
      end
      return_fix = EXPECTED_THREAD_RETURN_ADAPTATION
      fail_with('thread.c no longer has one pinned ur_cthread_self result capture') unless
        expected_staged.scan(return_fix.fetch('from')).length == 1
      expected_staged.sub!(return_fix.fetch('from'), return_fix.fetch('to'))
    end
    staged = File.binread(File.join(output_dir, name))
    fail_with("staged #{name} differs from the guarded recipe for #{original_relative}") unless
      staged == expected_staged
    expected_hash = Digest::SHA256.hexdigest(original)
    fail_with("manifest input hash for #{original_relative} is wrong") unless
      manifest.fetch('original_input_sha256').fetch(original_relative) == expected_hash
    fail_with("manifest staged hash for #{name} is wrong") unless
      manifest.fetch('staged_output_sha256').fetch(name) ==
        Digest::SHA256.hexdigest(expected_staged)
  end
  exit_edits = manifest.fetch('adapter_edits').select do |edit|
    EXPECTED_EXIT_ADAPTATIONS.include?(edit.fetch('file'))
  end
  fail_with('guarded exit declaration adaptations differ from the four pinned sources') unless
    exit_edits.map { |edit| edit.fetch('file') } == EXPECTED_EXIT_ADAPTATIONS
  exit_edits.each do |edit|
    fail_with('guarded exit declaration adaptation is not recorded') unless
      edit.fetch('from') == 'extern void exit(int);' &&
      edit.fetch('to') == 'extern volatile void exit(int);'
  end
  thread_edits = manifest.fetch('adapter_edits').select do |edit|
    edit.fetch('file') == 'thread.c'
  end
  expected_thread_edits = EXPECTED_THREAD_INLINE_ASM.to_a +
    [[EXPECTED_THREAD_RETURN_ADAPTATION.fetch('from'),
      EXPECTED_THREAD_RETURN_ADAPTATION.fetch('to')]]
  fail_with('thread inline-assembly and return-value adaptations are not recorded exactly') unless
    thread_edits.length == expected_thread_edits.length &&
    thread_edits.map { |edit| [edit.fetch('from'), edit.fetch('to')] } == expected_thread_edits
  fail_with('thread source hash in the receipt differs from the pinned original') unless
    manifest.fetch('original_input_sha256').fetch('next/thread.c') ==
      EXPECTED_THREAD_SOURCE_SHA256
  expected_return_function =
    "ur_cthread_t ur_cthread_self()\n{\n\tur_cthread_t\tret;\n\n\t" \
    "asm(\"trap\t#5\");\n\tasm(\"move.l\t%%d0,%0\" : \"=dm\" (ret));\n" \
    "\treturn ret;\n}"
  fail_with('trap #5 output is not returned from ur_cthread_self') unless
    File.binread(File.join(output_dir, 'thread.c')).include?(expected_return_function)

  c_source_path = File.join(output_dir, 'cthreads.c')
  c_source_bytes = File.binread(c_source_path)
  File.binwrite(c_source_path, c_source_bytes + "/* staged tamper */\n")
  forged_manifest = JSON.parse(JSON.generate(manifest))
  forged_manifest.fetch('staged_output_sha256')['cthreads.c'] =
    Digest::SHA256.file(c_source_path).hexdigest
  expect_integrity_failure('forged C source and matching staged hash') do
    verify_staged_source!(forged_manifest, source_dir, output_dir, 'cthreads.c')
  end
  File.binwrite(c_source_path, c_source_bytes)

  awk_path = File.join(output_dir, 'cthread_inline.awk')
  awk_bytes = File.binread(awk_path)
  File.binwrite(awk_path, awk_bytes + "# staged tamper\n")
  forged_awk_manifest = JSON.parse(JSON.generate(manifest))
  forged_awk_manifest.fetch('staged_output_sha256')['cthread_inline.awk'] =
    Digest::SHA256.file(awk_path).hexdigest
  expect_integrity_failure('staged inline AWK tampering') do
    verify_staged_inline_awk!(forged_awk_manifest, source_dir, output_dir)
  end
  File.binwrite(awk_path, awk_bytes)

  EXPECTED_TEST_SFILES.each do |name|
    original_relative = EXPECTED_MACHINE_SOURCES.fetch(name, name)
    original = File.binread(File.join(source_dir, original_relative))
    staged = File.binread(File.join(output_dir, name))
    fail_with("staged #{name} differs from #{original_relative}") unless staged == original
    fail_with("manifest input hash for #{original_relative} is wrong") unless
      manifest.fetch('original_input_sha256').fetch(original_relative) ==
        Digest::SHA256.hexdigest(original)
  end

  Dir.mktmpdir('next-libc-threads-objects-') do |object_dir|
    member_path = File.join(object_dir, 'probe.o')
    object_bytes = "Mach-O object bytes\n"
    File.binwrite(member_path, object_bytes)
    compiler_record = { 'path' => '/toolchain/clang', 'sha256' => 'a' * 64 }
    object_receipt = {
      'compiler' => compiler_record,
      'outputs_sha256' => { 'probe.o' => Digest::SHA256.hexdigest(object_bytes) }
    }
    File.write("#{member_path}.provenance.json", JSON.generate(object_receipt))
    archive_manifest = {
      'archive_members' => ['probe.o'],
      'compiler' => compiler_record
    }
    fail_with('matching object bytes failed receipt validation') unless
      verify_archive_objects!(archive_manifest, object_dir)
    File.binwrite(member_path, "changed object bytes\n")
    expect_integrity_failure('object changed after its receipt was written') do
      verify_archive_objects!(archive_manifest, object_dir)
    end
  end

  inline_input = <<~ASM
    jbsr _spin_lock
    jbsr _mutex_try_lock
    jbsr _cthread_sp
    jbsr _leave_call_unchanged
  ASM
  inline_output, inline_error, inline_status = Open3.capture3(
    'awk', '-f', File.join(output_dir, 'cthread_inline.awk'), stdin_data: inline_input
  )
  fail_with("historical inline AWK failed: #{inline_error}") unless inline_status.success?
  {
    "\tmovel sp@,a0\n1:\ttas a0@\n\tbne 1b\n" => 'spin_lock',
    "\tmovel sp@,a0\n\ttas a0@\n\tbeq 1f\n\tclrl d0\n\tjra 2f\n1:\tmoveq #1,d0\n2:\n" => 'mutex_try_lock',
    "\tmovel sp,d0\n" => 'cthread_sp'
  }.each do |expanded, symbol|
    fail_with("machine inline rule for _#{symbol} was not applied") unless
      inline_output.include?(expanded)
  end
  fail_with('unmatched call changed in the inline pass') unless
    inline_output.include?('jbsr _leave_call_unchanged')
  fail_with('next-specific TLB workaround leaked into the machine inline pass') if
    inline_output.include?('clrb a0@(1)')
end

puts 'libc threads adapter: archived recipe, source provenance, and inline pass verified'
