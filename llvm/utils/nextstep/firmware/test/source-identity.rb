#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'
require 'fileutils'
require_relative '../lib/firmware'

module NextFirmwareSourceIdentity
  module_function

  def require_condition(condition, message)
    raise ArgumentError, message unless condition
  end

  def verify_version_copy(path:, original_path:, program:, git_revision:, dirty:)
    require_condition(File.file?(path), "generated version source is missing: #{path}")
    require_condition(File.file?(original_path), "archived version source is missing: #{original_path}")

    original = File.binread(original_path)
    expected = NextFirmware.version_source(original, program,
                                           git_revision: git_revision, dirty: dirty)
    generated = File.binread(path)
    require_condition(generated == expected,
                      "generated version source does not match the authorized version-source transformation: #{path}")

    {
      'path' => File.realpath(path),
      'original_path' => File.realpath(original_path),
      'original_sha256' => Digest::SHA256.hexdigest(original),
      'sha256' => Digest::SHA256.hexdigest(generated),
      'program' => program,
      'git_revision' => git_revision,
      'dirty' => dirty
    }
  end

  def identity(ninja:, build_dir:, mach_root:, rom_root:, libc_root:, output:,
               git_revision:, dirty: false)
    build = File.realpath(build_dir)
    mach = File.realpath(mach_root)
    rom = File.realpath(rom_root)
    libc = File.realpath(libc_root)
    stand_manifest_path = File.join(build, 'manifests/standalone.json')
    rom_manifest_path = File.join(build, 'manifests/RELEASE040.json')
    stand = JSON.parse(File.read(stand_manifest_path))
    release = JSON.parse(File.read(rom_manifest_path))

    command_text, stderr, status = Open3.capture3(ninja, '-C', build, '-t', 'commands',
                                                 'boot', 'diagnostics', 'release040',
                                                 'rom-package-probe')
    require_condition(status.success?, "ninja -t commands failed: #{stderr.strip}")
    commands = command_text.lines.map(&:strip).reject(&:empty?)
    require_condition(commands.none? do |command|
      command.match?(/prepare-(?:standalone|rom)|translate-only|\.translated\.s|adapted source/i)
    end, 'Ninja command graph still contains a source-rewriting adapter')

    target_query, query_stderr, query_status = Open3.capture3(
      ninja, '-C', build, '-t', 'query', 'original-source-identity')
    require_condition(query_status.success?,
                      "ninja query for source identity target failed: #{query_stderr.strip}")
    target_dependencies = target_query.lines
                                      .drop_while { |line| !line.match?(/^\s+input:/) }
                                      .drop(1)
                                      .take_while { |line| !line.match?(/^\s+outputs:/) }
                                      .map(&:strip)
    expected_target_dependencies = %w[
      CMakeFiles/original-source-identity
      standalone/generated/bootvers.c
      standalone/generated/diagvers.c
    ]
    require_condition(target_dependencies.sort == expected_target_dependencies.sort,
                      "source identity target must depend only on generated version sources, got: " \
                      "#{target_dependencies.join(', ')}")

    compile_inputs = []
    compile_commands = []
    commands.each do |command|
      tokens = Shellwords.split(command)
      next if tokens.empty?
      clang_index = tokens.index do |token|
        File.basename(token).match?(/\Aclang(?:-[0-9.]+)?\z/)
      end
      next unless clang_index
      tokens = tokens.drop(clang_index)

      compile_index = tokens.index('-c')
      next unless compile_index && tokens[compile_index + 1]

      input = File.expand_path(tokens[compile_index + 1])
      compile_inputs << input
      compile_commands << {'input' => input, 'argv' => tokens}
    end
    compile_inputs.uniq!

    expected = []
    stand.fetch('source_sha256').each do |relative, expected_sha|
      path = File.join(mach, relative)
      require_condition(File.file?(path), "missing original standalone input: #{path}")
      actual = Digest::SHA256.file(path).hexdigest
      require_condition(actual == expected_sha, "standalone source changed since manifest: #{relative}")
      expected << File.expand_path(path)
    end
    release.fetch('source_sha256').each do |relative, expected_sha|
      path = File.join(rom, relative)
      require_condition(File.file?(path), "missing original RELEASE040 input: #{path}")
      actual = Digest::SHA256.file(path).hexdigest
      require_condition(actual == expected_sha, "RELEASE040 source changed since manifest: #{relative}")
      expected << File.expand_path(path)
    end

    memcpy_source = File.join(libc, 'next/ansi/memcpy.s')
    memcpy_makefile = File.join(libc, 'next/ansi/Makefile')
    require_condition(Digest::SHA256.file(memcpy_source).hexdigest == NextFirmware::MEMCPY_SOURCE_SHA256,
                      'original NeXTSrc memcpy.s hash changed')
    require_condition(Digest::SHA256.file(memcpy_makefile).hexdigest == NextFirmware::MEMCPY_MAKEFILE_SHA256,
                      'original NeXTSrc libc Makefile hash changed')
    expected << File.expand_path(memcpy_source)

    version_specs = {
      'bootvers.c' => ['boot', 'stand/bootvers.c'],
      'diagvers.c' => ['diag', 'stand/diagvers.c']
    }
    generated_version_receipts = version_specs.map do |name, (program, original_relative)|
      original = File.join(mach, original_relative)
      expected_sha = stand.fetch('version_source_sha256').fetch(original_relative)
      require_condition(Digest::SHA256.file(original).hexdigest == expected_sha,
                        "archived version source changed since manifest: #{original_relative}")
      generated = File.expand_path(File.join(build, 'standalone/generated', name))
      [generated, verify_version_copy(path: generated, original_path: original,
                                      program: program, git_revision: git_revision,
                                      dirty: dirty)]
    end
    generated_versions = generated_version_receipts.map(&:first)
    test_assembly = File.expand_path(File.join(File.dirname(__dir__), 'test/rom-package-probe.s'))
    expected.concat(generated_versions)
    expected << test_assembly
    missing = expected - compile_inputs
    unexpected = compile_inputs - expected
    require_condition(missing.empty?, "Ninja compile graph omits inputs: #{missing.join(', ')}")
    require_condition(unexpected.empty?, "Ninja compile graph has non-original inputs: #{unexpected.join(', ')}")

    compile_commands.each do |entry|
      path = entry.fetch('input')
      next unless path.end_with?('.s')
      next if path == test_assembly

      argv = entry.fetch('argv')
      require_condition(argv.include?('-DASSEMBLER') && argv.each_cons(2).any? { |pair| pair == %w[-x assembler-with-cpp] },
                        "original assembly is not passed through the Makefile-style CPP path: #{path}")
    end

    genassym = File.join(rom, 'sys/genassym.c')
    generator_command = commands.find { |command| command.include?('generate-assym') }
    generator_source = File.read(File.expand_path('../lib/firmware.rb', __dir__))
    require_condition(generator_command && generator_command.include?(rom) &&
                      generator_source.include?("File.join(rom_root, 'sys/genassym.c')"),
                      'Ninja command graph no longer generates assym from original sys/genassym.c')

    output_path = File.expand_path(output)
    require_condition(NextFirmware.path_within?(output_path, build),
                      'source identity receipt must remain in the selected build directory')
    FileUtils.mkdir_p(File.dirname(output_path))
    report = {
      'schema' => 'next-firmware-source-identity-v1',
      'status' => 'passed',
      'build_directory' => build,
      'manifests' => {
        'standalone' => {'path' => stand_manifest_path,
                         'sha256' => Digest::SHA256.file(stand_manifest_path).hexdigest},
        'release040' => {'path' => rom_manifest_path,
                         'sha256' => Digest::SHA256.file(rom_manifest_path).hexdigest}
      },
      'original_makefiles' => {
        File.join(mach, 'stand/Makefile') => Digest::SHA256.file(File.join(mach, 'stand/Makefile')).hexdigest,
        File.join(rom, 'conf/Makefile') => Digest::SHA256.file(File.join(rom, 'conf/Makefile')).hexdigest,
        memcpy_makefile => Digest::SHA256.file(memcpy_makefile).hexdigest
      },
      'compiled_inputs' => compile_commands.map do |entry|
        path = entry.fetch('input')
        require_condition(File.file?(path), "compiler input source is missing: #{path}")
        {'path' => path,
         'sha256' => Digest::SHA256.file(path).hexdigest,
         'argv' => entry.fetch('argv')}
      end,
      'identity_target_dependencies' => target_dependencies,
      'generated_source_exceptions' => generated_version_receipts.map do |_path, receipt|
        receipt.merge('authorization' => 'approved Git revision suffix in archived firmware version string')
      end,
      'makefile_generated_header' => {
        'source' => genassym,
        'source_sha256' => Digest::SHA256.file(genassym).hexdigest,
        'recipe' => 'RELEASE040 assym values extracted from original genassym.c LLVM IR'
      },
      'source_rewriting_commands' => 0,
      'ninja_command_graph_sha256' => Digest::SHA256.hexdigest(command_text)
    }
    File.write(output_path, JSON.pretty_generate(report) + "\n")
    puts "Original source identity PASS: #{compile_commands.length} compiler commands, " \
         "#{compile_inputs.length} distinct inputs; receipt #{output_path}"
    report
  end

  def run(arguments)
    options = {}
    OptionParser.new do |parser|
      parser.on('--ninja PATH') { |value| options[:ninja] = value }
      parser.on('--build-dir PATH') { |value| options[:build_dir] = value }
      parser.on('--mach-root PATH') { |value| options[:mach_root] = value }
      parser.on('--rom-root PATH') { |value| options[:rom_root] = value }
      parser.on('--libc-root PATH') { |value| options[:libc_root] = value }
      parser.on('--output PATH') { |value| options[:output] = value }
      parser.on('--git-revision HASH') { |value| options[:git_revision] = value }
      parser.on('--dirty') { options[:dirty] = true }
    end.parse!(arguments)
    options[:dirty] = false unless options.key?(:dirty)
    required = %i[ninja build_dir mach_root rom_root libc_root output git_revision]
    missing = required.reject { |key| options[key] }
    raise ArgumentError, "source identity requires #{missing.join(', ')}" unless missing.empty?
    raise ArgumentError, "unexpected arguments: #{arguments.join(' ')}" unless arguments.empty?

    identity(**options)
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    NextFirmwareSourceIdentity.run(ARGV)
  rescue StandardError => error
    warn "source-identity: #{error.message}"
    exit 1
  end
end
