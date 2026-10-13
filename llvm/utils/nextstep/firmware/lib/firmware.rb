require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require_relative 'check-preload'

module NextFirmware
  module_function

  STAND_BOOT_SOURCES = %w[stand/boot.c].freeze
  STAND_DIAGNOSTIC_SOURCES = %w[stand/diagnostics.c].freeze
  STAND_LIBSA_SOURCES = %w[
    stand/sys.c
    stand/conf.c
    stand/sainit.c
    stand/sc.c
    stand/sd.c
    stand/dma.c
    stand/od.c
    stand/zs.c
    stand/en.c
    stand/tftp.c
    stand/fd_driver.c
    stand/fd_subr.c
    stand/fd_io.c
    stand/fd_cmds.c
    stand/prf.c
    stand/cksum.c
    stand/ctype_.c
    next/libc.s
    stand/misc.s
  ].freeze
  STAND_STARTUP_SOURCES = %w[stand/sacrt0.s].freeze
  STAND_REQUIRED_SOURCES = (STAND_BOOT_SOURCES + STAND_DIAGNOSTIC_SOURCES +
    STAND_LIBSA_SOURCES + STAND_STARTUP_SOURCES).freeze
  STAND_LIBSA_OBJECTS = %w[
    sys.o conf.o sainit.o sc.o sd.o dma.o od.o zs.o en.o tftp.o
    fd_driver.o fd_subr.o fd_io.o fd_cmds.o prf.o cksum.o ctype_.o
    libc.o misc.o
  ].freeze
  MEMCPY_SOURCE_SHA256 = '76e395f81ed384847ad745a1f6d0f6b4f5884a024200762cec3f1d07ea696432'.freeze
  MEMCPY_MAKEFILE_SHA256 = '517da6a1cb34014b01a88f560de832d752505f5c7894828d3dc6bf18ae3bdde6'.freeze
  REQUIRED_COMPILER_RT_SYMBOLS = %w[___modsi3 ___umodsi3].freeze

  def path_within?(path, root)
    expanded_path = File.expand_path(path)
    expanded_root = File.expand_path(root)
    expanded_path == expanded_root || expanded_path.start_with?("#{expanded_root}#{File::SEPARATOR}")
  end

  def output_path(path, source_root, label)
    expanded = File.expand_path(path)
    parent = File.dirname(expanded)
    existing_parent = parent
    until File.exist?(existing_parent)
      next_parent = File.dirname(existing_parent)
      raise ArgumentError, "cannot resolve #{label} parent directory: #{parent}" if next_parent == existing_parent

      existing_parent = next_parent
    end
    resolved = if File.exist?(expanded)
                 File.realpath(expanded)
               else
                 File.join(File.realpath(existing_parent),
                           Pathname.new(parent).relative_path_from(Pathname.new(existing_parent)).to_s,
                           File.basename(expanded))
               end
    if path_within?(resolved, source_root)
      raise ArgumentError, "#{label} must be outside the archived source tree"
    end

    resolved
  end

  def compiler_rt_builtins(clang:, llvm_nm:, toolchain_root:)
    clang_path = File.realpath(clang)
    nm_path = File.realpath(llvm_nm)
    root = File.realpath(toolchain_root)
    command = [clang_path, '--target=m68k-next-nextstep', '-mcpu=M68040',
               '--rtlib=compiler-rt', '-print-libgcc-file-name']
    stdout, stderr, status = Open3.capture3(*command)
    raise ArgumentError, "compiler-rt archive query failed: #{stderr.strip}" unless status.success?

    paths = stdout.lines.map(&:strip).reject(&:empty?)
    raise ArgumentError, "compiler-rt query returned #{paths.length} paths" unless paths.length == 1

    archive = File.realpath(paths.fetch(0))
    raise ArgumentError, "compiler-rt archive resolves outside NEXT_TOOLCHAIN_ROOT: #{archive}" unless path_within?(archive, root)

    symbols, nm_stderr, nm_status = Open3.capture3(nm_path, '--defined-only', archive)
    raise ArgumentError, "compiler-rt symbol inspection failed: #{nm_stderr.strip}" unless nm_status.success?

    missing = REQUIRED_COMPILER_RT_SYMBOLS.reject do |symbol|
      symbols.match?(/(?:^|\s)#{Regexp.escape(symbol)}\s*$/)
    end
    raise ArgumentError, "compiler-rt archive is missing required standalone builtins: #{missing.join(', ')}" unless missing.empty?

    archive
  end

  def parse_release(text)
    release = {options: [], makeoptions: {}}
    text.each_line do |raw_line|
      line = raw_line.sub(/#.*/, '').strip
      next if line.empty?

      case line
      when /\Amachine\s+(?:"([^"]+)"|(\S+))/i
        release[:machine] = Regexp.last_match(1) || Regexp.last_match(2)
      when /\Acpu\s+(?:"([^"]+)"|(\S+))/i
        release[:cpu] = Regexp.last_match(1) || Regexp.last_match(2)
      when /\Aident\s+(?:"([^"]+)"|(\S+))/i
        release[:ident] = Regexp.last_match(1) || Regexp.last_match(2)
      when /\Aoptions\s+(?:"([^"]+)"|(\S+))/i
        release[:options] << (Regexp.last_match(1) || Regexp.last_match(2))
      when /\Amakeoptions\s+(?:"([^"]+)"|(\S+))/i
        key, value = (Regexp.last_match(1) || Regexp.last_match(2)).split('=', 2)
        raise ArgumentError, "invalid makeoptions entry: #{line}" unless key && value

        release[:makeoptions][key] = value
      end
    end

    %i[machine cpu ident].each do |key|
      raise ArgumentError, "RELEASE040 has no #{key}" unless release[key]
    end
    release
  end

  def parse_files(*texts, release:)
    enabled = release.fetch(:options).map { |option| option.split('=', 2).first.upcase }
    sources = []
    seen = {}
    texts.each do |text|
      text.each_line do |raw_line|
        line = raw_line.sub(/#.*/, '').strip
        next if line.empty?

        parts = line.split(/\s+/)
        path = parts[0]
        mode = parts[1]
        selected = case mode&.downcase
                   when 'standard'
                     true
                   when 'optional'
                     option = parts[2]
                     raise ArgumentError, "optional file has no option: #{line}" unless option

                     enabled.include?(option.upcase)
                   else
                     raise ArgumentError, "unknown files manifest mode: #{line}"
                   end
        validate_relative_source(path) if selected
        if selected && !seen[path]
          sources << path
          seen[path] = true
        end
      end
    end
    sources
  end

  def rom_capacity(release)
    settings = release.fetch(:options).select { |option| option.split('=', 2).first == 'MEGABIT' }
    raise ArgumentError, 'conflicting MEGABIT release settings' if settings.length > 1
    setting = settings.first
    enabled = setting && (setting == 'MEGABIT' || !Integer(setting.split('=', 2).last, 0).zero?)
    enabled ? 131_072 : 65_536
  rescue TypeError
    raise ArgumentError, 'invalid MEGABIT release setting'
  end

  def release_defines(release)
    defines = ["-D#{release.fetch(:ident)}", "-D#{release.fetch(:cpu)}"]
    release.fetch(:options).each do |option|
      unless option.match?(/\A[A-Za-z_][A-Za-z0-9_]*(?:=[A-Za-z0-9_xX]+)?\z/)
        raise ArgumentError, "unsupported RELEASE040 option: #{option}"
      end
      defines << "-D#{option}"
    end
    defines << '-DMONITOR'
  end

  def standalone_manifest(mach_root, optimization_level: 0)
    unless %w[0 1].include?(optimization_level.to_s)
      raise ArgumentError, 'standalone optimization level must be 0 or 1'
    end
    root = File.realpath(mach_root)
    version_sources = %w[stand/bootvers.c stand/diagvers.c]
    (STAND_REQUIRED_SOURCES + version_sources).each do |relative|
      path = File.join(root, relative)
      raise ArgumentError, "missing NeXTMach source: #{path}" unless File.file?(path)
    end
    {
      'source_root' => root,
      'source_sha256' => STAND_REQUIRED_SOURCES.to_h do |relative|
        [relative, Digest::SHA256.file(File.join(root, relative)).hexdigest]
      end,
      'version_source_sha256' => version_sources.to_h do |relative|
        [relative, Digest::SHA256.file(File.join(root, relative)).hexdigest]
      end,
      'recipe_sha256' => Digest::SHA256.file(File.join(root, 'stand/Makefile')).hexdigest,
      'boot_sources' => STAND_BOOT_SOURCES,
      'diagnostics_sources' => STAND_DIAGNOSTIC_SOURCES,
      'startup_sources' => STAND_STARTUP_SOURCES,
      'libsa_sources' => STAND_LIBSA_SOURCES,
      'libsa_objects' => STAND_LIBSA_OBJECTS,
      'boot_text_address' => '0x4380000',
      'diagnostics_text_address' => '0x4340000',
      'optimization' => optimization_level.to_i
    }
  end

  def validate_relative_source(path)
    parsed = Pathname.new(path)
    if parsed.absolute? || parsed.each_filename.any? { |part| part == '..' } ||
       path.include?("\\") || !path.match?(/\A[A-Za-z0-9_.\/-]+\z/)
      raise ArgumentError, "source path must remain relative to its original tree: #{path}"
    end
  end

  def llvm_string(bytes)
    bytes.gsub(/\\([0-9A-Fa-f]{2})/) { Regexp.last_match(1).to_i(16).chr(Encoding::UTF_8) }
         .gsub('\\\\', '\\')
         .gsub('\\"', '"')
  end

  def split_ir_arguments(arguments)
    result = []
    depth = 0
    start = 0
    arguments.each_char.with_index do |char, index|
      depth += 1 if char == '('
      depth -= 1 if char == ')'
      if char == ',' && depth.zero?
        result << arguments[start...index].strip
        start = index + 1
      end
    end
    result << arguments[start..].strip
    result
  end

  def parse_assym_ir(ir, expected_names: nil, expected_triple: 'm68k-next-nextstep')
    triple = ir[/^target triple = "([^"]+)"$/, 1]
    layout = ir[/^target datalayout = "([^"]+)"$/, 1]
    raise ArgumentError, 'LLVM IR has no target triple' unless triple
    raise ArgumentError, "expected #{expected_triple} target, got #{triple}" unless triple == expected_triple
    unless layout&.match?(/\AE-/) && layout.include?('-p:32:16:32')
      raise ArgumentError, "target datalayout is not big-endian 32-bit M68k: #{layout.inspect}"
    end

    formats = {}
    ir.each_line do |line|
      match = line.match(/^@([.$A-Za-z0-9_]+)\s*=.*?\bc"((?:\\.|[^"])*)"/)
      next unless match

      decoded = llvm_string(match[2]).sub(/\0\z/, '')
      macro = decoded.match(/\A#define\s+([A-Za-z_][A-Za-z0-9_]*)\s+(0x%x|%d)\n\z/)
      formats[match[1]] = macro.captures if macro
    end

    values = {}
    ir.each_line do |line|
      match = line.match(/\bcall\s+i32\s+@printf\((.*)\)(?:\s+#\d+)?\s*$/)
      next unless match

      arguments = split_ir_arguments(match[1])
      format_global = arguments.fetch(0)[/@([.$A-Za-z0-9_]+)/, 1]
      macro = formats[format_global]
      next unless macro

      name, format = macro
      value_arg = arguments.fetch(1)
      value = if (pointer = value_arg.match(/inttoptr\s+\(i32\s+(-?\d+)\s+to\s+ptr\)/))
                pointer[1].to_i
              elsif value_arg.match?(/\bptr(?:\s+[A-Za-z]+)*\s+null\b/)
                0
              elsif (scalar = value_arg.match(/\bi32(?:\s+[A-Za-z]+)*\s+(-?\d+)\b/))
                scalar[1].to_i
              else
                raise ArgumentError, "assym #{name} is not a constant in LLVM IR: #{value_arg}"
              end
      raise ArgumentError, "duplicate assym macro #{name}" if values.key?(name)

      values[name] = [value, format]
    end

    if expected_names
      missing = expected_names - values.keys
      extra = values.keys - expected_names
      raise ArgumentError, "assym IR macro mismatch; missing=#{missing.join(',')} extra=#{extra.join(',')}" unless missing.empty? && extra.empty?
    end
    values
  rescue IndexError
    raise ArgumentError, 'malformed printf call in assym LLVM IR'
  end

  def render_assym_header(values)
    values.map do |name, value_and_format|
      value, format = value_and_format.is_a?(Array) ? value_and_format : [value_and_format, '0x%x']
      rendered = format == '%d' ? value.to_s : "0x#{value.to_s(16)}"
      "#define #{name} #{rendered}\n"
    end.join
  end

  GIT_REVISION_PATTERN = /\A[0-9a-f]{40}\z/.freeze

  def validate_git_revision(revision)
    unless revision.is_a?(String) && revision.match?(GIT_REVISION_PATTERN)
      raise ArgumentError, 'version-source requires a full 40-character lowercase Git revision'
    end
    revision
  end

  def version_source(source, program, git_revision:, dirty: false)
    validate_git_revision(git_revision)

    declaration = /(\bconst\s+char\s+SGS_VERS\[160\]\s*=\s*")((?:\\.|[^"\\])*)("\s*;)/m
    matches = []
    source.scan(declaration) { matches << Regexp.last_match }
    unless matches.length == 1
      raise ArgumentError, 'archived version source must have one SGS_VERS[160] initializer'
    end

    match = matches.first
    literal = match[2]
    expected_prefix = "@(#)PROGRAM:#{program}  PROJECT:mk-108  DEVELOPER:root  BUILT:"
    unless literal.start_with?(expected_prefix) && source.match?(/\bconst\s+char\s+VERS_NUM\[10\]\s*=\s*"108"\s*;/)
      raise ArgumentError, "archived version source does not describe #{program} with VERS_NUM 108"
    end

    # These archived files use only the C newline escape. Reject unfamiliar
    # escapes rather than risk miscounting the fixed-size historical buffer.
    unless literal.scan(/\\n|[^\\]/m).join == literal
      raise ArgumentError, 'archived SGS_VERS initializer has an unsupported C escape'
    end

    label = "LLVM overlay Git: #{git_revision}#{' (dirty)' if dirty}"
    separator = literal.end_with?('\\n') ? '' : "\\n"
    added_contents = "#{separator.gsub('\\n', "\n")}#{label}\n"
    payload_bytes = literal.gsub('\\n', "\n").bytesize + added_contents.bytesize
    if payload_bytes + 1 > 160
      raise ArgumentError, 'generated version identity exceeds SGS_VERS[160] capacity'
    end

    generated = "#{match[1]}#{literal}#{separator}#{label}\\n#{match[3]}"
    source.sub(match[0], generated)
  end

  def check_rom_size(path, maximum)
    raise ArgumentError, "ROM output is missing: #{path}" unless File.file?(path)

    details = rom_allocation(path)
    size = details.fetch('allocation_bytes')
    if size > maximum
      raise ArgumentError,
            "ROM loadable allocation is #{size} bytes (text #{details.fetch('text_bytes')}, " \
            "data #{details.fetch('data_bytes')}, other #{details.fetch('other_loadable_segment_bytes')}); " \
            "maximum is #{maximum}; raw Mach-O file is #{details.fetch('raw_file_size_bytes')} bytes " \
            "with #{details.fetch('linkedit_metadata_bytes')} file bytes and " \
            "#{details.fetch('linkedit_virtual_size_bytes')} virtual bytes in __LINKEDIT"
    end

    size
  end

  def rom_allocation(path)
    raise ArgumentError, "ROM output is missing: #{path}" unless File.file?(path)

    bytes = File.binread(path)
    macho = NeXTPreload.parse_macho(bytes)
    segments = macho.fetch(:segments)
    text, data = segments.first(2)
    first_commands_are_segments = macho.fetch(:commands).first(2).all? do |command|
      command.fetch(:command) == 1
    end
    unless first_commands_are_segments && text && data &&
           text[:name] == '__TEXT' && data[:name] == '__DATA' &&
           segments.count { |segment| segment[:name] == '__TEXT' } == 1 &&
           segments.count { |segment| segment[:name] == '__DATA' } == 1
      raise ArgumentError, 'ROM must begin with __TEXT and __DATA segments'
    end

    text_bytes = text.fetch(:size)
    data_bytes = data.fetch(:size)
    linkedit_segments = segments.select { |segment| segment[:name] == '__LINKEDIT' }
    linkedit_bytes = linkedit_segments.sum { |segment| segment.fetch(:file_size) }
    linkedit_virtual_bytes = linkedit_segments.sum { |segment| segment.fetch(:size) }
    other_bytes = segments.reject do |segment|
      %w[__TEXT __DATA __LINKEDIT].include?(segment[:name])
    end.sum { |segment| segment.fetch(:size) }
    {'raw_file_size_bytes' => bytes.bytesize,
     'text_bytes' => text_bytes,
     'data_bytes' => data_bytes,
     'other_loadable_segment_bytes' => other_bytes,
     'linkedit_metadata_bytes' => linkedit_bytes,
     'linkedit_virtual_size_bytes' => linkedit_virtual_bytes,
     'allocation_bytes' => text_bytes + data_bytes + other_bytes}
  end

  def rom_size_gate(path, maximum)
    return {'kind' => 'PROM-loadable Mach-O segment virtual size', 'outcome' => 'not_run',
            'reason' => 'no linked mon artifact'} unless File.file?(path)

    sizes = rom_allocation(path)
    sizes.merge('kind' => 'PROM-loadable Mach-O segment virtual size',
                'outcome' => sizes.fetch('allocation_bytes') <= maximum ? 'passed' : 'failed',
                'maximum_bytes' => maximum)
  rescue ArgumentError => error
    {'kind' => 'PROM-loadable Mach-O segment virtual size', 'outcome' => 'failed',
     'raw_file_size_bytes' => File.file?(path) ? File.size(path) : nil,
     'maximum_bytes' => maximum, 'error' => error.message}
  end

  def rebuild_archive(archiver:, archive:, objects:)
    raise ArgumentError, 'archive member list must not be empty' if objects.empty?
    missing = objects.reject { |object| File.file?(object) }
    raise ArgumentError, "missing archive object(s): #{missing.join(', ')}" unless missing.empty?

    FileUtils.mkdir_p(File.dirname(archive))
    FileUtils.rm_f(archive)
    _stdout, stderr, status = Open3.capture3(archiver, 'rcs', archive, *objects)
    raise RuntimeError, "archive command failed (#{status.exitstatus}): #{stderr}" unless status.success?

    archive
  end

  def summarize_ninja_log(path, exit_status)
    text = File.read(path)
    actions = text.scan(/^\[(\d+)\/(\d+)\] (.*)$/).map do |done, total, description|
      {'done' => done.to_i, 'total' => total.to_i, 'description' => description}
    end
    failed_outputs = text.lines.filter_map do |line|
      match = line.match(/^FAILED:\s+\[code=(\d+)\]\s+(\S+)/)
      {'code' => match[1].to_i, 'output' => match[2]} if match
    end
    errors = Hash.new { |hash, key| hash[key] = {count: 0, messages: []} }
    text.each_line do |line|
      match = line.match(/^(.+?):(\d+):(\d+): (?:fatal )?error: (.*)$/)
      next unless match

      entry = errors[match[1]]
      entry[:count] += 1
      entry[:messages] << match[4] unless entry[:messages].include?(match[4])
    end
    {
      'log' => File.realpath(path),
      'log_sha256' => Digest::SHA256.file(path).hexdigest,
      'exit_status' => exit_status,
      'outcome' => exit_status.zero? ? 'completed' : 'failed',
      'actions_attempted' => actions.length,
      'action_plan_count' => actions.map { |action| action.fetch('total') }.max,
      'actions' => actions,
      'failed_outputs' => failed_outputs,
      'link_stage_attempted' => text.include?('-fuse-ld='),
      'compiler_errors' => errors.transform_values do |entry|
        {'count' => entry[:count], 'distinct_messages' => entry[:messages].take(4)}
      end,
      'build_stopped' => text.include?('ninja: build stopped')
    }
  end

  def tool_identity(path)
    resolved = File.realpath(path)
    version_output, status = Open3.capture2e(resolved, '--version')
    {
      'path' => resolved,
      'sha256' => Digest::SHA256.file(resolved).hexdigest,
      'version_status' => status.exitstatus,
      'version' => version_output.lines.take(3).join.strip
    }
  end

  def build_receipt(build_dir:, clang:, linker:, archiver:, sysroot:, mach_root:,
                    rom_root:, standalone_log:, rom_log:, standalone_exit:,
                    rom_exit:)
    manifests = {
      'standalone' => File.join(build_dir, 'manifests/standalone.json'),
      'release040' => File.join(build_dir, 'manifests/RELEASE040.json'),
      'assym_provenance' => File.join(build_dir, 'rom/RELEASE040/generated/assym.inputs.json')
    }
    contents = manifests.transform_values { |path| JSON.parse(File.read(path)) }
    overlay_root = File.expand_path('..', __dir__)
    manifest_receipts = {
      'standalone' => {
        'path' => File.realpath(manifests.fetch('standalone')),
        'sha256' => Digest::SHA256.file(manifests.fetch('standalone')).hexdigest,
        'source_sha256' => contents.fetch('standalone').fetch('source_sha256'),
        'recipe_sha256' => contents.fetch('standalone').fetch('recipe_sha256')
      },
      'release040' => {
        'path' => File.realpath(manifests.fetch('release040')),
        'sha256' => Digest::SHA256.file(manifests.fetch('release040')).hexdigest,
        'manifest_sha256' => contents.fetch('release040').fetch('manifest_sha256'),
        'source_sha256' => contents.fetch('release040').fetch('source_sha256')
      },
      'assym_provenance' => {
        'path' => File.realpath(manifests.fetch('assym_provenance')),
        'sha256' => Digest::SHA256.file(manifests.fetch('assym_provenance')).hexdigest
      }
    }
    generated_versions = %w[bootvers.c diagvers.c].to_h do |name|
      path = File.join(build_dir, 'standalone/generated', name)
      entry = {'path' => path, 'present' => File.file?(path)}
      entry['sha256'] = Digest::SHA256.file(path).hexdigest if File.file?(path)
      [name, entry]
    end
    source_identity_path = File.join(build_dir, 'source-input-identity.json')
    {
      'build_directory' => File.realpath(build_dir),
      'source_roots' => {'NeXTMach' => File.realpath(mach_root), 'NeXTROM' => File.realpath(rom_root)},
      'sysroot' => File.realpath(sysroot),
      'overlay' => {
        'files' => %w[CMakeLists.txt README.md lib/check-preload.rb lib/firmware.rb
                      lib/package-rom.rb test/firmware_test.rb
                      test/rom_macho_fixture.rb test/rom_package_test.rb
                      test/standalone-runtime_test.rb test/source-identity.rb
                      test/source-identity_test.rb].to_h do |relative|
          path = File.join(overlay_root, relative)
          [File.realpath(path), Digest::SHA256.file(path).hexdigest]
        end,
        'cmake_cache' => {
          'path' => File.realpath(File.join(build_dir, 'CMakeCache.txt')),
          'sha256' => Digest::SHA256.file(File.join(build_dir, 'CMakeCache.txt')).hexdigest
        }
      },
      'toolchain' => {
        'clang' => tool_identity(clang),
        'linker' => tool_identity(linker),
        'archiver' => tool_identity(archiver)
      },
      'manifests' => manifest_receipts,
      'source_input_identity' => {
        'path' => source_identity_path,
        'present' => File.file?(source_identity_path),
        'sha256' => File.file?(source_identity_path) ? Digest::SHA256.file(source_identity_path).hexdigest : nil
      },
      'assym' => {
        'path' => File.join(build_dir, 'rom/RELEASE040/generated/assym.h'),
        'sha256' => Digest::SHA256.file(File.join(build_dir, 'rom/RELEASE040/generated/assym.h')).hexdigest,
        'provenance_sha256' => Digest::SHA256.file(manifests.fetch('assym_provenance')).hexdigest,
        'target_triple' => contents.fetch('assym_provenance').fetch('target_triple'),
        'target_datalayout' => contents.fetch('assym_provenance').fetch('target_datalayout'),
        'macro_count' => contents.fetch('assym_provenance').fetch('values').length,
        'input_sha256' => contents.fetch('assym_provenance').fetch('input_sha256')
      },
      'attempts' => {
        'boot_and_diagnostics' => summarize_ninja_log(standalone_log, standalone_exit),
        'release040' => summarize_ninja_log(rom_log, rom_exit)
      },
      'artifacts' => {
        'libsa_archive' => File.file?(File.join(build_dir, 'standalone/lib/libsa.a')),
        'boot' => File.file?(File.join(build_dir, 'standalone/bin/boot')),
        'diagnostics' => File.file?(File.join(build_dir, 'standalone/bin/diagnostics')),
        'generated_version_sources' => generated_versions,
        'rom_mon' => File.file?(File.join(build_dir, 'rom/RELEASE040/bin/mon')),
        'rom_historical_allocation_gate' => rom_size_gate(
          File.join(build_dir, 'rom/RELEASE040/bin/mon'),
          rom_capacity(options: contents.fetch('release040').fetch('release').fetch('options'))),
        'prom_payload_check' => 'not implemented; no PROM packaging was produced'
      }
    }
  end

  def generate_assym(clang:, sysroot:, mach_root:, rom_root:, output:, provenance:, release:)
    clang = File.realpath(clang)
    sysroot = File.realpath(sysroot)
    mach_root = File.realpath(mach_root)
    rom_root = File.realpath(rom_root)
    genassym = File.join(rom_root, 'sys/genassym.c')
    raise ArgumentError, "missing original genassym source: #{genassym}" unless File.file?(genassym)
    FileUtils.mkdir_p(File.dirname(output))

    common = [clang, '--target=m68k-next-nextstep', "--sysroot=#{sysroot}",
              '-mcpu=M68040', '-std=gnu89', '-ffreestanding', '-fcommon',
              '-fwritable-strings', '-fno-builtin', '-fno-stack-protector',
              '-fno-pic', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
              '-msoft-float', '-Wno-extra-tokens', '-Wno-error=return-mismatch',
              '-Wno-error=int-conversion', '-Wno-error=incompatible-pointer-types',
              '-Wno-error=incompatible-function-pointer-types',
              *release_defines(release), "-I#{File.dirname(output)}",
              "-I#{rom_root}", "-I#{mach_root}"]
    depout, deperr, depstatus = Open3.capture3(*common, '-M', genassym)
    unless depstatus.success?
      raise RuntimeError, "could not list genassym target inputs (#{depstatus.exitstatus}):\n#{deperr}"
    end
    dependencies = depout.gsub(/\\\n/, ' ').sub(/\A[^:]+:\s*/, '').split(/\s+/).uniq
    dependency_hashes = dependencies.to_h do |path|
      expanded = File.expand_path(path)
      raise ArgumentError, "Clang reported missing genassym input: #{expanded}" unless File.file?(expanded)
      [expanded, Digest::SHA256.file(expanded).hexdigest]
    end

    ir_path = "#{output}.ll"
    stdout, stderr, status = Open3.capture3(*common, '-O1', '-S', '-emit-llvm',
      genassym, '-o', ir_path)
    $stderr.write(stderr)
    unless status.success?
      raise RuntimeError, "target genassym IR compile failed (#{status.exitstatus}):\n#{stdout}"
    end
    ir = File.read(ir_path)
    source_text = File.read(genassym)
    expected = source_text.scan(/"#define\s+([A-Za-z_][A-Za-z0-9_]*)\s+(?:0x%x|%d)\\n"/).flatten
    raise ArgumentError, 'could not recover the complete macro list from original genassym.c' if expected.empty?
    values = parse_assym_ir(ir, expected_names: expected)
    File.write(output, render_assym_header(values))
    report = {
      'method' => 'Clang target LLVM IR constant-folding; no M68k host program executed',
      'target_triple' => ir[/^target triple = "([^"]+)"$/, 1],
      'target_datalayout' => ir[/^target datalayout = "([^"]+)"$/, 1],
      'clang' => clang,
      'clang_version' => ir[/^!\d+ = !\{!"clang version ([^"]+)"\}/, 1],
      'release_options' => release.fetch(:options),
      'defines' => release_defines(release),
      'ir_compile_flags' => common.drop(1) + %w[-O1 -S -emit-llvm],
      'include_search_order' => [File.dirname(output), rom_root, mach_root],
      'genassym_sha256' => Digest::SHA256.file(genassym).hexdigest,
      'input_sha256' => dependency_hashes,
      'llvm_ir_sha256' => Digest::SHA256.file(ir_path).hexdigest,
      'assym_sha256' => Digest::SHA256.file(output).hexdigest,
      'values' => values.transform_values(&:first)
    }
    File.write(provenance, JSON.pretty_generate(report) + "\n")
    dep_inputs = (dependency_hashes.keys + [File.realpath(__FILE__),
      File.join(rom_root, 'conf/RELEASE040')]).uniq
    dep_escape = ->(path) { path.gsub(' ', '\\ ') }
    targets = [output, provenance, ir_path].map(&dep_escape).join(' ')
    File.write("#{output}.d", "#{targets}: #{dep_inputs.map(&dep_escape).join(' ')}\n")
  end

  def run_cli(arguments)
    command = arguments.shift
    case command
    when 'compiler-rt-builtins'
      options = {}
      OptionParser.new do |parser|
        parser.on('--clang PATH') { |value| options[:clang] = value }
        parser.on('--llvm-nm PATH') { |value| options[:llvm_nm] = value }
        parser.on('--toolchain-root PATH') { |value| options[:toolchain_root] = value }
      end.parse!(arguments)
      required = %i[clang llvm_nm toolchain_root]
      missing = required.reject { |key| options[key] }
      raise ArgumentError, "compiler-rt-builtins requires #{missing.join(', ')}" unless missing.empty?

      puts compiler_rt_builtins(**options)
    when 'standalone-manifest'
      options = {optimization_level: '0'}
      OptionParser.new do |parser|
        parser.on('--mach-root PATH') { |value| options[:mach_root] = value }
        parser.on('--output PATH') { |value| options[:output] = value }
        parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
      end.parse!(arguments)
      raise ArgumentError, 'standalone-manifest requires --mach-root and --output' unless options.values_at(:mach_root, :output).all?
      File.write(options[:output], JSON.pretty_generate(
        standalone_manifest(options[:mach_root], optimization_level: options[:optimization_level])) + "\n")
    when 'release-manifest'
      options = {}
      OptionParser.new do |parser|
        parser.on('--release PATH') { |value| options[:release] = value }
        parser.on('--files PATH') { |value| options[:files] = value }
        parser.on('--files-next PATH') { |value| options[:files_next] = value }
        parser.on('--rom-root PATH') { |value| options[:rom_root] = value }
        parser.on('--output PATH') { |value| options[:output] = value }
      end.parse!(arguments)
      required = %i[release files files_next rom_root output]
      raise ArgumentError, "release-manifest requires #{required.map { |key| "--#{key.to_s.tr('_', '-')}" }.join(' ')}" unless required.all? { |key| options[key] }
      release = parse_release(File.read(options[:release]))
      sources = parse_files(File.read(options[:files]), File.read(options[:files_next]), release: release)
      missing = sources.reject { |source| File.file?(File.join(options[:rom_root], source)) }
      raise ArgumentError, "RELEASE040 manifest references missing source(s): #{missing.join(', ')}" unless missing.empty?
      output = {
        'release' => release,
        'rom_capacity_bytes' => rom_capacity(release),
        'defines' => release_defines(release),
        'sources' => sources,
        'manifest_sha256' => [options[:release], options[:files], options[:files_next]].to_h do |path|
          [File.realpath(path), Digest::SHA256.file(path).hexdigest]
        end,
        'source_sha256' => sources.to_h do |source|
          [source, Digest::SHA256.file(File.join(options[:rom_root], source)).hexdigest]
        end
      }
      File.write(options[:output], JSON.pretty_generate(output) + "\n")
    when 'version-source'
      options = {dirty: false}
      OptionParser.new do |parser|
        parser.on('--program NAME') { |value| options[:program] = value }
        parser.on('--input PATH') { |value| options[:input] = value }
        parser.on('--output PATH') { |value| options[:output] = value }
        parser.on('--git-revision HASH') { |value| options[:git_revision] = value }
        parser.on('--dirty') { options[:dirty] = true }
      end.parse!(arguments)
      unless options.values_at(:program, :input, :output, :git_revision).all?
        raise ArgumentError, 'version-source requires --program, --input, --output and --git-revision'
      end
      source = version_source(File.read(options[:input]), options[:program],
                              git_revision: options[:git_revision], dirty: options[:dirty])
      File.write(options[:output], source)
    when 'check-rom-size'
      options = {}
      OptionParser.new do |parser|
        parser.on('--input PATH') { |value| options[:input] = value }
        parser.on('--maximum BYTES', Integer) { |value| options[:maximum] = value }
      end.parse!(arguments)
      raise ArgumentError, 'check-rom-size requires --input and --maximum' unless options.values_at(:input, :maximum).all?
      size = check_rom_size(options[:input], options[:maximum])
      details = rom_allocation(options[:input])
      puts "RELEASE040 loadable allocation PASS: #{size} <= #{options[:maximum]} bytes " \
           "(text #{details.fetch('text_bytes')}, data #{details.fetch('data_bytes')}, " \
           "other #{details.fetch('other_loadable_segment_bytes')}; " \
           "raw file #{details.fetch('raw_file_size_bytes')}, " \
           "__LINKEDIT metadata #{details.fetch('linkedit_metadata_bytes')})"
    when 'archive'
      options = {objects: []}
      OptionParser.new do |parser|
        parser.on('--archiver PATH') { |value| options[:archiver] = value }
        parser.on('--archive PATH') { |value| options[:archive] = value }
        parser.on('--object PATH') { |value| options[:objects] << value }
      end.parse!(arguments)
      required = %i[archiver archive]
      raise ArgumentError, 'archive requires --archiver, --archive and at least one --object' unless required.all? { |key| options[key] } && !options[:objects].empty?
      rebuild_archive(**options)
    when 'receipt'
      options = {}
      OptionParser.new do |parser|
        parser.on('--build-dir PATH') { |value| options[:build_dir] = value }
        parser.on('--clang PATH') { |value| options[:clang] = value }
        parser.on('--linker PATH') { |value| options[:linker] = value }
        parser.on('--archiver PATH') { |value| options[:archiver] = value }
        parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
        parser.on('--mach-root PATH') { |value| options[:mach_root] = value }
        parser.on('--rom-root PATH') { |value| options[:rom_root] = value }
        parser.on('--standalone-log PATH') { |value| options[:standalone_log] = value }
        parser.on('--rom-log PATH') { |value| options[:rom_log] = value }
        parser.on('--standalone-exit STATUS', Integer) { |value| options[:standalone_exit] = value }
        parser.on('--rom-exit STATUS', Integer) { |value| options[:rom_exit] = value }
        parser.on('--output PATH') { |value| options[:output] = value }
      end.parse!(arguments)
      required = %i[build_dir clang linker archiver sysroot mach_root rom_root
                    standalone_log rom_log standalone_exit rom_exit output]
      raise ArgumentError, "receipt requires #{required.map { |key| "--#{key.to_s.tr('_', '-')}" }.join(' ')}" unless required.all? { |key| options.key?(key) }
      receipt = build_receipt(**options.reject { |key, _value| key == :output })
      File.write(options[:output], JSON.pretty_generate(receipt) + "\n")
    when 'generate-assym'
      options = {}
      OptionParser.new do |parser|
        parser.on('--clang PATH') { |value| options[:clang] = value }
        parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
        parser.on('--mach-root PATH') { |value| options[:mach_root] = value }
        parser.on('--rom-root PATH') { |value| options[:rom_root] = value }
        parser.on('--release PATH') { |value| options[:release] = value }
        parser.on('--output PATH') { |value| options[:output] = value }
        parser.on('--provenance PATH') { |value| options[:provenance] = value }
      end.parse!(arguments)
      required = %i[clang sysroot mach_root rom_root release output provenance]
      raise ArgumentError, "generate-assym requires #{required.map { |key| "--#{key.to_s.tr('_', '-')}" }.join(' ')}" unless required.all? { |key| options[key] }
      release = parse_release(File.read(options[:release]))
      generate_assym(**options.merge(release: release))
    else
      raise ArgumentError, "unknown firmware helper command: #{command}"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    NextFirmware.run_cli(ARGV)
  rescue StandardError => error
    warn "firmware helper: #{error.message}"
    exit 1
  end
end
