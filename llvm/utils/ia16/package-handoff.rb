#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'find'
require 'json'
require 'open3'

module IA16HandoffPackage
  MANIFEST = 'IA16-HANDOFF.json'
  INSTALL_TARGETS = %w[
    install-clang install-lld install-clang-resource-headers install-llvm-ia16-boot
    install-llvm-ar install-llvm-nm install-llvm-objcopy
    install-llvm-objdump install-llvm-readobj install-builtins-ia16-none-elf
    install-builtins-ia16-none-elf-tiny install-builtins-ia16-none-elf-medium
    install-builtins-ia16-none-elf-compact install-builtins-ia16-none-elf-large
  ].freeze
  TOOLS = %w[
    bin/clang bin/ld.lld bin/llvm-ia16-boot bin/llvm-ar bin/llvm-nm bin/llvm-objcopy
    bin/llvm-objdump bin/llvm-readobj
  ].freeze
  HEADERS = %w[ia16intrin.h stddef.h stdint.h].freeze
  MODELS = {
    'tiny' => %w[near near], 'small' => %w[near near], 'medium' => %w[far near],
    'compact' => %w[near far], 'large' => %w[far far]
  }.freeze
  TARGET_FLAGS = %w[
    --target=ia16-pc-msdos -march=8086 -mmemory-model=small
  ].freeze

  def self.capture!(environment, *command)
    stdout, stderr, status = Open3.capture3(environment, *command)
    return stdout if status.success?

    abort "command failed (#{command.join(' ')}):\n#{stdout}#{stderr}"
  end

  def self.within_prefix!(path, prefix, label)
    resolved = File.realpath(path)
    resolved_prefix = File.realpath(prefix)
    abort "#{label} escaped the installed prefix: #{resolved}" unless
      resolved.start_with?(resolved_prefix + File::SEPARATOR)
    resolved
  end

  def self.refuse_existing_publish!(prefix)
    current = File.expand_path(prefix)
    loop do
      marker = File.join(current, MANIFEST)
      if File.file?(marker) || File.symlink?(marker)
        abort "refusing to alter a published immutable handoff at #{marker}; choose a new prefix"
      end
      parent = File.dirname(current)
      break if parent == current
      current = parent
    end

    abort "handoff prefix already exists; choose a new prefix: #{prefix}" if
      File.exist?(prefix) || File.symlink?(prefix)
    staging = "#{prefix}.staging"
    abort "handoff staging path already exists; inspect it before retrying: #{staging}" if
      File.exist?(staging) || File.symlink?(staging)
  end

  def self.configuration(build, source)
    cache_path = File.join(build, 'CMakeCache.txt')
    abort "missing CMake cache: #{cache_path}" unless File.file?(cache_path)
    cache = File.read(cache_path)
    source_home = cache[/^CMAKE_HOME_DIRECTORY:INTERNAL=(.+)$/, 1]
    install_prefix = cache[/^CMAKE_INSTALL_PREFIX:PATH=(.+)$/, 1]
    abort 'CMake cache does not identify CMAKE_HOME_DIRECTORY' unless source_home
    abort 'CMake cache does not identify CMAKE_INSTALL_PREFIX' unless install_prefix

    expected_source_home = File.join(source, 'llvm')
    abort 'build and source arguments do not refer to the same LLVM checkout' unless
      File.realpath(source_home) == File.realpath(expected_source_home)
    abort "CMAKE_INSTALL_PREFIX must be absolute: #{install_prefix}" unless
      install_prefix.start_with?(File::SEPARATOR)
    relative_prefix = install_prefix.sub(%r{\A/+}, '')
    abort "unsafe CMAKE_INSTALL_PREFIX: #{install_prefix}" if
      relative_prefix.empty? || relative_prefix.split(File::SEPARATOR).include?('..')
    relative_prefix
  end

  def self.source_revision!(source)
    revision = capture!({}, 'git', '-C', source, 'rev-parse', 'HEAD').strip
    abort "invalid source revision: #{revision}" unless revision.match?(/\A[0-9a-f]{40}\z/i)
    status = capture!({}, 'git', '-C', source, 'status', '--porcelain=v1',
                      '--untracked-files=all')
    unexpected = status.lines.map(&:chomp).reject { |line| line == '?? .ninja_log' }
    unless unexpected.empty?
      abort "source checkout has tracked changes or untracked files beyond root .ninja_log:\n" \
        "#{unexpected.join("\n")}"
    end
    revision
  end

  def self.verify_headers!(prefix, clang, resource_dir)
    source = (HEADERS.map { |header| "#include <#{header}>" } + [
      '_Static_assert(sizeof(size_t) == 2, "expected the IA-16 size_t ABI");',
      '_Static_assert(sizeof(uint32_t) == 4, "expected uint32_t");'
    ]).join("\n") + "\n"
    environment = %w[CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH OBJC_INCLUDE_PATH SDKROOT].to_h do |name|
      [name, nil]
    end
    command = [clang, *TARGET_FLAGS, '-std=gnu23', '-ffreestanding',
               '-nostdlibinc', '-fsyntax-only', '-H', '-x', 'c', '-']
    stdout, stderr, status = Open3.capture3(environment, *command, stdin_data: source)
    abort "relocated IA-16 header probe failed:\n#{stdout}#{stderr}" unless status.success?

    traced_paths = stderr.lines.filter_map do |line|
      match = line.match(/^\.+\s+(.+?)\s*$/)
      match && match[1]
    end
    include_dir = File.join(resource_dir, 'include')
    header_paths = {}
    HEADERS.each do |header|
      expected = File.join(include_dir, header)
      abort "missing installed resource header: #{expected}" unless File.file?(expected)
      real_expected = File.realpath(expected)
      actual = traced_paths.find do |path|
        File.basename(path) == header && File.realpath(path) == real_expected
      end
      abort "Clang did not resolve #{header} from the relocated resource directory" unless actual
      header_paths[header] = real_expected.delete_prefix(File.realpath(prefix) + File::SEPARATOR)
    end
    traced_paths.each do |path|
      within_prefix!(path, prefix, 'header include')
    end
    header_paths
  end

  def self.files_and_links(prefix)
    files = {}
    links = {}
    Find.find(prefix).to_a.sort.each do |path|
      relative = path.delete_prefix(prefix + File::SEPARATOR)
      next if relative.empty? || relative == MANIFEST
      if File.symlink?(path)
        links[relative] = File.readlink(path)
      elsif File.file?(path)
        files[relative] = {
          bytes: File.size(path),
          sha256: Digest::SHA256.file(path).hexdigest
        }
      end
    end
    [files, links]
  end

  def self.make_read_only(prefix)
    paths = Find.find(prefix).to_a.reject { |path| path == prefix }
    paths.sort_by { |path| [-path.count(File::SEPARATOR), path] }.each do |path|
      next if File.symlink?(path)
      mode = File.stat(path).mode
      File.chmod(mode & ~0o222, path)
    end
    File.chmod(File.stat(prefix).mode & ~0o222, prefix)
  end

  def self.package(build_arg, source_arg, prefix_arg)
    build = File.realpath(build_arg)
    source = File.realpath(source_arg)
    prefix = File.expand_path(prefix_arg)
    abort "handoff prefix must be absolute: #{prefix_arg}" unless prefix_arg.start_with?(File::SEPARATOR)
    refuse_existing_publish!(prefix)

    relative_install_prefix = configuration(build, source)
    revision = source_revision!(source)
    parent = File.dirname(prefix)
    FileUtils.mkdir_p(parent)
    staging = "#{prefix}.staging"
    FileUtils.mkdir_p(staging)

    success = system({ 'DESTDIR' => staging }, 'ninja', '-C', build, *INSTALL_TARGETS)
    abort 'Ninja install failed; staged files are retained for inspection' unless success && $?.success?

    staged_prefix = File.expand_path(File.join(staging, relative_install_prefix))
    abort "staged install prefix escaped DESTDIR: #{staged_prefix}" unless
      staged_prefix.start_with?(staging + File::SEPARATOR)
    abort "Ninja did not install the configured prefix: #{staged_prefix}" unless
      File.directory?(staged_prefix)
    abort "staged install already contains #{MANIFEST}" if
      File.exist?(File.join(staged_prefix, MANIFEST))

    FileUtils.mv(staged_prefix, prefix)
    FileUtils.rm_rf(staging)

    clang = File.join(prefix, 'bin/clang')
    TOOLS.each do |tool|
      path = File.join(prefix, tool)
      abort "required handoff tool is missing: #{path}" unless File.file?(path)
    end
    boot_modules = Dir.glob(File.join(prefix, '**', 'IA16Boot.cmake'))
    abort 'required IA16 boot CMake module is missing or ambiguous' unless boot_modules.one? && File.file?(boot_modules.first)

    version = capture!({}, clang, '--version')
    abort "installed Clang does not identify source revision #{revision}" unless version.include?(revision)
    resource_dir = capture!({}, clang, '-print-resource-dir').strip
    resource_dir = within_prefix!(resource_dir, prefix, 'Clang resource directory')
    abort "Clang resource directory is missing: #{resource_dir}" unless File.directory?(resource_dir)
    header_paths = verify_headers!(prefix, clang, resource_dir)

    runtimes = MODELS.to_h do |model, (code, data)|
      flags = ['--target=ia16-pc-msdos', '-march=8086', "-mmemory-model=#{model}"]
      query = capture!({}, clang, *flags, '--rtlib=compiler-rt', '-print-libgcc-file-name').strip
      subdir = model == 'small' ? 'baremetal' : "baremetal/#{model}"
      expected = File.join(resource_dir, 'lib', subdir, 'libclang_rt.builtins-ia16.a')
      abort "#{model} query selected an unexpected archive: #{query}" unless
        File.expand_path(query) == expected
      runtime = within_prefix!(query, prefix, "#{model} IA-16 compiler-rt archive")
      abort "#{model} IA-16 compiler-rt archive is missing: #{runtime}" unless File.file?(runtime)
      [model, {
        runtime_query_result: runtime.delete_prefix(File.realpath(prefix) + File::SEPARATOR),
        runtime_abi: "8086 #{model}-model #{code}-code/#{data}-data ABI",
        code_pointers: code, data_pointers: data
      }]
    end

    files, links = files_and_links(prefix)
    required = TOOLS + runtimes.values.map { |entry| entry.fetch(:runtime_query_result) } +
      header_paths.values + [boot_modules.first.delete_prefix(prefix + File::SEPARATOR)]
    missing = required.reject { |path| files.key?(path) || links.key?(path) }
    abort "manifest inputs are missing from installed files: #{missing.join(', ')}" unless missing.empty?

    manifest = {
      schema: 1,
      source_revision: revision,
      installed_prefix: File.realpath(prefix),
      compiler_version: version.lines.first.strip,
      runtime_query_result: runtimes.fetch('small').fetch(:runtime_query_result),
      runtime_abi: '8086 small-model near ABI',
      runtimes: runtimes,
      resource_directory: resource_dir.delete_prefix(File.realpath(prefix) + File::SEPARATOR),
      resource_header_probe: {
        target: 'ia16-pc-msdos',
        headers: header_paths,
        environment_include_paths: 'unset',
        runtime_acceptance: 'not performed by the packaging step'
      },
      files: files,
      symlinks: links
    }
    manifest_path = File.join(prefix, MANIFEST)
    File.write(manifest_path, JSON.pretty_generate(manifest) + "\n")
    make_read_only(prefix)
    puts Digest::SHA256.file(manifest_path).hexdigest
  end
end

unless ARGV.length == 3
  abort 'usage: package-handoff.rb LLVM_BUILD SOURCE_CHECKOUT NEW_HANDOFF_PREFIX'
end

IA16HandoffPackage.package(*ARGV)
