#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage and collect the archived cc-31.1/ld PROF object pool.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'tmpdir'

require_relative 'check-libsys-rld-prof'

module LibsysRldProfBuilder
  Checker = LibsysRldProfCheck
  Failure = Checker::Failure

  LOCAL_HEADERS = %w[
    ld.h pass1.h objects.h sections.h cstring_literals.h symbols.h
    fvmlibs.h layout.h specs.h pass2.h generic_reloc.h hash_string.h
    sets.h 4byte_literals.h 8byte_literals.h literal_pointers.h
  ].freeze
  INCLUDE_HEADERS = %w[reloc.h rld.h].freeze
  VERSION_KEEP_FLAG = '-fkeep-static-consts'
  STAGE_FORMAT = 'NeXT libsys RLD staged PROF source receipt v1'
  POOL_FORMAT = 'NeXT libsys RLD PROF pool receipt v1'

  def self.sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def self.require_condition(condition, message)
    raise Failure, message unless condition
  end

  def self.canonical_file(path, description)
    Checker.reject_symlink_components!(path, description)
    require_condition(File.file?(path), "missing #{description}: #{path}")
    real = File.realpath(path)
    require_condition(!File.lstat(real).symlink?, "#{description} is a symlink: #{path}")
    real
  end

  def self.canonical_directory(path, description)
    Checker.reject_symlink_components!(path, description)
    require_condition(File.directory?(path), "missing #{description}: #{path}")
    real = File.realpath(path)
    require_condition(!File.lstat(real).symlink?, "#{description} is a symlink: #{path}")
    real
  end

  def self.validate_build_path!(path, build_root, source_roots, description)
    root = canonical_directory(build_root, 'RLD PROF build root')
    expanded = File.expand_path(path)
    Checker.reject_symlink_components!(expanded, description)
    require_condition(Checker.inside?(expanded, root) && expanded != root,
      "#{description} must be a child of the build root: #{expanded}")
    source_roots.each do |source|
      resolved = File.realpath(source)
      require_condition(!Checker.inside?(expanded, resolved) && !Checker.inside?(resolved, expanded),
        "#{description} overlaps protected input tree: #{resolved}")
    end
    expanded
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve RLD PROF path: #{error.message}"
  end

  def self.safe_relative_path(path, description)
    require_condition(path.is_a?(String) && !path.empty? && !File.absolute_path?(path),
      "invalid #{description}: #{path.inspect}")
    parts = path.split(File::SEPARATOR)
    require_condition(!parts.include?('..') && !parts.include?('.'),
      "invalid #{description}: #{path.inspect}")
    path
  end

  def self.write_if_changed(path, bytes)
    Checker.safe_write(path, bytes)
  end

  def self.current_user
    user = ENV['USER']
    return user unless user.nil? || user.empty?

    stdout, stderr, status = Open3.capture3({ 'LC_ALL' => 'C' }, 'whoami')
    raise Failure, "whoami failed: #{stderr}" unless status.success?
    stdout.strip
  end

  def self.current_date
    stdout, stderr, status = Open3.capture3({ 'LC_ALL' => 'C' }, 'date')
    raise Failure, "date failed: #{stderr}" unless status.success?
    stdout.strip
  end

  def self.load_inputs(manifest_path, source_root, sysroot)
    manifest = Checker.parse_manifest(manifest_path)
    inputs = Checker.validate_manifest_inputs!(manifest, source_root, sysroot)
    [manifest, inputs]
  end

  # The archived sources are kept byte-for-byte in the manifest, while these
  # two old constructs need a narrowly recorded spelling adjustment for the
  # current Clang preprocessor/type checker.
  def self.compatibility_source(relative, bytes)
    case relative
    when 'rld.c'
      needle = "    const char *obj_addr,\n"
      require_condition(bytes.scan(needle).length == 1,
        'RLD rld.c object-address prototype changed unexpectedly')
      [bytes.sub(needle, "    char *obj_addr,\n"),
       ['rld-internal-object-address-mutability']]
    when 'symbols.c'
      needle = "#ifdef 0\n"
      require_condition(bytes.scan(needle).length == 1,
        'RLD symbols.c disabled branch spelling changed unexpectedly')
      [bytes.sub(needle, "#if 0\n"),
       ['symbols-disabled-branch-preprocessor']]
    else
      [bytes, []]
    end
  end

  def self.compatibility_header_content(header)
    target = header.fetch('target')
    case header.fetch('path')
    when 'libc.h'
      "#define getsegbyname __next_rld_modern_getsegbyname\n" \
        "#include <#{target}>\n" \
        "#undef getsegbyname\n" \
        "#include <bsd/errno.h>\n"
    when 'machine/thread_status.h'
      "#include <#{target}>\n" \
        "#define NeXT_thread_state_regs m68k_thread_state_regs\n" \
        "#define NeXT_THREAD_STATE_REGS M68K_THREAD_STATE_REGS\n" \
        "#define NeXT_THREAD_STATE_REGS_COUNT M68K_THREAD_STATE_REGS_COUNT\n"
    else
      "#include <#{target}>\n"
    end
  end

  def self.stage_headers(source_root, sysroot, stage_dir, sdk_headers)
    ld_root = File.realpath(File.join(source_root, Checker::SOURCE_ROOT_RELATIVE))
    headers = []
    LOCAL_HEADERS.each do |relative|
      source = canonical_file(File.join(ld_root, relative), "RLD local header #{relative}")
      destination = File.join(stage_dir, safe_relative_path(relative, 'staged header'))
      write_if_changed(destination, File.binread(source))
      headers << { 'path' => relative, 'source_path' => source,
                   'source_sha256' => sha256(source), 'staged_path' => destination,
                   'staged_sha256' => sha256(destination) }
    end
    INCLUDE_HEADERS.each do |relative|
      source = canonical_file(File.join(source_root, 'cc-31.1/include', relative),
        "RLD compiler header #{relative}")
      destination = File.join(stage_dir, 'include', safe_relative_path(relative, 'staged include'))
      write_if_changed(destination, File.binread(source))
      headers << { 'path' => "include/#{relative}", 'source_path' => source,
                   'source_sha256' => sha256(source), 'staged_path' => destination,
                   'staged_sha256' => sha256(destination) }
    end
    sdk_headers.each do |header|
      relative = safe_relative_path(header.fetch('path'), 'SDK compatibility header')
      destination = File.join(stage_dir, 'compat', relative)
      write_if_changed(destination, compatibility_header_content(header))
      headers << {
        'path' => "compat/#{relative}",
        'target' => header.fetch('target'),
        'source_path' => header.fetch('absolute_path'),
        'source_sha256' => header.fetch('sha256'),
        'staged_path' => destination,
        'staged_sha256' => sha256(destination)
      }
    end
    headers
  end

  def self.stage_project(manifest_path:, source_root:, build_root:, output_dir:,
                         sysroot:, version_user: nil, version_date: nil)
    manifest, inputs = load_inputs(manifest_path, source_root, sysroot)
    source_root = canonical_directory(source_root, 'RLD source root')
    build_root = canonical_directory(build_root, 'RLD PROF build root')
    stage_dir = validate_build_path!(output_dir, build_root,
      [source_root, manifest.fetch('manifest_path')], 'RLD PROF stage directory')
    stage_receipt = File.join(stage_dir, 'source-stage-receipt.json')
    Checker.validate_output_paths!(build_root, File.join(stage_dir, '.stage-output'), stage_receipt,
      [source_root, manifest.fetch('manifest_path')])

    FileUtils.mkdir_p(stage_dir)
    staged_sources = inputs.fetch('sources').map do |source|
      destination = File.join(stage_dir,
        safe_relative_path(source.fetch('path'), 'staged source'))
      staged_bytes, compatibility = compatibility_source(
        source.fetch('path'), File.binread(source.fetch('absolute_path')))
      write_if_changed(destination, staged_bytes)
      source.merge('source_sha256' => source.fetch('sha256'),
        'compatibility' => compatibility, 'staged_path' => destination,
        'staged_sha256' => sha256(destination))
    end
    generated = manifest.fetch('generated')
    user = version_user || current_user
    date = version_date || current_date
    version_source = Checker.render_version_source(user: user, date: date)
    version_path = File.join(stage_dir,
      safe_relative_path(generated.fetch('path'), 'generated version source'))
    write_if_changed(version_path, version_source)
    headers = stage_headers(source_root, sysroot, stage_dir, inputs.fetch('sdk_headers'))
    version_record = generated.merge(
      'staged_path' => version_path,
      'staged_sha256' => sha256(version_path),
      'source_sha256' => Digest::SHA256.hexdigest(version_source),
      'user' => user,
      'build_date' => date)
    record = {
      'format' => STAGE_FORMAT,
      'source_root' => inputs.fetch('source_root'),
      'manifest_path' => manifest.fetch('manifest_path'),
      'manifest_sha256' => manifest.fetch('manifest_sha256'),
      'recipe' => inputs.fetch('recipe'),
      'version_script' => inputs.fetch('version_script'),
      'profile_flags' => manifest.fetch('profile_flags'),
      'cflags' => manifest.fetch('cflags'),
      'source_git' => manifest.fetch('source_git'),
      'sysroot' => inputs.fetch('sysroot'),
      'sources' => staged_sources,
      'generated' => version_record,
      'headers' => headers,
      'excluded_shared_library_sources' => inputs.fetch('excluded')
    }
    write_if_changed(stage_receipt, JSON.pretty_generate(record) + "\n")
    puts "Staged original RLD PROF sources: #{stage_dir}"
    puts "Receipt: #{stage_receipt}"
  rescue KeyError => error
    raise Failure, "invalid RLD PROF stage request: #{error.message}"
  end

  def self.tool_record(path, name)
    real = File.realpath(path)
    require_condition(File.file?(real), "missing #{name}: #{path}")
    stdout, stderr, status = Open3.capture3(real, '--version')
    raise Failure, "could not query #{name} version: #{stderr.strip}" unless status.success?
    { 'path' => real, 'sha256' => sha256(real),
      'version' => (stdout.lines.first || stderr.lines.first || '').strip }
  end

  def self.run_tool(arguments, description)
    stdout, stderr, status = Open3.capture3(*arguments)
    raise Failure, "#{description} failed: #{stderr.strip}" unless status.success?
    [stdout, stderr]
  end

  def self.validate_stage_receipt!(receipt_path, manifest, inputs, stage_dir)
    receipt_real = canonical_file(receipt_path, 'RLD PROF stage receipt')
    receipt = JSON.parse(File.binread(receipt_real))
    source_tree = File.realpath(File.join(inputs.fetch('source_root'), '..', '..'))
    require_condition(receipt.fetch('format') == STAGE_FORMAT,
      'RLD PROF stage receipt format changed')
    require_condition(receipt.fetch('manifest_path') == manifest.fetch('manifest_path') &&
      receipt.fetch('manifest_sha256') == manifest.fetch('manifest_sha256'),
      'RLD PROF stage receipt is stale for the manifest')
    require_condition(receipt.fetch('source_root') == inputs.fetch('source_root'),
      'RLD PROF stage receipt names a different source root')
    require_condition(receipt.fetch('sysroot') == inputs.fetch('sysroot'),
      'RLD PROF stage receipt names a different SDK sysroot')
    require_condition(receipt.fetch('profile_flags') == manifest.fetch('profile_flags') &&
      receipt.fetch('cflags') == manifest.fetch('cflags'),
      'RLD PROF stage receipt records incorrect recipe flags')
    expected_source_paths = inputs.fetch('sources').map { |source| source.fetch('path') }
    actual_source_paths = receipt.fetch('sources').map { |source| source.fetch('path') }
    require_condition(actual_source_paths == expected_source_paths,
      'RLD PROF stage receipt source membership changed')
    receipt.fetch('sources').each do |source|
      staged = File.join(stage_dir, safe_relative_path(source.fetch('path'), 'staged source'))
      canonical_file(staged, 'RLD staged source')
      expected = inputs.fetch('sources').find { |item| item.fetch('path') == source.fetch('path') }
      require_condition(expected && source.fetch('source_sha256') == expected.fetch('sha256') &&
        source.fetch('staged_sha256') == sha256(staged),
        "RLD staged source is stale: #{source.fetch('path')}")
    end
    expected_headers = LOCAL_HEADERS +
      INCLUDE_HEADERS.map { |header| "include/#{header}" } +
      inputs.fetch('sdk_headers').map { |header| "compat/#{header.fetch('path')}" }
    actual_headers = receipt.fetch('headers').map { |header| header.fetch('path') }
    require_condition(actual_headers == expected_headers,
      'RLD staged header membership changed')
    receipt.fetch('headers').each do |header|
      staged = File.join(stage_dir, safe_relative_path(header.fetch('path'), 'staged header'))
      canonical_file(staged, 'RLD staged header')
      relative = header.fetch('path')
      expected = if relative.start_with?('compat/')
                   inputs.fetch('sdk_headers').find do |item|
                     "compat/#{item.fetch('path')}" == relative
                   end
                 elsif relative.start_with?('include/')
                   header_name = relative.delete_prefix('include/')
                   { 'sha256' => sha256(File.join(source_tree, 'cc-31.1/include', header_name)) }
                 else
                   { 'sha256' => sha256(File.join(inputs.fetch('source_root'),
                                                   relative)) }
                 end
      require_condition(expected && header.fetch('source_sha256') == expected.fetch('sha256') &&
        header.fetch('staged_sha256') == sha256(staged),
        "RLD staged header is stale: #{relative}")
      if relative.start_with?('compat/')
        sdk_header = expected
        require_condition(File.binread(staged) == compatibility_header_content(sdk_header),
          "RLD SDK compatibility header changed: #{relative}")
      end
    end
    receipt.fetch('sources').each do |source|
      original = inputs.fetch('sources').find { |item| item.fetch('path') == source.fetch('path') }
      staged = File.join(stage_dir, safe_relative_path(source.fetch('path'), 'staged source'))
      expected_bytes, expected_compatibility = compatibility_source(
        source.fetch('path'), File.binread(original.fetch('absolute_path')))
      require_condition(source.fetch('compatibility') == expected_compatibility &&
        File.binread(staged) == expected_bytes,
        "RLD staged source compatibility changed: #{source.fetch('path')}")
    end
    generated = manifest.fetch('generated')
    staged_generated = File.join(stage_dir, generated.fetch('path'))
    canonical_file(staged_generated, 'RLD staged version source')
    receipt_generated = receipt.fetch('generated')
    require_condition(receipt_generated.fetch('path') == generated.fetch('path') &&
      receipt_generated.fetch('staged_sha256') == sha256(staged_generated),
      'RLD staged version source is stale')
    receipt
  rescue JSON::ParserError, KeyError => error
    raise Failure, "invalid RLD PROF stage receipt: #{error.message}"
  end

  def self.symbol_info(nm, object, member)
    all_symbols, = run_tool([nm, '--format=posix', object], "llvm-nm #{member}")
    undefined_symbols, = run_tool([nm, '-u', object], "llvm-nm undefined symbols for #{member}")
    info = Checker.validate_profile_symbols!(member, undefined_symbols, all_symbols,
      version: member == 'ld_vers.o')
    names = all_symbols.lines.filter_map do |line|
      fields = line.strip.split
      next if fields.empty?
      fields[0]
    end
    [info, all_symbols, undefined_symbols, names]
  end

  def self.collect_project(manifest_path:, source_root:, build_root:, stage_dir:, output_dir:,
                           object_list:, compiler:, compiler_target:, sysroot:,
                           llvm_nm:, llvm_objdump:, optimization_level:)
    manifest, inputs = load_inputs(manifest_path, source_root, sysroot)
    build_root = canonical_directory(build_root, 'RLD PROF build root')
    stage_dir = validate_build_path!(stage_dir, build_root,
      [source_root, manifest.fetch('manifest_path')], 'RLD PROF stage directory')
    output_dir = validate_build_path!(output_dir, build_root,
      [source_root, manifest.fetch('manifest_path'), stage_dir], 'RLD PROF output directory')
    stage_receipt_path = File.join(stage_dir, 'source-stage-receipt.json')
    stage_receipt = validate_stage_receipt!(stage_receipt_path, manifest, inputs, stage_dir)
    object_list = canonical_file(object_list, 'RLD PROF object list')
    require_condition(Checker.inside?(object_list, build_root),
      'RLD PROF object list is outside the build root')
    require_condition(optimization_level.to_s.match?(/\A[0-3sSzZ]\z/),
      "invalid RLD PROF optimization level: #{optimization_level}")
    compiler_record = tool_record(compiler, 'Clang')
    nm_record = tool_record(llvm_nm, 'llvm-nm')
    objdump_record = tool_record(llvm_objdump, 'llvm-objdump')
    object_paths = File.readlines(object_list, chomp: true).map(&:strip).reject(&:empty?)
    expected_members = Checker.expected_members(manifest)
    require_condition(object_paths.length == expected_members.length,
      'RLD CMake object count differs from the exact PROF recipe membership')
    objects_by_member = {}
    object_paths.each do |object_path|
      object = canonical_file(object_path, 'RLD compiler object')
      require_condition(Checker.inside?(object, build_root),
        "RLD compiler object is outside the build root: #{object}")
      member = Checker.object_member_name(object)
      require_condition(expected_members.include?(member),
        "unexpected RLD CMake object member #{member}")
      require_condition(!objects_by_member.key?(member),
        "duplicate RLD CMake object member #{member}")
      objects_by_member[member] = object
    end
    require_condition(objects_by_member.keys.sort == expected_members.sort,
      'RLD CMake object set differs from the archived CFILES recipe')

    # Validate every object and all profile hooks before changing the output tree.
    object_records = expected_members.map do |member|
      object = objects_by_member.fetch(member)
      bytes = File.binread(object)
      instrumented, all_symbols, undefined_symbols, names = symbol_info(nm_record.fetch('path'), object, member)
      relocations, = run_tool([objdump_record.fetch('path'), '--macho', '--reloc', object],
        "llvm-objdump relocations for #{member}")
      hook_relocations = relocations.lines.count { |line| line.match?(/\bmcount\b/) }
      require_condition(hook_relocations.positive? || !instrumented,
        "#{member} contains code but no mcount relocation")
      if member == 'ld_vers.o'
        require_condition(names.any? { |name| name.match?(/\A_?SGS_VERS\z/) },
          'ld_vers.o lost the SGS_VERS data symbol')
      end
      source_record = if member == 'ld_vers.o'
                        stage_receipt.fetch('generated')
                      else
                        stage_receipt.fetch('sources').find do |source|
                          Checker.source_member_name(source.fetch('path')) == member
                        end
                      end
      require_condition(source_record, "RLD object has no staged source record: #{member}")
      {
        'member' => member,
        'source' => source_record.fetch('path'),
        'source_sha256' => source_record.fetch('source_sha256'),
        'cmake_object_sha256' => Digest::SHA256.hexdigest(bytes),
        'pool_object_sha256' => Digest::SHA256.hexdigest(bytes),
        'path' => File.join(output_dir, member),
        'undefined_symbols_sha256' => Digest::SHA256.hexdigest(undefined_symbols),
        'symbol_names' => names,
        'mcount_relocation_count' => hook_relocations,
        'profiled_code' => instrumented
      }
    end

    receipt_path = File.join(output_dir, 'profile-pool-receipt.json')
    Checker.validate_output_paths!(output_dir, File.join(output_dir, '.pool-output'), receipt_path,
      [source_root, manifest.fetch('manifest_path'), stage_dir])
    FileUtils.mkdir_p(output_dir)
    object_records.each do |record|
      object = objects_by_member.fetch(record.fetch('member'))
      write_if_changed(record.fetch('path'), File.binread(object))
      record['pool_object_sha256'] = sha256(record.fetch('path'))
    end
    receipt = {
      'format' => POOL_FORMAT,
      'scope' => 'source-derived original RLD profile_obj pool; no librld_p.a',
      'source_root' => inputs.fetch('source_root'),
      'manifest_path' => manifest.fetch('manifest_path'),
      'manifest_sha256' => manifest.fetch('manifest_sha256'),
      'recipe' => { 'makefile' => inputs.fetch('recipe'),
                    'version_script' => inputs.fetch('version_script'),
                    'profile_flags' => manifest.fetch('profile_flags'),
                    'cflags' => manifest.fetch('cflags'),
                    'source_git' => manifest.fetch('source_git'),
                    'excluded_shared_library_sources' => manifest.fetch('excluded_shared_library_sources') },
      'stage_receipt_path' => stage_receipt_path,
      'stage_receipt_sha256' => sha256(stage_receipt_path),
      'compiler_target' => compiler_target,
      'sysroot' => File.realpath(sysroot),
      'cmake_optimization_level' => optimization_level.to_s,
      'tools' => { 'clang' => compiler_record, 'llvm-nm' => nm_record,
                   'llvm-objdump' => objdump_record },
      'member_count' => object_records.length,
      'profiled_code_members' => object_records.select { |record| record.fetch('profiled_code') }.map { |record| record.fetch('member') },
      'data_only_members' => object_records.reject { |record| record.fetch('profiled_code') }.map { |record| record.fetch('member') },
      'members' => object_records
    }
    write_if_changed(receipt_path, JSON.pretty_generate(receipt) + "\n")
    puts "Built original RLD PROF profile_obj pool: objects=#{object_records.length} " \
      "instrumented=#{receipt.fetch('profiled_code_members').length}"
    puts "Receipt: #{receipt_path}"
  rescue KeyError, JSON::ParserError => error
    raise Failure, "invalid RLD PROF collection: #{error.message}"
  end

  def self.expected_members(manifest)
    Checker.expected_members(manifest)
  end

  def self.profile_flags(manifest)
    manifest.fetch('profile_flags')
  end

  def self.self_test!
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    raise 'RLD builder member contract changed' unless expected_members(manifest).length == 17
    raise 'RLD builder profile flags changed' unless profile_flags(manifest) == %w[-DRLD -pg]
    puts 'original RLD PROF builder self-test passed'
  end

  def self.list_inputs(manifest_path, source_root, sysroot)
    manifest, inputs = load_inputs(manifest_path, source_root, sysroot)
    paths = [inputs.fetch('recipe').fetch('path'), inputs.fetch('version_script').fetch('path')]
    paths.concat(inputs.fetch('sources').map { |source| source.fetch('absolute_path') })
    paths.concat(LOCAL_HEADERS.map do |header|
      File.join(inputs.fetch('source_root'), header)
    end)
    paths.concat(INCLUDE_HEADERS.map do |header|
      File.join(File.realpath(source_root), 'cc-31.1/include', header)
    end)
    paths.concat(inputs.fetch('sdk_headers').map { |header| header.fetch('absolute_path') })
    paths.each { |path| puts path }
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on('--self-test') { options[:self_test] = true }
    parser.on('--manifest PATH') { |value| options[:manifest] = value }
    parser.on('--source-root DIR') { |value| options[:source_root] = value }
    parser.on('--build-root DIR') { |value| options[:build_root] = value }
    parser.on('--stage-dir DIR') { |value| options[:stage_dir] = value }
    parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
    parser.on('--object-list FILE') { |value| options[:object_list] = value }
    parser.on('--compiler FILE') { |value| options[:compiler] = value }
    parser.on('--compiler-target TRIPLE') { |value| options[:compiler_target] = value }
    parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
    parser.on('--llvm-nm FILE') { |value| options[:llvm_nm] = value }
    parser.on('--llvm-objdump FILE') { |value| options[:llvm_objdump] = value }
    parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
    parser.on('--list-inputs') { options[:list_inputs] = true }
    parser.on('--stage') { options[:stage] = true }
    parser.on('--collect') { options[:collect] = true }
  end.parse!
  begin
    if options.delete(:self_test)
      raise Failure, 'unexpected arguments' unless ARGV.empty?
      LibsysRldProfBuilder.self_test!
    elsif options.delete(:list_inputs)
      LibsysRldProfBuilder.list_inputs(options.fetch(:manifest), options.fetch(:source_root),
                                       options.fetch(:sysroot))
    elsif options.delete(:stage)
      LibsysRldProfBuilder.stage_project(manifest_path: options.fetch(:manifest),
        source_root: options.fetch(:source_root), build_root: options.fetch(:build_root),
        output_dir: options.fetch(:stage_dir), sysroot: options.fetch(:sysroot))
    elsif options.delete(:collect)
      LibsysRldProfBuilder.collect_project(
        manifest_path: options.fetch(:manifest), source_root: options.fetch(:source_root),
        build_root: options.fetch(:build_root), stage_dir: options.fetch(:stage_dir),
        output_dir: options.fetch(:output_dir), object_list: options.fetch(:object_list),
        compiler: options.fetch(:compiler), compiler_target: options.fetch(:compiler_target),
        sysroot: options.fetch(:sysroot), llvm_nm: options.fetch(:llvm_nm),
        llvm_objdump: options.fetch(:llvm_objdump),
        optimization_level: options.fetch(:optimization_level))
    else
      raise Failure, 'select --self-test, --list-inputs, --stage, or --collect'
    end
  rescue KeyError => error
    warn "build-libsys-rld-prof.rb: missing option #{error.message}"
    exit 1
  rescue LibsysRldProfBuilder::Failure => error
    warn "build-libsys-rld-prof.rb: #{error.message}"
    exit 1
  end
end
