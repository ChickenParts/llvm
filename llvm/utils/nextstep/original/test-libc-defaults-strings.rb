#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--test-root DIR') { |value| options[:test_root] = value }
end.parse!
abort 'expected --source-root, --kernel-root, --sysroot, and --manifest' unless
  %i[source_root kernel_root sysroot manifest test_root].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
FileUtils.mkdir_p(options.fetch(:test_root))

$libc_defaults_strings_test_options = options.transform_values do |value|
  File.expand_path(value)
end

class LibcDefaultsStringsTest < Minitest::Test
  EXPECTED_OBJECTS = %w[strcat.o strncat.o strchr.o strrchr.c.obj strtok.c.obj].freeze

  def setup
    @options = $libc_defaults_strings_test_options
    @checker = File.join(__dir__, 'check-libc-defaults-strings.rb')
    @module = File.join(__dir__, 'StringDefaultsTargets.cmake')
    @directory = Dir.mktmpdir('next-libc-defaults-strings-',
      @options.fetch(:test_root))
    @source_root = File.join(@directory, 'source')
    @kernel_root = File.join(@directory, 'kernel')
    @sysroot = File.join(@directory, 'sdk')
    @manifest = File.join(@directory, 'manifest.txt')
    [@source_root, @kernel_root, @sysroot].each do |root|
      FileUtils.mkdir_p(root)
    end
    FileUtils.cp(@options.fetch(:manifest), @manifest)
    copy_manifest_inputs
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_original_membership_order_recipes_and_headers_pass
    stdout, stderr, status = run_checker

    assert status.success?, stderr + stdout
    assert_match(/Verified five original string provider sources and three headers/, stdout)
  end

  def test_changed_original_source_is_rejected
    File.open(source_path('libc-34.1/libc/next/gen/strcat.s'), 'ab') do |file|
      file.write("\n")
    end
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source SHA-256 differs.*strcat\.s/, stderr + stdout)
  end

  def test_changed_original_header_is_rejected
    File.open(source_path('libc-34.1/libc/next/cframe.h'), 'ab') do |file|
      file.write("\n")
    end
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/header SHA-256 differs.*cframe\.h/, stderr + stdout)
  end

  def test_changed_recipe_include_order_is_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/next/gen/Makefile')
    text = File.read(path)
    assert text.sub!('-I../.. -I../../../../usr.include',
      '-I../../../../usr.include -I../..')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/next/gen/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/CFLAGS recipe mismatch/, stderr + stdout)
  end

  def test_wrong_makefile_member_is_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/compat-sys5/Makefile')
    text = File.read(path)
    assert text.sub!('strtok.c', 'strtok-other.c')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/compat-sys5/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/CFILES selection mismatch.*strtok\.c/, stderr + stdout)
  end

  def test_changed_late_archive_overwrite_order_is_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/Makefile')
    text = File.read(path)
    assert text.sub!('$(MACHINEDIRS)', '$(COMPAT) $(MACHINEDIRS)')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/archive overwrite order mismatch/, stderr + stdout)
  end

  def test_scoped_strtok_compiler_mode_is_pinned
    rows = File.readlines(@manifest, chomp: true)
    compatibility = rows.find { |line| line.start_with?('compatibility|') }
    assert_equal 'compatibility|source|libc-34.1/libc/compat-sys5/strtok.c|compiler-mode|-fnext-pointer-target-qualifier-compat|const-only delimiter pointer target mismatch', compatibility
    rows[rows.index(compatibility)] = compatibility.sub(
      '-fnext-pointer-target-qualifier-compat', '-Wno-error=incompatible-pointer-types')
    File.write(@manifest, rows.join("\n") + "\n")
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/scoped compiler compatibility manifest mismatch/, stderr + stdout)
  end

  def test_five_objects_and_exact_symbol_contract_pass
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    report = File.join(build_root, 'symbols.json')
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root,
      symbol_report: report))

    assert status.success?, stderr + stdout
    assert_match(/5 original string objects, 5 definitions, 0 unresolved symbols/, stdout)
    inventory = JSON.parse(File.read(report))
    object_names = inventory.fetch('objects').map do |object|
      File.basename(object.fetch('path'))
    end
    assert_equal EXPECTED_OBJECTS, object_names
    assert_equal %w[_strcat _strchr _strncat _strrchr _strtok],
      inventory.fetch('defined_symbols')
    assert_empty inventory.fetch('undefined_symbols')
  end

  def test_approved_strchr_repair_source_is_profile_pinned_in_object_mode
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    output_dir = File.join(build_root,
      'libc-defaults-strings/approved-strchr-char-repair')
    profile = File.join(__dir__, 'strchr-char-repair-profile.json')
    patch_dir = File.join(__dir__, 'approved-strchr-char-repair')
    helper = File.join(__dir__, 'check-strchr-char-repair.rb')
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, helper,
      '--source-root', @source_root,
      '--profile', profile,
      '--patch-dir', patch_dir,
      '--output-dir', output_dir,
      '--stage')
    assert status.success?, stderr + stdout
    staged_source = File.join(output_dir, 'strchr.s')

    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      '--approved-strchr-char-repair-profile', profile,
      '--approved-strchr-char-repair-output-dir', output_dir,
      env: { 'FAKE_STRCHR_SOURCE' => staged_source,
             'FAKE_STRCHR_VALIDATOR_PATH' => staged_source })

    assert status.success?, stderr + stdout
    assert_match(/5 original string objects, 5 definitions, 0 unresolved symbols/, stdout)
  end

  def test_approved_strchr_profile_rejects_an_arbitrary_source_path
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    source = source_path('libc-34.1/libc/next/ansi/strchr.s')
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      '--strchr-source', source)

    refute status.success?
    assert_match(/invalid option: --strchr-source/, stderr + stdout)
  end

  def test_approved_strchr_profile_rejects_an_unmaintained_profile_file
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    output_dir = File.join(build_root,
      'libc-defaults-strings/approved-strchr-char-repair')
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      '--approved-strchr-char-repair-profile', @manifest,
      '--approved-strchr-char-repair-output-dir', output_dir)

    refute status.success?
    assert_match(/profile path must be the maintained strchr repair profile/, stderr + stdout)
  end

  def test_approved_strchr_profile_rejects_an_unmanaged_output_directory
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    profile = File.join(__dir__, 'strchr-char-repair-profile.json')
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      '--approved-strchr-char-repair-profile', profile,
      '--approved-strchr-char-repair-output-dir', File.join(build_root, 'unmanaged'))

    refute status.success?
    assert_match(/output directory must be the managed strchr repair directory/, stderr + stdout)
  end

  def test_symbol_report_symlink_is_rejected_without_touching_target
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    report = File.join(build_root, 'symbols.json')
    target = source_path('libc-34.1/libc/compat-sys5/strtok.c')
    original = File.binread(target)
    File.symlink(target, report)
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root,
      symbol_report: report))

    refute status.success?
    assert_match(/symbol report contains symlink component/, stderr + stdout)
    assert_equal original, File.binread(target)
    assert File.symlink?(report)
  end

  def test_hard_linked_symbol_report_is_rejected_without_touching_target
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    report = File.join(build_root, 'symbols.json')
    target = source_path('libc-34.1/libc/compat-sys5/strtok.c')
    original = File.binread(target)
    File.link(target, report)
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root,
      symbol_report: report))

    refute status.success?
    assert_match(/symbol report is hard-linked/, stderr + stdout)
    assert_equal original, File.binread(target)
  end

  def test_hardlinked_managed_outputs_are_rejected_without_touching_target
    validator = File.join(__dir__, 'validate-provider-outputs.rb')
    build_root = File.join(@directory, 'output-guard-build')
    output_root = File.join(build_root, 'libc-defaults-strings')
    FileUtils.mkdir_p(output_root)
    target = source_path('libc-34.1/libc/compat-sys5/strtok.c')
    original = File.binread(target)

    %w[strcat.pp.s strcat.pp.s.d strcat.o objects.json symbols.json].each do |name|
      output = File.join(output_root, name)
      File.link(target, output)
      stdout, stderr, status = Open3.capture3(
        RbConfig.ruby, validator, '--root', build_root, '--path', output)

      refute status.success?, stdout + stderr
      assert_match(/provider output is hard-linked/, stdout + stderr)
      assert_equal original, File.binread(target)
      assert_equal original, File.binread(output)
      File.unlink(output)
    end
  end

  def test_missing_provider_object_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root =
      object_fixture(stems: EXPECTED_OBJECTS.drop(1))
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root))

    refute status.success?
    assert_match(/exactly five object paths/, stderr + stdout)
  end

  def test_duplicate_object_paths_are_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root =
      object_fixture(duplicate_object: true)
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root))

    refute status.success?
    assert_match(/object paths contain duplicates/, stderr + stdout)
  end

  def test_unexpected_definition_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      env: { 'FAKE_EXTRA_DEFINED' => '_unexpected' })

    refute status.success?
    assert_match(/definition mismatch.*_unexpected/, stderr + stdout)
  end

  def test_unexpected_undefined_symbol_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      env: { 'FAKE_EXTRA_UNDEFINED' => '_unexpected' })

    refute status.success?
    assert_match(/unresolved-symbol contract mismatch.*_unexpected/, stderr + stdout)
  end

  def test_non_m68k_68040_object_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      env: { 'FAKE_BAD_ABI' => '1' })

    refute status.success?
    assert_match(/object ABI mismatch.*m68k/, stderr + stdout)
  end

  def test_qualifier_mode_is_absent_from_other_string_objects
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      env: { 'FAKE_LEAK_QUALIFIER' => '1' })

    refute status.success?
    assert_match(/qualifier compatibility flag leaked to strrchr\.c/, stderr + stdout)
  end

  def test_qualifier_mode_is_required_for_strtok_object
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(*checker_object_args(
      object_json, fake_nm, fake_readobj, fake_ninja, build_root),
      env: { 'FAKE_OMIT_QUALIFIER' => '1' })

    refute status.success?
    assert_match(/strtok\.c compile command is missing scoped qualifier compatibility/, stderr + stdout)
  end

  def test_default_off_module_configures_without_original_inputs_or_targets
    overlay = File.join(@directory, 'default-off-overlay')
    build = File.join(@directory, 'default-off-build')
    FileUtils.mkdir_p(overlay)
    File.write(File.join(overlay, 'CMakeLists.txt'), <<~CMAKE)
      cmake_minimum_required(VERSION 3.20)
      project(DefaultsStringsDefaultOff NONE)
      include("#{@module}")
    CMAKE
    stdout, stderr, status = Open3.capture3(
      'cmake', '-G', 'Ninja', '-S', overlay, '-B', build)

    assert status.success?, stdout + stderr
    targets, target_error, target_status = Open3.capture3(
      'ninja', '-C', build, '-t', 'targets')
    assert target_status.success?, target_error + targets
    refute_match(/nextstep-original-libc-defaults-strings/, targets)
    refute_match(/nextstep-approved-strchr-char-repair/, targets)
  end

  def test_strchr_repair_requires_original_defaults_strings_toggle
    overlay = File.join(@directory, 'repair-dependency-overlay')
    build = File.join(@directory, 'repair-dependency-build')
    FileUtils.mkdir_p(overlay)
    File.write(File.join(overlay, 'CMakeLists.txt'), <<~CMAKE)
      cmake_minimum_required(VERSION 3.20)
      project(StrchrRepairDependency NONE)
      include("#{@module}")
    CMAKE
    stdout, stderr, status = Open3.capture3(
      'cmake', '-G', 'Ninja', '-S', overlay, '-B', build,
      '-DNEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR=ON')

    refute status.success?, stdout + stderr
    assert_match(/requires\s+NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS=ON/,
      stdout + stderr)
  end

  def test_output_and_canonical_input_overlaps_are_rejected_in_both_directions
    %w[source kernel sdk toolchain].each do |input_name|
      %w[output_inside_input input_inside_output].each do |direction|
        stdout, stderr, status = configure_overlap(input_name, direction)

        refute status.success?, stdout + stderr
        assert_match(/defaults strings build directory overlaps/i, stdout + stderr)
      end
    end
  end

  def test_managed_output_directory_symlink_is_rejected_without_touching_target
    assert_managed_symlink_rejected('directory')
  end

  def test_managed_objects_json_symlink_is_rejected_without_touching_target
    assert_managed_symlink_rejected('objects.json')
  end

  private

  def manifest_records
    File.readlines(@manifest, chomp: true).filter_map do |line|
      next if line.empty? || line.start_with?('#')

      line.split('|', -1)
    end
  end

  def copy_manifest_inputs
    manifest_records.each do |fields|
      next unless %w[makefile source header].include?(fields.fetch(0))

      root_name = fields.fetch(1)
      relative = fields.fetch(2)
      root = test_root(root_name)
      original_root = @options.fetch({ 'source' => :source_root,
                                       'kernel' => :kernel_root,
                                       'sdk' => :sysroot }.fetch(root_name))
      destination = File.join(root, relative)
      FileUtils.mkdir_p(File.dirname(destination))
      FileUtils.cp(File.join(original_root, relative), destination)
    end
  end

  def test_root(name)
    { 'source' => @source_root, 'kernel' => @kernel_root, 'sdk' => @sysroot }.fetch(name)
  end

  def source_path(relative)
    File.join(@source_root, relative)
  end

  def run_checker(*extra, env: {})
    env = { 'FAKE_SOURCE_ROOT' => @source_root }.merge(env)
    Open3.capture3(env, RbConfig.ruby, @checker,
      '--source-root', @source_root,
      '--kernel-root', @kernel_root,
      '--sysroot', @sysroot,
      '--manifest', @manifest, *extra)
  end

  def refresh_makefile_hash(relative)
    digest = Digest::SHA256.file(source_path(relative)).hexdigest
    rows = File.readlines(@manifest, chomp: true).map do |line|
      fields = line.split('|', -1)
      if fields[0] == 'makefile' && fields[2] == relative
        fields[3] = digest
        fields.join('|')
      else
        line
      end
    end
    File.write(@manifest, rows.join("\n") + "\n")
  end

  def object_fixture(stems: EXPECTED_OBJECTS, duplicate_object: false)
    build_root = File.join(@directory, 'object-build')
    object_root = File.join(build_root, 'libc-defaults-strings')
    FileUtils.mkdir_p(object_root)
    paths = stems.map do |stem|
      path = File.join(object_root, stem)
      File.write(path, "synthetic original object identity fixture\n")
      path
    end
    if duplicate_object && paths.length == EXPECTED_OBJECTS.length
      File.unlink(paths.last)
      File.symlink(paths.first, paths.last)
    end
    object_json = File.join(build_root, 'objects.json')
    File.write(object_json, JSON.pretty_generate(object_paths: paths))
    fake_nm = File.join(build_root, 'fake-nm.rb')
    File.write(fake_nm, <<~'FAKE_NM')
      #!/usr/bin/env ruby
      symbols = {
        'strcat.o' => ['_strcat', nil],
        'strncat.o' => ['_strncat', nil],
        'strchr.o' => ['_strchr', nil],
        'strrchr.c.obj' => ['_strrchr', nil],
        'strtok.c.obj' => ['_strtok', nil]
      }
      name = File.basename(ARGV.fetch(-1))
      defined, undefined = symbols.fetch(name)
      if ARGV.include?('--defined-only')
        puts "00000000 T #{defined}"
        puts "00000004 T #{ENV.fetch('FAKE_EXTRA_DEFINED')}" if ENV['FAKE_EXTRA_DEFINED']
      elsif ARGV.include?('--undefined-only')
        puts "         U #{undefined}" if undefined
        puts "         U #{ENV.fetch('FAKE_EXTRA_UNDEFINED')}" if ENV['FAKE_EXTRA_UNDEFINED']
      end
    FAKE_NM
    FileUtils.chmod(0o755, fake_nm)
    fake_readobj = File.join(build_root, 'fake-readobj.rb')
    File.write(fake_readobj, <<~'FAKE_READOBJ')
      #!/usr/bin/env ruby
      arch = ENV['FAKE_BAD_ABI'] ? 'x86_64' : 'm68k'
      puts "Format: Mach-O 32-bit #{arch}"
      puts "Arch: #{arch}"
      puts 'AddressSize: 32bit'
      puts 'MachHeader {'
      puts '  CpuType: MC680x0 (0x6)'
      puts '  CpuSubType: CPU_SUBTYPE_MC68040 (0x2)'
      puts '  FileType: Relocatable (0x1)'
      puts '}'
    FAKE_READOBJ
    FileUtils.chmod(0o755, fake_readobj)
    fake_ninja = File.join(build_root, 'fake-ninja.rb')
    File.write(fake_ninja, <<~'FAKE_NINJA')
      #!/usr/bin/env ruby
      root = ENV.fetch('FAKE_SOURCE_ROOT')
      libc = File.join(root, 'libc-34.1/libc')
      usr = File.join(root, 'libc-34.1/usr.include')
      base = "--target=m68k-next-nextstep --sysroot=/sdk -I#{usr} -g -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -O0 -msoft-float"
      strrchr = base.dup
      strrchr << ' -fnext-pointer-target-qualifier-compat' if ENV['FAKE_LEAK_QUALIFIER']
      puts "clang #{strrchr} -c #{libc}/compat-sys5/strrchr.c -o strrchr.c.obj"
      strtok = base.dup
      strtok << ' -fnext-pointer-target-qualifier-compat' unless ENV['FAKE_OMIT_QUALIFIER']
      puts "clang #{strtok} -c #{libc}/compat-sys5/strtok.c -o strtok.c.obj"
      puts "clang --target=m68k-next-nextstep --sysroot=/sdk -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1 -fgnu-escaped-hash -I#{libc}/next -I#{usr} #{libc}/next/gen/strcat.s -o strcat.pp.s"
      puts "clang --target=m68k-next-nextstep --sysroot=/sdk -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1 -fgnu-escaped-hash -I#{libc}/next -I#{usr} #{libc}/next/gen/strncat.s -o strncat.pp.s"
      if ENV['FAKE_STRCHR_VALIDATOR_PATH']
        puts "ruby validate --path #{ENV.fetch('FAKE_STRCHR_VALIDATOR_PATH')} && clang --target=m68k-next-nextstep -E -x assembler-with-cpp -I#{libc}/next -I#{usr} #{libc}/next/gen/strcat.s -o validated-strcat.pp.s"
      end
      strchr_source = ENV.fetch('FAKE_STRCHR_SOURCE', "#{libc}/next/ansi/strchr.s")
      puts "clang --target=m68k-next-nextstep --sysroot=/sdk -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1 -fgnu-escaped-hash -I#{libc}/next -I#{libc}/next/sys -I#{usr} #{strchr_source} -o strchr.pp.s"
      %w[strcat strncat strchr].each do |stem|
        puts "llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -m68k-register-prefix-optional -filetype=obj #{stem}.pp.s -o #{stem}.o"
      end
    FAKE_NINJA
    FileUtils.chmod(0o755, fake_ninja)
    [object_json, fake_nm, fake_readobj, fake_ninja, build_root]
  end

  def checker_object_args(object_json, _fake_nm, fake_readobj, fake_ninja,
    build_root, symbol_report: nil)
    args = ['--objects-json', object_json, '--build-root', build_root,
            '--nm', _fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja]
    args += ['--symbol-report', symbol_report] if symbol_report
    args
  end

  def configure_overlap(input_name, direction)
    overlay = File.join(@directory, 'overlap-overlay')
    FileUtils.mkdir_p(overlay)
    File.write(File.join(overlay, 'CMakeLists.txt'), <<~CMAKE)
      cmake_minimum_required(VERSION 3.20)
      project(DefaultsStringsOverlap NONE)
      include("#{@module}")
    CMAKE
    scenario = File.join(@directory, "#{input_name}-#{direction}")
    roots = {
      'source' => File.join(scenario, 'source'),
      'kernel' => File.join(scenario, 'kernel'),
      'sdk' => File.join(scenario, 'sdk'),
      'toolchain' => File.join(scenario, 'toolchain')
    }
    if direction == 'output_inside_input'
      roots[input_name] = File.join(scenario, 'canonical-input')
      build = File.join(roots.fetch(input_name), 'nested-build')
    else
      build = File.join(scenario, 'output')
      roots[input_name] = File.join(build, 'nested-input')
    end
    roots.each_value { |path| FileUtils.mkdir_p(path) }
    FileUtils.mkdir_p(File.dirname(build))
    Open3.capture3(
      'cmake', '-G', 'Ninja', '-S', overlay, '-B', build,
      '-DNEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS=ON',
      "-DNEXT_SOURCE_ROOT=#{roots.fetch('source')}",
      "-DNEXT_LIBC_MACH_KERNEL_ROOT=#{roots.fetch('kernel')}",
      "-DNEXT_SYSROOT=#{roots.fetch('sdk')}",
      "-DNEXT_TOOLCHAIN=#{roots.fetch('toolchain')}")
  end

  def assert_managed_symlink_rejected(output_kind)
    overlay = File.join(@directory, 'managed-symlink-overlay')
    FileUtils.mkdir_p(overlay)
    File.write(File.join(overlay, 'CMakeLists.txt'), <<~CMAKE)
      cmake_minimum_required(VERSION 3.20)
      project(DefaultsStringsSymlink NONE)
      include("#{@module}")
    CMAKE
    scenario = File.join(@directory, "managed-#{output_kind}")
    build = File.join(scenario, 'build')
    protected = File.join(scenario, 'protected')
    roots = %w[source kernel sdk toolchain].to_h do |name|
      [name, File.join(scenario, name)]
    end
    roots.each_value { |path| FileUtils.mkdir_p(path) }
    FileUtils.mkdir_p(build)
    FileUtils.mkdir_p(protected)
    sentinel = File.join(protected, 'input-sentinel')
    File.write(sentinel, "preserve this input\n")
    managed_dir = File.join(build, 'libc-defaults-strings')
    if output_kind == 'directory'
      File.symlink(protected, managed_dir)
      managed_path = managed_dir
    else
      FileUtils.mkdir_p(managed_dir)
      managed_path = File.join(managed_dir, output_kind)
      File.symlink(sentinel, managed_path)
    end
    stdout, stderr, status = Open3.capture3(
      'cmake', '-G', 'Ninja', '-S', overlay, '-B', build,
      '-DNEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS=ON',
      "-DNEXT_SOURCE_ROOT=#{roots.fetch('source')}",
      "-DNEXT_LIBC_MACH_KERNEL_ROOT=#{roots.fetch('kernel')}",
      "-DNEXT_SYSROOT=#{roots.fetch('sdk')}",
      "-DNEXT_TOOLCHAIN=#{roots.fetch('toolchain')}")

    refute status.success?, stdout + stderr
    assert_match(/Original defaults strings .*contains symlink component/i,
      stdout + stderr)
    assert_equal "preserve this input\n", File.read(sentinel)
    assert File.symlink?(managed_path)
    assert_equal ['input-sentinel'], Dir.children(protected)
  end
end
