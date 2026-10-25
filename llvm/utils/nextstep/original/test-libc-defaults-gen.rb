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
  parser.on('--sdk-root DIR') { |value| options[:sdk_root] = value }
  parser.on('--mig-root DIR') { |value| options[:mig_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
abort 'expected --source-root, --kernel-root, --sdk-root, --mig-root, and --manifest' unless
  %i[source_root kernel_root sdk_root mig_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
options.each { |key, value| options[key] = File.expand_path(value) }

$original_libc_defaults_gen_test_options = options

class OriginalLibcDefaultsGenTest < Minitest::Test
  EXPECTED_STEMS = %w[
    alarm closedir ctime ctime_data getenv getwd mkstemp opendir random
    readdir signal sleep syslog time
  ].freeze

  # Measured with the shared toolchain's llvm-nm from the unchanged O0 objects.
  # Keep the fixture independent of the checker so contract drift is visible.
  EXPECTED_DEFINITIONS = {
    'alarm' => ['_alarm'],
    'closedir' => ['_closedir'],
    'ctime' => %w[_asctime _ctime _gmtime _localtime _mktime _tzset],
    'ctime_data' => ['_tzname'],
    'getenv' => ['_getenv'],
    'getwd' => ['_getwd'],
    'mkstemp' => ['_mkstemp'],
    'opendir' => ['_opendir'],
    'random' => %w[_initstate _random _setstate _srandom],
    'readdir' => ['_readdir'],
    'signal' => ['_signal'],
    'sleep' => ['_sleep'],
    'syslog' => %w[_closelog _openlog _setlogmask _syslog _vsyslog],
    'time' => ['_time']
  }.freeze
  EXPECTED_UNDEFINED_BY_STEM = {
    'alarm' => ['_setitimer'],
    'closedir' => %w[_close _free],
    'ctime' => %w[_access _calloc _close _getenv _gettimeofday _memcpy _open
                  _read _sprintf _strcat _strcpy _strlen _tzname _tztab],
    'ctime_data' => [],
    'getenv' => ['_environ'],
    'getwd' => %w[_closedir _fstat _lstat _malloc _opendir _readdir _stat _strcpy],
    'mkstemp' => %w[_getpid _open],
    'opendir' => %w[_close _errno _free _fstat _malloc _open],
    'random' => %w[__iob _fprintf],
    'readdir' => ['_getdirentries'],
    'signal' => ['_sigvec'],
    'sleep' => %w[_gettimeofday _msg_receive _port_allocate _port_deallocate
                  _task_self_],
    'syslog' => %w[__exit _alarm _close _ctime _errno _fcntl _getpid _open
                   _sendto _sigblock _signal _sigsetmask _socket _sprintf
                   _strcat _strchr _strcpy _strlen _strncpy _sys_errlist
                   _sys_nerr _time _vfork _vsprintf _wait _write],
    'time' => ['_gettimeofday']
  }.freeze
  EXPECTED_UNRESOLVED = %w[
    __exit __iob _access _calloc _close _environ _errno _fcntl _fprintf _free
    _fstat _getdirentries _getpid _gettimeofday _lstat _malloc _memcpy
    _msg_receive _open _port_allocate _port_deallocate _read _sendto _setitimer
    _sigblock _sigsetmask _sigvec _socket _sprintf _stat _strcat _strchr _strcpy
    _strlen _strncpy _sys_errlist _sys_nerr _task_self_ _tztab _vfork _vsprintf
    _wait _write
  ].freeze

  def setup
    @options = $original_libc_defaults_gen_test_options
    @checker = File.join(__dir__, 'check-libc-defaults-gen.rb')
    @directory = Dir.mktmpdir('nextstep-defaults-gen-', '/mnt/build/llvm')
    @source_root = File.join(@directory, 'source')
    @kernel_root = File.join(@directory, 'kernel')
    @sdk_root = File.join(@directory, 'sdk')
    @mig_root = File.join(@directory, 'mig')
    @manifest = File.join(@directory, 'manifest.txt')
    [@source_root, @kernel_root, @sdk_root, @mig_root].each do |root|
      FileUtils.mkdir_p(root)
    end
    FileUtils.cp(@options.fetch(:manifest), @manifest)
    copy_manifest_inputs
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_original_gen_identity_recipe_selection_and_source_order_pass
    stdout, stderr, status = run_checker

    assert status.success?, stderr + stdout
    assert_match(/Verified fourteen original libc gen providers/, stdout)
  end

  def test_modified_selected_source_is_rejected
    path = source_path('libc-34.1/libc/gen/getenv.c')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*getenv\.c/, stderr + stdout)
  end

  def test_manifest_source_membership_change_is_rejected
    rows = manifest_rows
    row = rows.find { |fields| fields[0] == 'source' && fields[2].end_with?('/getenv.c') }
    row[2] = 'libc-34.1/libc/gen/port_listen.c'
    copy_input('source', row[2])
    row[5] = Digest::SHA256.file(source_path(row[2])).hexdigest
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/exactly the fourteen selected CFILES|source paths.*fourteen/i,
      stderr + stdout)
  end

  def test_manifest_source_order_change_is_rejected
    rows = manifest_rows
    source_indices = rows.each_index.select { |index| rows[index][0] == 'source' }
    rows[source_indices[0]], rows[source_indices[1]] =
      rows[source_indices[1]], rows[source_indices[0]]
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/manifest.*order|source paths.*order/i, stderr + stdout)
  end

  def test_manifest_header_membership_change_is_rejected
    rows = manifest_rows
    header_index = rows.index { |fields| fields[0] == 'header' }
    rows.delete_at(header_index)
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/manifest.*header|header closure/i, stderr + stdout)
  end

  def test_manifest_header_order_change_is_rejected
    rows = manifest_rows
    header_indices = rows.each_index.select { |index| rows[index][0] == 'header' }
    rows[header_indices[0]], rows[header_indices[1]] =
      rows[header_indices[1]], rows[header_indices[0]]
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/manifest.*header|header closure/i, stderr + stdout)
  end

  def test_original_cfiles_membership_change_is_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/gen/Makefile')
    text = File.read(path)
    assert text.sub!(/\bgetenv\.c\b/, 'port_listen.c')
    File.write(path, text)
    refresh_hash('makefile', 'libc-34.1/libc/gen/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/CFILES.*getenv\.c|filtered CFILES/i, stderr + stdout)
  end

  def test_original_filtered_cfiles_order_change_is_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/gen/Makefile')
    text = File.read(path)
    assert text.sub!('getenv.c', 'TEMP.c')
    assert text.sub!('getwd.c', 'getenv.c')
    assert text.sub!('TEMP.c', 'getwd.c')
    File.write(path, text)
    refresh_hash('makefile', 'libc-34.1/libc/gen/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/CFILES.*order|filtered CFILES/i, stderr + stdout)
  end

  def test_changed_pinned_build_recipe_is_rejected_by_hash
    path = source_path('libc-34.1/libc/gen/Makefile')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*gen\/Makefile/, stderr + stdout)
  end

  def test_recipe_mutation_is_rejected_even_when_its_hash_is_refreshed
    path = source_path('libc-34.1/libc/gen/Makefile')
    text = File.read(path)
    assert text.sub!('-I../../../usr.include', '-I../../../../usr.include')
    File.write(path, text)
    refresh_hash('makefile', 'libc-34.1/libc/gen/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/CFLAGS.*recipe mismatch/, stderr + stdout)
  end

  def test_changed_pinned_original_header_is_rejected
    path = source_path('libc-34.1/usr.include/mach.h')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*mach\.h/, stderr + stdout)
  end

  def test_changed_matching_kernel_header_is_rejected
    path = kernel_path('sys/time.h')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*sys\/time\.h/, stderr + stdout)
  end

  def test_changed_qualified_mig_header_is_rejected
    path = mig_path('mach_interface.h')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*mach_interface\.h/, stderr + stdout)
  end

  def test_actual_fourteen_object_set_and_measured_symbol_contract_pass
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    assert status.success?, stderr + stdout
    assert_match(/26 definitions.*43 unresolved symbols/, stdout)
  end

  def test_missing_object_is_rejected
    object_json, fake_nm = object_fixture(stems: EXPECTED_STEMS.drop(1))
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    refute status.success?
    assert_match(/exactly fourteen object paths/, stderr + stdout)
  end

  def test_duplicate_object_path_is_rejected
    object_json, fake_nm = object_fixture(duplicate: true)
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    refute status.success?
    assert_match(/duplicate/, stderr + stdout)
  end

  def test_object_order_is_checked_against_filtered_cfiles_order
    object_json, fake_nm = object_fixture(stems: EXPECTED_STEMS.reverse)
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    refute status.success?
    assert_match(/object path membership or order mismatch/, stderr + stdout)
  end

  def test_missing_provider_definition_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm,
      env: { 'FAKE_OMIT_DEFINED' => EXPECTED_DEFINITIONS.values.flatten.first })

    refute status.success?
    assert_match(/definition mismatch/, stderr + stdout)
  end

  def test_unexpected_external_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm,
      env: { 'FAKE_EXTRA_UNDEFINED' => '_unreviewed_external' })

    refute status.success?
    assert_match(/unresolved-symbol contract mismatch.*_unreviewed_external/,
      stderr + stdout)
  end

  private

  def manifest_rows
    File.readlines(@manifest, chomp: true).filter_map do |line|
      next if line.empty? || line.start_with?('#')

      line.split('|', -1)
    end
  end

  def write_manifest(rows)
    File.write(@manifest, rows.map { |fields| fields.join('|') }.join("\n") + "\n")
  end

  def copy_manifest_inputs
    manifest_rows.each do |fields|
      kind = fields.fetch(0)
      next unless %w[makefile source header].include?(kind)

      copy_input(fields.fetch(1), fields.fetch(2))
    end
  end

  def copy_input(root_name, relative_path)
    root = { 'source' => :source_root, 'kernel' => :kernel_root,
             'sdk' => :sdk_root, 'mig' => :mig_root }.fetch(root_name)
    input = File.join(@options.fetch(root), relative_path)
    output = { source_root: @source_root, kernel_root: @kernel_root,
               sdk_root: @sdk_root, mig_root: @mig_root }.fetch(root)
    output = File.join(output, relative_path)
    FileUtils.mkdir_p(File.dirname(output))
    FileUtils.cp(input, output)
  end

  def source_path(relative_path)
    File.join(@source_root, relative_path)
  end

  def kernel_path(relative_path)
    File.join(@kernel_root, relative_path)
  end

  def sdk_path(relative_path)
    File.join(@sdk_root, relative_path)
  end

  def mig_path(relative_path)
    File.join(@mig_root, relative_path)
  end

  def run_checker(*extra, env: {})
    Open3.capture3(env, RbConfig.ruby, @checker,
      '--source-root', @source_root,
      '--kernel-root', @kernel_root,
      '--sdk-root', @sdk_root,
      '--mig-root', @mig_root,
      '--manifest', @manifest, *extra)
  end

  def refresh_hash(kind, relative_path)
    roots = { 'source' => @source_root, 'kernel' => @kernel_root,
              'sdk' => @sdk_root, 'mig' => @mig_root }
    rows = manifest_rows.map do |fields|
      if fields[0] == kind && fields[2] == relative_path
        fields[3] = Digest::SHA256.file(File.join(roots.fetch(fields[1]),
          relative_path)).hexdigest
      end
      fields
    end
    write_manifest(rows)
  end

  def object_fixture(stems: EXPECTED_STEMS, duplicate: false)
    object_root = File.join(@directory, 'objects')
    FileUtils.mkdir_p(object_root)
    paths = stems.map do |stem|
      path = File.join(object_root, "#{stem}.c.o")
      File.write(path, "synthetic unchanged-object identity fixture\n")
      path
    end
    if duplicate
      File.unlink(paths.last)
      File.symlink(paths.first, paths.last)
    end
    object_json = File.join(@directory, 'objects.json')
    File.write(object_json, JSON.pretty_generate(object_paths: paths))
    fake_nm = File.join(@directory, 'fake-nm.rb')
    fake_contract = JSON.generate(
      definitions: EXPECTED_DEFINITIONS,
      undefined: EXPECTED_UNDEFINED_BY_STEM)
    fake_nm_source = <<~'FAKE_NM'
      #!/usr/bin/env ruby
      require 'json'
      stem = File.basename(ARGV.fetch(-1)).sub(/\.c\.o\z/, '')
      contract = JSON.parse(FAKE_CONTRACT_JSON)
      definitions = contract.fetch('definitions')
      undefined_by_stem = contract.fetch('undefined')
      abort "unexpected object stem: #{stem}" unless definitions.key?(stem)
      if ARGV.include?('--defined-only')
        definitions.fetch(stem).each do |symbol|
          print "00000000 T #{symbol}\n" unless ENV['FAKE_OMIT_DEFINED'] == symbol
        end
      elsif ARGV.include?('--undefined-only')
        undefined_by_stem.fetch(stem).each { |symbol| puts "         U #{symbol}" }
        puts "         U #{ENV['FAKE_EXTRA_UNDEFINED']}" if ENV['FAKE_EXTRA_UNDEFINED']
      else
        abort 'unexpected llvm-nm invocation'
      end
    FAKE_NM
    File.write(fake_nm,
      fake_nm_source.sub('FAKE_CONTRACT_JSON', fake_contract.dump))
    File.chmod(0o755, fake_nm)
    [object_json, fake_nm]
  end
end
