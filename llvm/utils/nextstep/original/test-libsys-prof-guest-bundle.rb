#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'tmpdir'
require_relative 'build-libsys-prof-guest-bundle'
require_relative 'build-libsys-prof-install'

class LibsysProfGuestBundleTest < Minitest::Test
  Check = LibsysProfInstallCheck
  Builder = LibsysProfGuestBundleBuilder
  InstallBuilder = LibsysProfInstallBuilder

  def write(path, bytes)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, bytes)
    path
  end

  def sha(path)
    Digest::SHA256.file(path).hexdigest
  end

  def json(path, value)
    write(path, JSON.pretty_generate(value) + "\n")
  end

  def make_macho_executable(path)
    thread_state = Array.new(18, 0)
    thread_state[17] = 0x1000
    words = [0xfeedface, 6, 0, 2, 1, 88, 0,
             5, 88, 1, 18, *thread_state]
    write(path, words.pack('N*'))
  end

  def make_nm(path, undefined_verifier: false)
    verifier_output = if undefined_verifier
                        "_main T 00001000 00000010\\nmissing U 00000000 00000000\\n"
                      else
                        "_main T 00001000 00000010\\nstart T 00001000 00000010\\n"
                      end
    write(path, <<~SH)
      #!/bin/sh
      if [ "$1" = "--format=posix" ]; then
        case "$2" in
          *libc-prof-gmon-output-probe) printf '#{verifier_output}' ;;
          *) printf '_main T 00001000 00000010\\nstart T 00001000 00000010\\n' ;;
        esac
      else
        printf '00001000 (external) external start\\n'
      fi
    SH
    File.chmod(0o755, path)
    path
  end

  def build_inputs(root, member_count: 862, undefined_verifier: false)
    build_root = File.join(root, 'build')
    input_dir = File.join(build_root, 'producer')
    sdk_root = File.join(root, 'sdk')
    FileUtils.mkdir_p([build_root, input_dir, File.join(sdk_root, 'usr/include')])

    project_counts = Builder::PROJECT_COUNTS.dup
    project_counts['librld'] += member_count - Builder::ARCHIVE_MEMBER_COUNT
    source_index = 0
    objects = Builder::PROJECT_ORDER.flat_map do |project|
      project_counts.fetch(project).times.map do
        index = Builder::ALIAS_OBJECT_COUNT + source_index
        entry = { 'project' => Builder::OBJECT_PROJECTS.fetch(project),
                  'member' => format('source%03d.o', source_index),
                  'archive_index' => index }
        source_index += 1
        entry
      end
    end
    aliases = (0...Builder::ALIAS_OBJECT_COUNT).map do |index|
      { 'member' => format('INDR%05d.o', index), 'alias' => "_alias#{index}",
        'target' => "__target#{index}", 'sha256' => 'a' * 64,
        'archive_index' => index }
    end
    member_names = aliases.map { |entry| entry.fetch('member') } +
      objects.map { |entry| entry.fetch('member') }
    aggregate_archive = write(File.join(input_dir, 'libsys_p.a'), '!source-built PROF archive')
    llvm_ar = File.join(input_dir, 'llvm-ar')
    ar_script = "#!/bin/sh\n[ \"$1\" = t ] || exit 1\ncat <<'MEMBERS'\n#{member_names.join("\n")}\nMEMBERS\n"
    write(llvm_ar, ar_script)
    File.chmod(0o755, llvm_ar)
    aggregate_receipt = json(File.join(input_dir, 'libsys_p-receipt.json'), {
      'format' => Check::AGGREGATE_FORMAT,
      'scope' => 'source-derived original libsys_p.a from original libsys-44.5 profile recipe',
      'recipe' => {
        'project_order' => Builder::PROJECT_ORDER,
        'member_glob' => Builder::PROF_MEMBER_GLOB,
        'intermediate_command' => Builder::PROF_INTERMEDIATE_COMMAND,
        'indr_command' => Builder::PROF_INDR_COMMAND,
        'index_command' => Builder::PROF_INDEX_COMMAND
      },
      'projects' => Builder::PROJECT_ORDER.map do |project|
        { 'name' => project, 'member_count' => project_counts.fetch(project),
          'expected_member_count' => Builder::PROJECT_COUNTS.fetch(project) }
      end,
      'objects' => objects,
      'alias_objects' => aliases,
      'archive' => {
        'path' => File.realpath(aggregate_archive), 'sha256' => sha(aggregate_archive),
        'members' => member_names,
        'member_count' => member_count,
        'source_object_count' => objects.length,
        'alias_object_count' => aliases.length
      }
    })
    gcrt0_object = write(File.join(input_dir, 'gcrt0.indr-n.macho'), 'translated PROF startup')
    gcrt0_validation = json(File.join(input_dir, 'gcrt0-validated.json'), {
      'format' => Check::GCRT0_FORMAT,
      'mode' => 'gcrt0',
      'result' => {
        'translated_object' => {
          'path' => File.realpath(gcrt0_object), 'sha256' => sha(gcrt0_object)
        }
      }
    })
    write(File.join(sdk_root, 'usr/include/stdio.h'), 'SDK header')

    stage_root = File.join(build_root, 'producer/stage')
    stage_receipt = File.join(stage_root, 'install-receipt.json')
    InstallBuilder.stage!(aggregate_archive: aggregate_archive,
      aggregate_receipt: aggregate_receipt, gcrt0_object: gcrt0_object,
      gcrt0_validation: gcrt0_validation, sdk_root: sdk_root,
      build_root: build_root, stage_root: stage_root, stage_receipt: stage_receipt)

    driver_dir = File.join(input_dir, 'driver')
    driver_binary = make_macho_executable(
      File.join(driver_dir, 'libsys-prof-driver-probe'))
    builtins = write(File.join(input_dir, 'libclang_rt.builtins.a'), 'builtins')
    driver_map = write(File.join(driver_dir, 'libsys-prof-driver.map'), <<~MAP)
      # Object files:
      [  1] #{File.join(stage_root, 'usr/lib/gcrt0.o')}
      [  2] #{File.join(stage_root, 'usr/lib/libsys_p.a')}(clock.o)
      [  3] #{builtins}
    MAP
    driver_trace = write(File.join(driver_dir, 'libsys-prof-driver-trace.txt'), <<~TRACE)
      "clang" "-pg" "-syslibroot" "#{stage_root}" "#{File.join(stage_root, 'usr/lib/gcrt0.o')}" "#{File.join(stage_root, 'usr/lib/libsys_p.a')}" "#{builtins}" "-lsys_p"
    TRACE
    driver_source = write(File.join(input_dir, 'libc-prof-caller-probe.c'), 'int main(void) { return 0; }')
    compiler = write(File.join(input_dir, 'clang'), "#!/bin/sh\nexit 0\n")
    File.chmod(0o755, compiler)
    driver_validation = json(File.join(driver_dir, 'libsys-prof-driver-validated.json'), {
      'format' => Check::DRIVER_FORMAT,
      'profile' => 'PROF',
      'target' => 'm68k-next-nextstep',
      'stage_receipt_path' => File.realpath(stage_receipt),
      'stage_receipt_sha256' => sha(stage_receipt),
      'source' => { 'path' => File.realpath(driver_source), 'sha256' => sha(driver_source) },
      'compiler' => {
        'path' => File.realpath(compiler), 'sha256' => sha(compiler),
        'version' => 'clang test fixture'
      },
      'builtins' => { 'path' => File.realpath(builtins), 'sha256' => sha(builtins) },
      'output' => { 'path' => File.realpath(driver_binary), 'sha256' => sha(driver_binary) },
      'map' => { 'path' => File.realpath(driver_map), 'sha256' => sha(driver_map) },
      'trace' => { 'path' => File.realpath(driver_trace), 'sha256' => sha(driver_trace) },
      'checks' => { 'undefined_symbols' => false, 'fvmlib_load_commands' => false }
    })

    verifier_dir = File.join(input_dir, 'gmon-output-probe')
    verifier_binary = make_macho_executable(File.join(verifier_dir, 'libc-prof-gmon-output-probe'))
    verifier_map = write(File.join(verifier_dir, 'libc-prof-gmon-output-probe.map'), <<~MAP)
      # Object files:
      [  1] #{File.join(input_dir, 'crt0.normal.o')}
      [  2] #{File.join(input_dir, 'libc_static.a')}
      [  3] #{File.join(input_dir, 'libclang_rt.builtins.a')}
    MAP
    startup = write(File.join(input_dir, 'crt0.normal.o'), 'normal startup')
    std_archive = write(File.join(input_dir, 'libc_static.a'), 'STD libc archive')
    verifier_source = write(File.join(input_dir, 'libc-prof-gmon-output-probe.c'), 'int main(void) { return 0; }')
    nm = make_nm(File.join(input_dir, 'llvm-nm'),
                 undefined_verifier: undefined_verifier)
    verifier_record = {
      'binary' => { 'path' => File.realpath(verifier_binary), 'sha256' => sha(verifier_binary) },
      'entry_pc' => 0x1000,
      'start_symbol' => 0x1000,
      'link_map' => { 'path' => File.realpath(verifier_map), 'sha256' => sha(verifier_map) },
      'inputs' => {
        'normal translated CRT0' => { 'path' => File.realpath(startup), 'sha256' => sha(startup) },
        'original STD libc archive' => { 'path' => File.realpath(std_archive), 'sha256' => sha(std_archive) },
        'compiler builtins archive' => { 'path' => File.realpath(builtins), 'sha256' => sha(builtins) }
      },
      'loaded_dynamic_libraries' => [],
      'purpose' => 'read the prior PROF fixture gmon.out without profiler startup',
      'source' => { 'path' => File.realpath(verifier_source), 'sha256' => sha(verifier_source) },
      'symbols' => { '_main' => 'T', 'start' => 'T' },
      'profiler_mcount_references' => 0
    }
    verifier_validation = json(File.join(verifier_dir, 'libc-prof-gmon-output-probe-validated.json'), {
      'format' => 'NeXT libc-34.1 static PROF executable gate v1',
      'nm' => { 'path' => File.realpath(nm), 'sha256' => sha(nm) },
      'result' => verifier_record
    })

    {
      build_root: build_root,
      input_build_root: build_root,
      bundle_root: File.join(build_root, 'guest-bundle'),
      driver_binary: driver_binary,
      driver_validation: driver_validation,
      stage_receipt: stage_receipt,
      aggregate_archive: aggregate_archive,
      aggregate_receipt: aggregate_receipt,
      gcrt0_object: gcrt0_object,
      gcrt0_validation: gcrt0_validation,
      gmon_probe_binary: verifier_binary,
      gmon_probe_validation: verifier_validation,
      llvm_nm: nm,
      llvm_ar: llvm_ar,
      llvm_objdump: write(File.join(input_dir, 'llvm-objdump'), "#!/bin/sh\nexit 0\n")
    }.tap { |paths| File.chmod(0o755, paths[:llvm_objdump]) }
  end

  def test_bundle_preserves_both_guest_executables_and_validation_provenance
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root)
      result = Builder.bundle!(**inputs)
      driver = File.join(inputs[:bundle_root], 'bin/libsys-prof-driver-probe')
      verifier = File.join(inputs[:bundle_root], 'bin/libc-prof-gmon-output-probe')
      receipt = File.join(inputs[:bundle_root], 'bundle-receipt.json')

      assert_equal File.binread(inputs[:driver_binary]), File.binread(driver)
      assert_equal File.binread(inputs[:gmon_probe_binary]), File.binread(verifier)
      assert_equal 'PROF', result.fetch('profile')
      assert_equal 1, result.dig('origin', 'driver', 'selected_prof_members').length
      assert_equal sha(inputs[:aggregate_archive]),
                   result.dig('origin', 'archive', 'archive', 'sha256')
      assert_equal 0, result.dig('origin', 'gmon_output_probe', 'profiler_mcount_references')
      assert_equal 'm68k-next-nextstep', result.dig('origin', 'driver', 'target')
      assert_path_exists File.join(inputs[:bundle_root], 'provenance/libsys-prof-driver-validated.json')
      assert_path_exists File.join(inputs[:bundle_root], 'provenance/libc-prof-gmon-output-probe-validated.json')
      Builder.validate_bundle!(bundle_root: inputs[:bundle_root], receipt: receipt)
      assert_equal result, JSON.parse(File.read(receipt))
    end
  end

  def test_stale_driver_is_rejected_without_mutating_existing_bundle
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root)
      Builder.bundle!(**inputs)
      receipt = File.join(inputs[:bundle_root], 'bundle-receipt.json')
      driver = File.join(inputs[:bundle_root], 'bin/libsys-prof-driver-probe')
      original_receipt = File.binread(receipt)
      original_driver = File.binread(driver)
      write(inputs[:driver_binary], 'changed after driver acceptance')

      assert_raises(Check::Failure) { Builder.bundle!(**inputs) }
      assert_equal original_receipt, File.binread(receipt)
      assert_equal original_driver, File.binread(driver)
      refute_path_exists "#{inputs[:bundle_root]}.tmp"
    end
  end

  def test_stale_gmon_probe_is_rejected_without_mutating_existing_bundle
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root)
      Builder.bundle!(**inputs)
      receipt = File.join(inputs[:bundle_root], 'bundle-receipt.json')
      driver = File.join(inputs[:bundle_root], 'bin/libsys-prof-driver-probe')
      original_receipt = File.binread(receipt)
      original_driver = File.binread(driver)
      write(inputs[:gmon_probe_binary], 'stale verifier binary')

      assert_raises(Check::Failure) { Builder.bundle!(**inputs) }
      assert_equal original_receipt, File.binread(receipt)
      assert_equal original_driver, File.binread(driver)
      refute_path_exists "#{inputs[:bundle_root]}.tmp"
    end
  end

  def test_output_overlap_with_accepted_inputs_is_rejected_before_mutation
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root)
      inputs[:bundle_root] = File.dirname(inputs[:stage_receipt])
      assert_raises(Check::Failure) { Builder.bundle!(**inputs) }
      refute_path_exists File.join(inputs[:bundle_root], 'bundle-receipt.json')
    end
  end

  def test_incomplete_aggregate_is_rejected_before_bundle_creation
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root, member_count: 861)
      assert_raises(Check::Failure) { Builder.bundle!(**inputs) }
      refute_path_exists inputs[:bundle_root]
    end
  end

  def test_stage_must_bind_the_same_valid_aggregate_receipt
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root)
      alternate = JSON.parse(File.read(inputs[:aggregate_receipt]))
      alternate_path = File.join(File.dirname(inputs[:aggregate_receipt]),
                                 'alternate-libsys_p-receipt.json')
      json(alternate_path, alternate)
      inputs[:aggregate_receipt] = alternate_path

      assert_raises(Check::Failure) { Builder.bundle!(**inputs) }
      refute_path_exists inputs[:bundle_root]
    end
  end

  def test_stage_must_bind_the_same_valid_gcrt0_receipt
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root)
      alternate = JSON.parse(File.read(inputs[:gcrt0_validation]))
      alternate_path = File.join(File.dirname(inputs[:gcrt0_validation]),
                                 'alternate-gcrt0-validated.json')
      json(alternate_path, alternate)
      inputs[:gcrt0_validation] = alternate_path

      assert_raises(Check::Failure) { Builder.bundle!(**inputs) }
      refute_path_exists inputs[:bundle_root]
    end
  end

  def test_static_gmon_verifier_rejects_undefined_symbols
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root, undefined_verifier: true)

      assert_raises(Check::Failure) { Builder.bundle!(**inputs) }
      refute_path_exists inputs[:bundle_root]
    end
  end

  def test_archive_member_order_is_checked_against_the_actual_archive
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root)
      script = File.read(inputs[:llvm_ar])
      write(inputs[:llvm_ar], script.sub('INDR00000.o', 'unexpected.o'))

      assert_raises(Check::Failure) { Builder.bundle!(**inputs) }
      refute_path_exists inputs[:bundle_root]
    end
  end

  def test_changed_provenance_copy_is_rejected
    Dir.mktmpdir('libsys-prof-guest-bundle-') do |root|
      inputs = build_inputs(root)
      Builder.bundle!(**inputs)
      copied_receipt = File.join(inputs[:bundle_root],
                                 'provenance/libsys_p-receipt.json')
      write(copied_receipt, File.read(copied_receipt) + "\n")

      assert_raises(Check::Failure) do
        Builder.validate_bundle!(bundle_root: inputs[:bundle_root],
          receipt: File.join(inputs[:bundle_root], 'bundle-receipt.json'))
      end
    end
  end
end
