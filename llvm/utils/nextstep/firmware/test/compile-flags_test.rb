#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'optparse'
require 'open3'
require 'shellwords'
require 'fileutils'

module NextFirmwareCompileFlagsTest
  module_function

  C_FLAGS = '-DROUTING_C_ONE=1 -DROUTING_C_TWO=2'
  ASM_FLAGS = '-DROUTING_ASM_ONE=1'

  def require_condition(condition, message)
    raise ArgumentError, message unless condition
  end

  def configure(options, name, c_flags: nil, asm_flags: nil)
    build = File.join(options.fetch(:scratch_root), name)
    FileUtils.mkdir_p(options.fetch(:scratch_root))
    command = [options.fetch(:cmake), '-G', 'Ninja', '-S', options.fetch(:source_dir),
               '-B', build,
               "-DNEXT_MACH_ROOT=#{options.fetch(:mach_root)}",
               "-DNEXT_ROM_ROOT=#{options.fetch(:rom_root)}",
               "-DNEXT_LIBC_ROOT=#{options.fetch(:libc_root)}",
               "-DNEXT_SYSROOT=#{options.fetch(:sysroot)}",
               "-DNEXT_TOOLCHAIN_ROOT=#{options.fetch(:toolchain_root)}",
               '-DNEXT_OPTIMIZATION_LEVEL=0']
    command << "-DNEXT_FIRMWARE_C_FLAGS=#{c_flags}" unless c_flags.nil?
    command << "-DNEXT_FIRMWARE_ASM_FLAGS=#{asm_flags}" unless asm_flags.nil?
    _stdout, stderr, status = Open3.capture3(*command)
    require_condition(status.success?, "#{name} configure failed: #{stderr.strip}")
    build
  end

  def cache_value(build, key)
    line = File.readlines(File.join(build, 'CMakeCache.txt')).find do |entry|
      entry.start_with?("#{key}:")
    end
    line&.split('=', 2)&.last&.strip
  end

  def commands(options, build)
    stdout, stderr, status = Open3.capture3(options.fetch(:ninja), '-C', build,
                                           '-t', 'commands', 'boot', 'diagnostics',
                                           'release040')
    require_condition(status.success?, "ninja command graph failed: #{stderr.strip}")
    stdout.lines.map(&:strip).reject(&:empty?)
  end

  def compile_commands(command_lines)
    command_lines.filter_map do |command|
      tokens = Shellwords.split(command)
      clang_index = tokens.index do |token|
        File.basename(token).match?(/\Aclang(?:-[0-9.]+)?\z/)
      end
      next unless clang_index

      argv = tokens.drop(clang_index)
      compile_index = argv.index('-c')
      next unless compile_index && argv[compile_index + 1]

      {'source' => argv[compile_index + 1], 'argv' => argv, 'command' => command}
    end
  end

  def verify_default_profile(options)
    build = configure(options, 'default')
    require_condition(cache_value(build, 'NEXT_FIRMWARE_C_FLAGS') == '',
                      'C compatibility flags must default to an empty cache value')
    require_condition(cache_value(build, 'NEXT_FIRMWARE_ASM_FLAGS') == '',
                      'assembly compatibility flags must default to an empty cache value')
    lines = commands(options, build)
    require_condition(lines.none? { |line| line.include?('ROUTING_') },
                      'default compile graph unexpectedly contains compatibility probe flags')
  end

  def verify_routed_profile(options)
    build = configure(options, 'routed', c_flags: C_FLAGS, asm_flags: ASM_FLAGS)
    lines = commands(options, build)
    compiled = compile_commands(lines)
    c_commands = compiled.select { |entry| entry.fetch('source').end_with?('.c') }
    asm_commands = compiled.select { |entry| entry.fetch('source').end_with?('.s') }
    require_condition(c_commands.any? && asm_commands.any?,
                      'command graph must include original C and assembly inputs')

    c_commands.each do |entry|
      argv = entry.fetch('argv')
      require_condition(argv.include?('-DROUTING_C_ONE=1') && argv.include?('-DROUTING_C_TWO=2'),
                        "C flags missing from #{entry.fetch('source')}")
      require_condition(!argv.include?('-DROUTING_ASM_ONE=1'),
                        "assembly-only flag leaked into C compile #{entry.fetch('source')}")
    end
    asm_commands.each do |entry|
      argv = entry.fetch('argv')
      require_condition(argv.include?('-DROUTING_ASM_ONE=1'),
                        "assembly flag missing from #{entry.fetch('source')}")
      require_condition(!argv.include?('-DROUTING_C_ONE=1') &&
                        !argv.include?('-DROUTING_C_TWO=2'),
                        "C-only flag leaked into assembly compile #{entry.fetch('source')}")
    end

    memcpy = asm_commands.find { |entry| entry.fetch('source').end_with?('/next/ansi/memcpy.s') }
    require_condition(memcpy, 'original NeXTSrc memcpy.s compile is missing from the graph')
    generated_version = c_commands.find do |entry|
      entry.fetch('source').end_with?('/standalone/generated/bootvers.c')
    end
    require_condition(generated_version,
                      'generated standalone version C compile is missing from the graph')
    rom_source = c_commands.find { |entry| entry.fetch('source').end_with?('/sys/main.c') }
    require_condition(rom_source, 'original RELEASE040 C compile is missing from the graph')

    generator = lines.find { |line| line.include?('generate-assym') }
    expected_generator_argument = "--c-flags=#{C_FLAGS}"
    require_condition(generator && Shellwords.split(generator).include?(expected_generator_argument),
                      'ROM genassym command does not receive the configured C flags')
  end

  def run(arguments)
    options = {}
    OptionParser.new do |parser|
      parser.on('--cmake PATH') { |value| options[:cmake] = value }
      parser.on('--ninja PATH') { |value| options[:ninja] = value }
      parser.on('--source-dir PATH') { |value| options[:source_dir] = value }
      parser.on('--mach-root PATH') { |value| options[:mach_root] = value }
      parser.on('--rom-root PATH') { |value| options[:rom_root] = value }
      parser.on('--libc-root PATH') { |value| options[:libc_root] = value }
      parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
      parser.on('--toolchain-root PATH') { |value| options[:toolchain_root] = value }
      parser.on('--scratch-root PATH') { |value| options[:scratch_root] = value }
    end.parse!(arguments)
    required = %i[cmake ninja source_dir mach_root rom_root libc_root sysroot toolchain_root scratch_root]
    missing = required.reject { |key| options.key?(key) }
    raise ArgumentError, "missing compile-flags test option(s): #{missing.join(', ')}" unless missing.empty?

    verify_default_profile(options)
    verify_routed_profile(options)
    puts 'Firmware compile flag routing tests passed (default empty, C, assembly, memcpy.s, generated C, RELEASE040 genassym)'
  end
end

NextFirmwareCompileFlagsTest.run(ARGV) if $PROGRAM_NAME == __FILE__
