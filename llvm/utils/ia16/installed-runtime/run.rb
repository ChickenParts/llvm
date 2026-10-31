#!/usr/bin/env ruby
# Qualify installed and relocated IA-16 compiler/runtime lookup without a build tree.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'

module IA16InstalledRuntime
  MODELS = { 'tiny' => 't', 'small' => 's', 'medium' => 'm', 'compact' => 'c', 'large' => 'l' }.freeze
  ARCHIVE = 'libclang_rt.builtins-ia16.a'.freeze

  def self.archive_path(model)
    raise ArgumentError, "unknown memory model: #{model}" unless MODELS.key?(model)
    ['lib', 'baremetal', (model unless model == 'small'), ARCHIVE].compact.join('/')
  end

  class Acceptance
    def initialize(tool_root:, builtins_root:, sysroot_root:, out:, models: MODELS.keys,
                   lto: %w[native full thin])
      @tools, @builtins, @sysroots = [tool_root, builtins_root, sysroot_root].map { |p| Pathname(p).realpath }
      @out = Pathname(out).expand_path
      @models, @lto = models, lto
      raise ArgumentError, 'select supported models' if models.empty? || !(models - MODELS.keys).empty?
      raise ArgumentError, 'select native, full or thin LTO' if lto.empty? || !(lto - %w[native full thin]).empty?
      raise ArgumentError, "output directory contains files: #{@out}" if @out.exist? && !@out.children.empty?
      @manifest = { 'status' => 'running', 'commands' => [], 'models' => {} }
    end

    def run
      @out.mkpath
      stage
      @models.each { |model| qualify(model) }
      @manifest['status'] = 'pass'
      save
      puts JSON.pretty_generate('status' => 'pass', 'manifest' => (@out / 'acceptance.json').to_s)
    rescue StandardError => error
      @manifest['status'] = 'fail'
      @manifest['error'] = error.message
      save if @out.directory?
      raise
    end

    private

    def save
      File.write(@out / 'acceptance.json', JSON.pretty_generate(@manifest) + "\n")
    end

    def command(argv, name)
      argv = argv.map(&:to_s)
      stdout, stderr, status = Open3.capture3(clean_env, *argv)
      log = @out / "#{name}.log"
      File.write(log, "$ #{Shellwords.join(argv)}\n#{stdout}#{stderr}")
      @manifest['commands'] << { 'argv' => argv, 'exit' => status.exitstatus, 'log' => log.to_s }
      save
      raise "#{name} failed: #{stderr}" unless status.success?
      [stdout, stderr]
    end

    def clean_env
      %w[CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH OBJC_INCLUDE_PATH COMPILER_PATH
         LIBRARY_PATH GCC_EXEC_PREFIX CCC_OVERRIDE_OPTIONS CLANG_CONFIG_FILE_SYSTEM_DIR
         CLANG_CONFIG_FILE_USER_DIR].to_h { |name| [name, nil] }
    end

    def stage
      original = @out / 'installed'
      (original / 'bin').mkpath
      FileUtils.cp((@tools / 'bin/clang').realpath, original / 'bin/clang')
      FileUtils.cp((@tools / 'bin/ld.lld').realpath, original / 'bin/ld.lld')
      resource = Pathname(command([@tools / 'bin/clang', '-print-resource-dir'], 'source-resource').first.strip).realpath
      relative_resource = resource.relative_path_from(@tools)
      raise 'Clang resource directory is outside tool root' if relative_resource.to_s.start_with?('..')
      staged_resource = original / relative_resource
      staged_resource.mkpath
      FileUtils.cp_r(resource / 'include', staged_resource / 'include')
      @models.each do |model|
        destination = staged_resource / IA16InstalledRuntime.archive_path(model)
        destination.parent.mkpath
        FileUtils.cp(@builtins / IA16InstalledRuntime.archive_path(model), destination)
        sysroot = original / 'sysroots' / model
        sysroot.parent.mkpath
        FileUtils.cp_r(@sysroots / 'ia16-pc-msdos' / model, sysroot)
        # A stale sysroot copy must never satisfy runtime lookup.
        FileUtils.rm_f(sysroot / 'lib' / ARCHIVE)
      end
      @prefix = @out / 'relocated'
      FileUtils.mv(original, @prefix)
      @clang, @ld = @prefix / 'bin/clang', @prefix / 'bin/ld.lld'
      @resource = @prefix / relative_resource
      queried_resource = command([@clang, '-print-resource-dir'], 'relocated-resource').first.strip
      raise "resource directory did not relocate: #{queried_resource}" unless Pathname(queried_resource).cleanpath == @resource
      @manifest['prefix'] = @prefix.to_s
      @manifest['clang_sha256'] = Digest::SHA256.file(@clang).hexdigest
      @manifest['linker_sha256'] = Digest::SHA256.file(@ld).hexdigest
    end

    def qualify(model)
      sysroot = @prefix / 'sysroots' / model
      expected = @resource / IA16InstalledRuntime.archive_path(model)
      base = [@clang, '--target=ia16-pc-msdos', '-march=8086', "-mmemory-model=#{model}"]
      %w[ia16-pc-msdos ia16-none-elf].each do |triple|
        query = command([@clang, "--target=#{triple}", "-mmemory-model=#{model}", '--print-libgcc-file-name'], "#{model}-#{triple}-query").first.strip
        raise "#{model}: wrong runtime query: #{query}" unless Pathname(query).cleanpath == expected
      end
      if model == 'small'
        query = command([@clang, '--target=ia16-pc-msdos', '--print-libgcc-file-name'], 'default-small-query').first.strip
        raise 'default model lost the legacy small runtime path' unless Pathname(query).cleanpath == expected
      end
      entry = { 'runtime' => expected.to_s, 'runtime_sha256' => Digest::SHA256.file(expected).hexdigest, 'lanes' => {} }
      entry['sysroot_sha256'] = sysroot.glob('**/*').select(&:file?).sort.to_h do |path|
        [path.relative_path_from(sysroot).to_s, Digest::SHA256.file(path).hexdigest]
      end
      @manifest['models'][model] = entry
      @lto.each do |lto|
        tag = "#{model}-#{lto}"
        lane = @out / tag
        lane.mkpath
        source = lane / 'runtime.c'
        FileUtils.cp(Pathname(__dir__) / 'runtime.c', source)
        object = lane / 'runtime.o'
        flags = lto == 'native' ? [] : [lto == 'full' ? '-flto' : '-flto=thin']
        command(base + ["--sysroot=#{sysroot}", '-Oz', '-ffreestanding', '-fno-builtin',
                        '-femulated-tls', '-ffunction-sections', '-fdata-sections', '-nostdinc',
                        '-isystem', sysroot / 'include', '-isystem', sysroot / 'include/newlib',
                        '-isystem', @resource / 'include'] + flags + ['-c', source, '-o', object], "#{tag}-compile")
        script = sysroot / "lib/dos-clang-#{model}.ld"
        startup = sysroot / "lib/dos-#{MODELS.fetch(model)}-c0.o"
        driver_image = lane / (model == 'tiny' ? 'DRIVER.COM' : 'DRIVER.EXE')
        direct_image = lane / (model == 'tiny' ? 'DIRECT.COM' : 'DIRECT.EXE')
        libraries = ['-lc', "-ldos-#{MODELS.fetch(model)}", '-lm']
        link = base + flags + ['-femulated-tls', '-fuse-ld=lld', "--sysroot=#{sysroot}", "-Wl,-T,#{script}",
                              "-Wl,-Map,#{lane}/driver.map", '-Wl,--gc-sections', "-Wl,--oformat=#{model == 'tiny' ? 'binary' : 'mz'}",
                              '-L', sysroot / 'lib', startup, object,
                              '-Wl,--start-group'] + libraries + ['-Wl,--end-group', '-o', driver_image]
        trace = command(link + ['-###'], "#{tag}-driver-plan").last
        raise "#{tag}: driver runtime lookup bypassed" if trace.include?('-nostdlib') || trace.include?('-nodefaultlibs')
        raise "#{tag}: driver did not select relocated runtime" unless trace.include?(expected.to_s)
        raise "#{tag}: driver referenced original installation" if [@tools, @sysroots, @builtins].any? { |path| trace.include?(path.to_s) }
        command(link, "#{tag}-driver-link")
        direct = [@ld, '-m', 'elf_ia16']
        direct << '--oformat=mz' unless model == 'tiny'
        direct += ['-plugin-opt=mcpu=8086', '-plugin-opt=-emulated-tls'] unless lto == 'native'
        direct += ['-Map', lane / 'direct.map', '-T', script, '--gc-sections', '-L', sysroot / 'lib', startup, object,
                   '--start-group'] + libraries + [expected, '--end-group', '-o', direct_image]
        command(direct, "#{tag}-direct-link")
        %w[driver direct].each do |kind|
          map = lane / "#{kind}.map"
          raise "#{tag}: #{kind} link discarded observable TLS" unless map.read.match?(/\b__emutls_get_address\b/)
        end
        raise "#{tag}: driver and queried direct links differ" unless File.binread(driver_image) == File.binread(direct_image)
        raise "#{tag}: linker produced an empty image" unless driver_image.size.positive?
        mz = File.binread(driver_image, 2) == 'MZ'
        raise "#{tag}: incorrect COM/MZ format" unless mz == (model != 'tiny')
        entry['lanes'][lto] = { 'driver' => driver_image.to_s, 'direct' => direct_image.to_s,
                               'source_sha256' => Digest::SHA256.file(source).hexdigest,
                               'tls_resolver_live' => true, 'bytes' => driver_image.size, 'sha256' => Digest::SHA256.file(driver_image).hexdigest }
        save
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.banner = 'Usage: run.rb --tool-root DIR --builtins-root DIR --sysroot-root DIR --out DIR'
    %i[tool_root builtins_root sysroot_root out].each do |key|
      parser.on("--#{key.to_s.tr('_', '-')} DIR") { |value| options[key] = value }
    end
    parser.on('--models LIST') { |value| options[:models] = value.split(',') }
    parser.on('--lto LIST') { |value| options[:lto] = value.split(',') }
  end.parse!
  missing = %i[tool_root builtins_root sysroot_root out] - options.keys
  abort "missing options: #{missing.join(', ')}" unless missing.empty?
  IA16InstalledRuntime::Acceptance.new(**options).run
end
