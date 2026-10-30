#!/usr/bin/env ruby
# Build and install one compiler-rt builtins archive for each IA-16 model.

require 'fileutils'
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'

module IA16Builtins
  MODELS = %w[tiny small medium compact large].freeze
  ARCHIVE = 'libclang_rt.builtins-ia16.a'.freeze

  def self.relative_path(model)
    raise ArgumentError, "unsupported IA-16 model: #{model}" unless MODELS.include?(model.to_s)
    model.to_s == 'small' ? "lib/baremetal/#{ARCHIVE}" : "lib/baremetal/#{model}/#{ARCHIVE}"
  end

  class Builder
    def initialize(source_root:, clang:, build_root:, install_prefix:, models: MODELS, jobs: 4)
      @source = Pathname(source_root).realpath
      @clang = Pathname(clang).realpath
      @build = Pathname(build_root).expand_path
      @install = Pathname(install_prefix).expand_path
      @models = models.map(&:to_s)
      @jobs = Integer(jobs)
      raise ArgumentError, 'jobs must be positive' unless @jobs.positive?
      unknown = @models - MODELS
      raise ArgumentError, "unsupported IA-16 models: #{unknown.join(', ')}" unless unknown.empty?
      raise ArgumentError, 'select at least one IA-16 model' if @models.empty?
      [@source, @clang, @build, @install].each do |path|
        raise ArgumentError, "path contains unsupported shell characters: #{path}" if
          path.to_s.match?(/[\s$#`\\"';&|<>(){}\[\]*?!]/)
      end
      raise "compiler-rt source is missing: #{@source / 'compiler-rt/lib/builtins/CMakeLists.txt'}" unless
        (@source / 'compiler-rt/lib/builtins/CMakeLists.txt').file?
      @cache = @source / 'compiler-rt/cmake/caches/IA16Builtins.cmake'
      raise "IA-16 cache is missing: #{@cache}" unless @cache.file?
      @manifest = { 'status' => 'running', 'source_root' => @source.to_s,
                    'clang' => @clang.to_s, 'install_prefix' => @install.to_s,
                    'models' => {}, 'commands' => [] }
    end

    def run
      @build.mkpath
      @install.mkpath
      @models.each { |model| build_model(model) }
      @manifest['status'] = 'pass'
      save
      puts JSON.pretty_generate('status' => 'pass', 'install_prefix' => @install.to_s,
                                'manifest' => (@build / 'build-profile.json').to_s)
    rescue StandardError => error
      @manifest['status'] = 'fail'
      @manifest['error'] = error.message
      save
      raise
    end

    private

    def save
      File.write(@build / 'build-profile.json', JSON.pretty_generate(@manifest) + "\n")
    end

    def record(model, name, argv, cwd)
      command = argv.map(&:to_s)
      log = @build / model / "#{name}.log"
      log.parent.mkpath
      entry = { 'model' => model, 'name' => name, 'command' => command,
                'cwd' => cwd.to_s, 'log' => log.to_s }
      @manifest['commands'] << entry
      save
      File.open(log, 'w') do |stream|
        stream.puts("$ #{Shellwords.join(command)}")
        stream.flush
        _stdout, _stderr, status = Open3.capture3(*command, chdir: cwd.to_s,
                                                  out: stream, err: [:child, :out])
        entry['exit'] = status.exitstatus
        save
        raise "#{model} #{name} failed with status #{status.exitstatus}; see #{log}" unless status.success?
      end
    end

    def build_model(model)
      build = @build / model
      build.mkpath
      model_install = @install
      flags = "-march=8086 -mmemory-model=#{model} -ffreestanding -fno-stack-protector -fno-pic -fno-pie"
      os_dir = model == 'small' ? 'baremetal' : "baremetal/#{model}"
      configure = [
        'cmake', '-G', 'Ninja', '-S', @source / 'compiler-rt', '-B', build,
        '-C', @cache, "-DCMAKE_C_COMPILER=#{@clang}", "-DCMAKE_ASM_COMPILER=#{@clang}",
        "-DCMAKE_C_FLAGS=#{flags}", "-DCMAKE_ASM_FLAGS=-march=8086 -mmemory-model=#{model}",
        "-DCMAKE_INSTALL_PREFIX=#{model_install}", "-DCOMPILER_RT_IA16_MEMORY_MODEL=#{model}",
        "-DCOMPILER_RT_OS_DIR=#{os_dir}",
        "-DCOMPILER_RT_INSTALL_LIBRARY_DIR=#{@install / "lib/#{os_dir}"}",
        "-DCOMPILER_RT_IA16_BUILTINS_LEGACY_SYMLINK=#{model == 'small' ? 'ON' : 'OFF'}",
        '-DCOMPILER_RT_BUILD_BUILTINS=ON', '-DCOMPILER_RT_BUILD_SANITIZERS=OFF',
        '-DCOMPILER_RT_BUILD_XRAY=OFF', '-DCOMPILER_RT_BUILD_LIBFUZZER=OFF',
        '-DCOMPILER_RT_INCLUDE_TESTS=OFF', '-DCOMPILER_RT_DEFAULT_TARGET_ONLY=ON',
        '-DCOMPILER_RT_DEFAULT_TARGET_ARCH=ia16', '-DCOMPILER_RT_BAREMETAL_BUILD=ON'
      ]
      record(model, 'configure', configure, @source)
      record(model, 'build', ['ninja', '-C', build, "-j#{@jobs}", 'builtins'], @source)
      record(model, 'install', ['ninja', '-C', build, 'install'], @source)
      archive = @install / IA16Builtins.relative_path(model)
      raise "#{model} compiler-rt install omitted #{archive}" unless archive.file?
      @manifest['models'][model] = {
        'archive' => archive.to_s, 'sha256' => Digest::SHA256.file(archive).hexdigest,
        'bytes' => archive.size
      }
      save
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = { jobs: 4, models: IA16Builtins::MODELS }
  OptionParser.new do |parser|
    parser.banner = 'Usage: build-ia16-builtins.rb --source-root DIR --clang PATH --build-root DIR --install-prefix DIR'
    parser.on('--source-root DIR') { |value| options[:source_root] = value }
    parser.on('--clang PATH') { |value| options[:clang] = value }
    parser.on('--build-root DIR') { |value| options[:build_root] = value }
    parser.on('--install-prefix DIR') { |value| options[:install_prefix] = value }
    parser.on('--models LIST') { |value| options[:models] = value.split(',').map(&:strip) }
    parser.on('--jobs N', Integer) { |value| options[:jobs] = value }
  end.parse!
  missing = %i[source_root clang build_root install_prefix] - options.keys
  abort "missing required options: #{missing.join(', ')}" unless missing.empty?
  IA16Builtins::Builder.new(**options).run
end
