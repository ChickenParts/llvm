#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'shellwords'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
abort 'expected --source-root, --kernel-root, --sysroot, and --manifest' unless
  %i[source_root kernel_root sysroot manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?

$objc_hash_provider_test_options = options.transform_values do |value|
  File.expand_path(value)
end

class ObjcHashProvidersTest < Minitest::Test
  EXPECTED_OBJECTS = %w[hashtable.m.o objc-globaltext.m.o].freeze
  HASHTABLE_DEFINITIONS = %w[
    _NXCompareHashTables _NXCopyHashTable _NXCopyStringBuffer
    _NXCopyStringBufferFromZone _NXCountHashTable _NXCreateHashTable
    _NXCreateHashTableFromZone _NXEmptyHashTable _NXFreeHashTable
    _NXHashGet _NXHashInsert _NXHashInsertIfAbsent _NXHashMember
    _NXHashRemove _NXInitHashState _NXIsEqualHashTable _NXNextHashState
    _NXNoEffectFree _NXPtrHash _NXPtrIsEqual _NXReallyFree
    _NXResetHashTable _NXStrHash _NXStrIsEqual _NXUniqueString
    _NXUniqueStringNoCopy _NXUniqueStringWithLength _hashPtrStructKey
    _hashStrStructKey _isEqualPtrStructKey _isEqualStrStructKey
  ].freeze
  HASHTABLE_UNDEFINED = %w[
    _NXDefaultMallocZone _NXStrPrototype _NXZoneCalloc _NXZoneFromPtr
    __iob _calloc _fprintf _free _malloc _memmove _mutex_try_lock
    _mutex_wait_lock _realloc _strcmp _strcpy _strlen _task_self_
    _vm_allocate _vm_page_size
  ].freeze
  GLOBALTEXT_DEFINITIONS = %w[
    _NXPtrPrototype _NXStrPrototype _NXPtrStructKeyPrototype
    _NXStrStructKeyPrototype
  ].freeze

  def setup
    @options = $objc_hash_provider_test_options
    @checker = File.join(__dir__, 'check-objc-hash-providers.rb')
    @module = File.join(__dir__, 'ObjcHashTargets.cmake')
    @directory = Dir.mktmpdir('next-objc-hash-providers-', '/mnt/build/llvm')
    @source_root = File.join(@directory, 'source')
    @kernel_root = File.join(@directory, 'kernel')
    @sysroot = File.join(@directory, 'sdk')
    @manifest = File.join(@directory, 'manifest.txt')
    FileUtils.cp(@options.fetch(:manifest), @manifest)
    copy_manifest_inputs
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_original_nonprofile_membership_recipe_and_headers_pass
    stdout, stderr, status = run_checker

    assert status.success?, stderr + stdout
    assert_match(/Verified the two original Objective-C hash provider sources and 62 headers/, stdout)
  end

  def test_changed_original_source_is_rejected
    File.open(source_path('objc-34/hashtable.m'), 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source SHA-256 differs.*hashtable\.m/, stderr + stdout)
  end

  def test_changed_matching_kernel_header_is_rejected
    File.open(kernel_path('kern/mach_types.h'), 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/header SHA-256 differs.*mach_types\.h/, stderr + stdout)
  end

  def test_changed_sdk_header_is_rejected
    File.open(sysroot_path('usr/include/mach/port.h'), 'ab') do |file|
      file.write("\n")
    end
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/header SHA-256 differs.*port\.h/, stderr + stdout)
  end

  def test_default_commonflags_recipe_mutation_is_rejected_after_hash_refresh
    path = source_path('objc-34/Makefile')
    text = File.read(path)
    assert text.sub!('COMMONFLAGS = -Wimplicit', 'COMMONFLAGS =')
    File.write(path, text)
    refresh_makefile_hash('objc-34/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/COMMONFLAGS recipe mismatch/, stderr + stdout)
  end

  def test_missing_hash_source_member_is_rejected_after_hash_refresh
    path = source_path('objc-34/Makefile')
    text = File.read(path)
    assert text.sub!('objc-globaltext.m', 'objc-globaltext-other.m')
    File.write(path, text)
    refresh_makefile_hash('objc-34/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/MFUNC selected source order mismatch/, stderr + stdout)
  end

  def test_exact_object_symbol_contract_passes
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    report = File.join(build_root, 'symbols.json')
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      '--symbol-report', report)

    assert status.success?, stderr + stdout
    assert_match(/2 original Objective-C Mach-O objects, 35 definitions, 18 unresolved providers/, stdout)
    inventory = JSON.parse(File.read(report))
    object_names = inventory.fetch('objects').map do |object|
      File.basename(object.fetch('path'))
    end
    assert_equal EXPECTED_OBJECTS, object_names
    assert_includes inventory.fetch('defined_symbols'), '_NXCopyStringBuffer'
    assert_includes inventory.fetch('defined_symbols'), '_NXStrPrototype'
    refute_includes inventory.fetch('undefined_symbols'), '_NXStrPrototype'
    refute inventory.fetch('defined_symbols').any? { |name| name.include?('OBJC_CLASS') }
    assert_equal 'CPU_SUBTYPE_MC68040', inventory.fetch('objects').first.fetch('abi').fetch('cpu_subtype')
    assert_equal 29, inventory.fetch('direct_undefined_symbols').length
    assert_equal 65, inventory.fetch('input_hashes').length
    assert_equal 2, inventory.fetch('compile_commands').length
    assert_equal Digest::SHA256.file(object_json).hexdigest,
      inventory.fetch('objects_json_sha256')
  end

  def test_symbol_report_symlink_is_rejected_without_touching_target
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    report = File.join(build_root, 'symbols.json')
    target = source_path('objc-34/hashtable.m')
    original = File.binread(target)
    File.symlink(target, report)
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      '--symbol-report', report)

    refute status.success?
    assert_match(/symbol report contains symlink component/, stderr + stdout)
    assert_equal original, File.binread(target)
    assert File.symlink?(report)
  end

  def test_hard_linked_symbol_report_is_rejected_without_touching_target
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    report = File.join(build_root, 'symbols.json')
    target = source_path('objc-34/hashtable.m')
    original = File.binread(target)
    File.link(target, report)
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      '--symbol-report', report)

    refute status.success?
    assert_match(/symbol report is hard-linked/, stderr + stdout)
    assert_equal original, File.binread(target)
  end

  def test_precompile_guard_rejects_symlinked_cmake_object_parent
    validator = File.join(__dir__, 'validate-provider-outputs.rb')
    build_root = File.join(@directory, 'output-guard-build')
    object_parent = File.join(build_root,
      'CMakeFiles/next_original_objc_hash_hashtable.dir')
    protected_directory = File.join(@directory, 'protected-object-directory')
    FileUtils.mkdir_p(File.dirname(object_parent))
    FileUtils.mkdir_p(protected_directory)
    protected_object = File.join(protected_directory, 'hashtable.m.o')
    File.write(protected_object, "preserve protected object bytes\n")
    original = File.binread(protected_object)
    File.symlink(protected_directory, object_parent)
    object_json = File.join(build_root, 'objects.json')
    File.write(object_json, JSON.pretty_generate(
      object_paths: [File.join(object_parent, 'hashtable.m.o')]))

    stdout, stderr, status = Open3.capture3(
      RbConfig.ruby, validator, '--root', build_root,
      '--objects-json', object_json)

    refute status.success?, stdout + stderr
    assert_match(/provider output contains symlink component/, stdout + stderr)
    assert_equal original, File.binread(protected_object)
    assert File.symlink?(object_parent)
    assert_equal ['hashtable.m.o'], Dir.children(protected_directory)
  end

  def test_nonprofile_compile_flags_are_checked
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      env: { 'FAKE_NINJA_MUTATION' => 'profile' })

    refute status.success?
    assert_match(/profile optimization flag/, stderr + stdout)
  end

  def test_unneeded_compatibility_flags_are_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      env: { 'FAKE_NINJA_MUTATION' => 'compatibility' })

    refute status.success?
    assert_match(/unneeded compatibility flag/, stderr + stdout)
  end

  def test_original_include_order_is_checked
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      env: { 'FAKE_NINJA_MUTATION' => 'include-order' })

    refute status.success?
    assert_match(/include order mismatch/, stderr + stdout)
  end

  def test_unexpected_compile_source_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      env: { 'FAKE_NINJA_MUTATION' => 'extra-source' })

    refute status.success?
    assert_match(/compile command source order\/membership mismatch/, stderr + stdout)
  end

  def test_wrong_machine_abi_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      env: { 'FAKE_ABI_MISMATCH' => '1' })

    refute status.success?
    assert_match(/object ABI mismatch/, stderr + stdout)
  end

  def test_missing_object_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture(stems: EXPECTED_OBJECTS.drop(1))
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja)

    refute status.success?
    assert_match(/exactly two object paths/, stderr + stdout)
  end

  def test_duplicate_object_paths_are_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture(duplicate_object: true)
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja)

    refute status.success?
    assert_match(/object paths contain duplicates/, stderr + stdout)
  end

  def test_missing_hash_api_definition_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      env: { 'FAKE_OMIT_DEFINED' => '_NXCopyStringBuffer' })

    refute status.success?
    assert_match(/definition mismatch.*_NXCopyStringBuffer/, stderr + stdout)
  end

  def test_unexpected_objc_runtime_definition_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      env: { 'FAKE_EXTRA_DEFINED' => '_OBJC_CLASS_FullRuntime' })

    refute status.success?
    assert_match(/definition mismatch.*OBJC_CLASS_FullRuntime/, stderr + stdout)
  end

  def test_unexpected_transitive_undefined_is_rejected
    object_json, fake_nm, fake_readobj, fake_ninja, build_root = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--build-root', build_root,
      '--nm', fake_nm, '--readobj', fake_readobj, '--ninja', fake_ninja,
      env: { 'FAKE_EXTRA_UNDEFINED' => '_unmeasured' })

    refute status.success?
    assert_match(/unresolved-symbol contract mismatch.*_unmeasured/, stderr + stdout)
  end

  def test_manifest_cannot_drop_a_transitive_header
    rows = File.readlines(@manifest, chomp: true)
    rows.reject! do |line|
      fields = line.split('|', -1)
      fields[0] == 'header' && fields[2] == 'sys/port.h'
    end
    File.write(@manifest, rows.join("\n") + "\n")
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/header manifest membership mismatch/, stderr + stdout)
  end

  def test_default_off_module_configures_without_original_inputs_or_targets
    overlay = File.join(@directory, 'default-off-overlay')
    build = File.join(@directory, 'default-off-build')
    FileUtils.mkdir_p(overlay)
    File.write(File.join(overlay, 'CMakeLists.txt'), <<~CMAKE)
      cmake_minimum_required(VERSION 3.20)
      project(ObjcHashDefaultOff NONE)
      include("#{@module}")
    CMAKE
    stdout, stderr, status = Open3.capture3(
      'cmake', '-G', 'Ninja', '-S', overlay, '-B', build)

    assert status.success?, stdout + stderr
    targets, target_error, target_status = Open3.capture3(
      'ninja', '-C', build, '-t', 'targets')
    assert target_status.success?, target_error + targets
    refute_match(/nextstep-original-objc-hash-providers/, targets)
  end

  def test_output_and_canonical_input_overlaps_are_rejected_in_both_directions
    %w[source kernel sdk toolchain].each do |input_name|
      %w[output_inside_input input_inside_output].each do |direction|
        stdout, stderr, status = configure_overlap(input_name, direction)

        refute status.success?, stdout + stderr
        assert_match(/Objective-C hash build directory overlaps/i, stdout + stderr)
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

  def kernel_path(relative)
    File.join(@kernel_root, relative)
  end

  def sysroot_path(relative)
    File.join(@sysroot, relative)
  end

  def run_checker(*extra, env: {})
    test_env = env.dup
    test_env['FAKE_NINJA_COMMANDS'] = @fake_ninja_commands if @fake_ninja_commands
    Open3.capture3(test_env, RbConfig.ruby, @checker,
      '--source-root', @source_root,
      '--kernel-root', @kernel_root,
      '--sysroot', @sysroot,
      '--manifest', @manifest,
      *extra)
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
    object_root = File.join(build_root, 'objc-hash-providers')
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
      definitions = {
        'hashtable.m.o' => %w[
          _NXCompareHashTables _NXCopyHashTable _NXCopyStringBuffer
          _NXCopyStringBufferFromZone _NXCountHashTable _NXCreateHashTable
          _NXCreateHashTableFromZone _NXEmptyHashTable _NXFreeHashTable
          _NXHashGet _NXHashInsert _NXHashInsertIfAbsent _NXHashMember
          _NXHashRemove _NXInitHashState _NXIsEqualHashTable _NXNextHashState
          _NXNoEffectFree _NXPtrHash _NXPtrIsEqual _NXReallyFree
          _NXResetHashTable _NXStrHash _NXStrIsEqual _NXUniqueString
          _NXUniqueStringNoCopy _NXUniqueStringWithLength _hashPtrStructKey
          _hashStrStructKey _isEqualPtrStructKey _isEqualStrStructKey
        ],
        'objc-globaltext.m.o' => %w[
          _NXPtrPrototype _NXStrPrototype _NXPtrStructKeyPrototype
          _NXStrStructKeyPrototype
        ]
      }
      undefined = {
        'hashtable.m.o' => %w[
          _NXDefaultMallocZone _NXStrPrototype _NXZoneCalloc _NXZoneFromPtr
          __iob _calloc _fprintf _free _malloc _memmove _mutex_try_lock
          _mutex_wait_lock _realloc _strcmp _strcpy _strlen _task_self_
          _vm_allocate _vm_page_size
        ],
        'objc-globaltext.m.o' => %w[
          _NXNoEffectFree _NXPtrHash _NXPtrIsEqual _NXReallyFree _NXStrHash
          _NXStrIsEqual _hashPtrStructKey _hashStrStructKey _isEqualPtrStructKey
          _isEqualStrStructKey
        ]
      }
      name = File.basename(ARGV.fetch(-1))
      if ARGV.include?('--defined-only')
        definitions.fetch(name).each_with_index do |symbol, index|
          next if ENV['FAKE_OMIT_DEFINED'] == symbol

          puts "#{symbol} T %08x 4" % (index * 4)
        end
        puts "#{ENV.fetch('FAKE_EXTRA_DEFINED')} T 00000004 4" if ENV['FAKE_EXTRA_DEFINED']
      elsif ARGV.include?('--undefined-only')
        undefined.fetch(name).each { |symbol| puts "#{symbol} U 0 0" }
        puts "#{ENV.fetch('FAKE_EXTRA_UNDEFINED')} U 0 0" if ENV['FAKE_EXTRA_UNDEFINED']
      end
    FAKE_NM
    FileUtils.chmod(0o755, fake_nm)
    fake_readobj = File.join(build_root, 'fake-readobj.rb')
    File.write(fake_readobj, <<~'FAKE_READOBJ')
      #!/usr/bin/env ruby
      subtype = ENV['FAKE_ABI_MISMATCH'] ? 'CPU_SUBTYPE_MC68020' : 'CPU_SUBTYPE_MC68040'
      puts 'Format: Mach-O 32-bit m68k'
      puts 'Arch: m68k'
      puts "CpuSubType: #{subtype} (0x2)"
      puts 'FileType: Relocatable (0x1)'
    FAKE_READOBJ
    FileUtils.chmod(0o755, fake_readobj)
    command_file = File.join(build_root, 'commands.txt')
    expected_includes = [
      File.join(@source_root, 'libc-34.1/usr.include'),
      File.join(@source_root, 'objc-34'),
      File.join(@kernel_root, 'kern'),
      @kernel_root
    ]
    commands = EXPECTED_OBJECTS.map do |object_name|
      source_name = object_name == 'hashtable.m.o' ? 'hashtable.m' : 'objc-globaltext.m'
      source = File.join(@source_root, 'objc-34', source_name)
      object = File.join(object_root, object_name)
      tokens = [
        '/toolchain/bin/clang', '--target=m68k-next-nextstep',
        "--sysroot=#{@sysroot}", *expected_includes.map { |path| "-I#{path}" },
        '-Wimplicit', '-mcpu=M68040',
        '-std=gnu89', '-fcommon', '-fwritable-strings', '-fno-builtin',
        '-fno-stack-protector', '-fno-pic', '-fno-unwind-tables',
        '-fno-asynchronous-unwind-tables', '-O0', '-msoft-float',
        '-x', 'objective-c', '-c', source, '-o', object
      ]
      Shellwords.join(tokens)
    end
    File.write(command_file, commands.join("\n") + "\n")
    fake_ninja = File.join(build_root, 'fake-ninja.rb')
    File.write(fake_ninja, <<~'FAKE_NINJA')
      #!/usr/bin/env ruby
      require 'shellwords'
      commands = File.read(ENV.fetch('FAKE_NINJA_COMMANDS'))
      case ENV['FAKE_NINJA_MUTATION']
      when 'profile'
        commands.gsub!(' -Wimplicit ', ' -pg -Wimplicit ')
      when 'compatibility'
        commands.gsub!(' -Wimplicit ', ' -Wimplicit -fgnu-lvalue-casts -fnext-pointer-target-qualifier-compat ')
      when 'include-order'
        commands.gsub!(/(-I\S+) (-I\S+) (-I\S+) (-I\S+)/, '\\2 \\1 \\3 \\4')
      when 'extra-source'
        tokens = Shellwords.split(commands.lines.first)
        tokens[tokens.index('-c') + 1] = '/unexpected/extra.m'
        commands << Shellwords.join(tokens) << "\n"
      end
      print commands
    FAKE_NINJA
    FileUtils.chmod(0o755, fake_ninja)
    @fake_ninja_commands = command_file
    [object_json, fake_nm, fake_readobj, fake_ninja, build_root]
  end

  def configure_overlap(input_name, direction)
    overlay = File.join(@directory, 'overlap-overlay')
    FileUtils.mkdir_p(overlay)
    File.write(File.join(overlay, 'CMakeLists.txt'), <<~CMAKE)
      cmake_minimum_required(VERSION 3.20)
      project(ObjcHashOverlap NONE)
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
      '-DNEXT_ENABLE_ORIGINAL_OBJC_HASH_PROVIDERS=ON',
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
      project(ObjcHashSymlink NONE)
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
    managed_dir = File.join(build, 'objc-hash-providers')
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
      '-DNEXT_ENABLE_ORIGINAL_OBJC_HASH_PROVIDERS=ON',
      "-DNEXT_SOURCE_ROOT=#{roots.fetch('source')}",
      "-DNEXT_LIBC_MACH_KERNEL_ROOT=#{roots.fetch('kernel')}",
      "-DNEXT_SYSROOT=#{roots.fetch('sdk')}",
      "-DNEXT_TOOLCHAIN=#{roots.fetch('toolchain')}")

    refute status.success?, stdout + stderr
    assert_match(/Objective-C hash .*contains symlink component/i, stdout + stderr)
    assert_equal "preserve this input\n", File.read(sentinel)
    assert File.symlink?(managed_path)
    assert_equal ['input-sentinel'], Dir.children(protected)
  end
end
