#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'digest'
require 'find'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

SCRIPT = File.expand_path('../package-handoff.rb', __dir__)
REVISION = '1234567890abcdef1234567890abcdef12345678'

def assert(condition, message)
  abort message unless condition
end

def write_executable(path, contents)
  File.write(path, contents)
  File.chmod(0o755, path)
end

def make_writable(path)
  Find.find(path) do |entry|
    next if File.symlink?(entry)
    File.chmod(File.stat(entry).mode | 0o200, entry)
  end
end

def fixture(root, omit_headers: false, source_status: '')
  build = File.join(root, 'build')
  source = File.join(root, 'source')
  tools = File.join(root, 'fake-bin')
  FileUtils.mkdir_p([build, source, tools, File.join(source, 'llvm')])
  File.write(File.join(build, 'CMakeCache.txt'), <<~CACHE)
    CMAKE_HOME_DIRECTORY:INTERNAL=#{File.join(source, 'llvm')}
    CMAKE_INSTALL_PREFIX:PATH=/usr/local
  CACHE

  write_executable(File.join(tools, 'git'), <<~'RUBY')
    #!/usr/bin/env ruby
    if ARGV.last(2) == ['rev-parse', 'HEAD']
      puts ENV.fetch('FAKE_SOURCE_REVISION')
    elsif ARGV.any? { |argument| argument.start_with?('--porcelain') }
      print ENV.fetch('FAKE_SOURCE_STATUS', '')
    else
      abort "unexpected git args: #{ARGV.inspect}"
    end
  RUBY

  write_executable(File.join(tools, 'ninja'), <<~'RUBY')
    #!/usr/bin/env ruby
    require 'fileutils'
    File.write(ENV.fetch('FAKE_NINJA_LOG'), ARGV.join("\n") + "\n")
    destdir = ENV.fetch('DESTDIR')
    install_targets = ARGV.drop(ARGV.index('-C') + 2)
    cache = File.read(File.join(ARGV[ARGV.index('-C') + 1], 'CMakeCache.txt'))
    install = cache[/^CMAKE_INSTALL_PREFIX:PATH=(.+)$/, 1]
    prefix = File.join(destdir, install.sub(%r{\A/+}, ''))
    resource = File.join(prefix, 'lib/clang/24')
    tools = File.join(prefix, 'bin')
    FileUtils.mkdir_p([tools, File.join(resource, 'lib/baremetal')])

    clang = <<~'CLANG'
      #!/usr/bin/env ruby
      prefix = File.expand_path('..', File.dirname(__FILE__))
      resource = File.join(prefix, 'lib/clang/24')
      if ARGV.include?('--version')
        puts "clang version 24.0.0 (#{ENV.fetch('FAKE_SOURCE_REVISION')})"
      elsif ARGV.include?('-print-resource-dir')
        puts resource
      elsif ARGV.include?('-print-libgcc-file-name')
        model = ARGV.find { |arg| arg.start_with?('-mmemory-model=') }&.split('=', 2)&.last || 'small'
        model = 'small' if ENV['FAKE_WRONG_MODEL'] == model
        subdir = model == 'small' ? 'baremetal' : "baremetal/#{model}"
        puts File.join(resource, 'lib', subdir, 'libclang_rt.builtins-ia16.a')
      elsif ARGV.include?('-fsyntax-only')
        source = STDIN.read
        %w[ia16intrin.h stddef.h stdint.h].each do |header|
          abort "missing include #{header}" unless source.include?("#include <#{header}>")
          path = File.join(resource, 'include', header)
          abort "missing header #{path}" unless File.file?(path)
          STDERR.puts ". #{path}"
        end
      else
        abort "unexpected clang args: #{ARGV.inspect}"
      end
    CLANG
    File.write(File.join(tools, 'clang'), clang)
    File.chmod(0o755, File.join(tools, 'clang'))
    %w[ld.lld llvm-ia16-boot llvm-ar llvm-nm llvm-objcopy llvm-objdump llvm-readobj].each do |name|
      File.write(File.join(tools, name), "fixture tool #{name}\n")
    end
    if install_targets.include?('install-llvm-ia16-boot')
      cmake_dir = File.join(prefix, 'lib/cmake/llvm')
      FileUtils.mkdir_p(cmake_dir)
      File.write(File.join(cmake_dir, 'IA16Boot.cmake'), 'fixture module')
      example_dir = File.join(prefix, 'share/llvm/ia16-boot/examples')
      FileUtils.mkdir_p(example_dir)
      %w[boot.c mbr.json fat12.json fat16.json fat32.json].each do |name|
        File.write(File.join(example_dir, name), 'fixture example')
      end
    end
    %w[small tiny medium compact large].each do |model|
      subdir = model == 'small' ? 'baremetal' : "baremetal/#{model}"
      directory = File.join(resource, 'lib', subdir)
      FileUtils.mkdir_p(directory)
      File.write(File.join(directory, 'libclang_rt.builtins-ia16.a'), "fixture #{model} archive")
    end
    if install_targets.include?('install-clang-headers')
      api_headers = File.join(prefix, 'include/clang/AST')
      FileUtils.mkdir_p(api_headers)
      File.write(File.join(api_headers, 'ASTContext.h'), 'fixture C++ API header\n')
    end
    if install_targets.include?('install-clang-resource-headers') && ENV['FAKE_OMIT_HEADERS'] != '1'
      FileUtils.mkdir_p(File.join(resource, 'include'))
      %w[ia16intrin.h stddef.h stdint.h].each do |header|
        File.write(File.join(resource, 'include', header), "fixture #{header}\n")
      end
    end
  RUBY

  env = {
    'PATH' => "#{tools}:#{ENV.fetch('PATH')}",
    'FAKE_SOURCE_REVISION' => REVISION,
    'FAKE_NINJA_LOG' => File.join(root, 'ninja.log'),
    'FAKE_SOURCE_STATUS' => source_status,
    'FAKE_OMIT_HEADERS' => omit_headers ? '1' : nil
  }
  [build, source, env]
end

Dir.mktmpdir('ia16-handoff-test-') do |tmp|
  build, source, env = fixture(tmp, source_status: "?? .ninja_log\n")
  prefix = File.join(tmp, 'published', 'usr', 'local')
  _stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, SCRIPT, build, source, prefix)
  assert(status.success?, "fresh handoff failed: #{stderr}")
  targets = File.read(File.join(tmp, 'ninja.log'))
  target_names = targets.lines.map(&:strip)
  assert(target_names.include?('install-llvm-ia16-boot'),
         'handoff omitted IA16 BIOS boot tool install target')
  assert(target_names.include?('install-clang-resource-headers'),
         'handoff did not request Clang resource headers')
  assert(!target_names.include?('install-clang-headers'),
         'handoff requested C++ API headers instead of resource headers')
  manifest = JSON.parse(File.read(File.join(prefix, 'IA16-HANDOFF.json')))
  assert(manifest.fetch('files').key?('lib/cmake/llvm/IA16Boot.cmake'),
         'handoff omitted IA16 boot CMake integration')
  %w[boot.c mbr.json fat12.json fat16.json fat32.json].each do |name|
    assert(manifest.fetch('files').key?("share/llvm/ia16-boot/examples/#{name}"),
           "handoff omitted boot example #{name}")
  end
  %w[small tiny medium compact large].each do |model|
    target = 'install-builtins-ia16-none-elf' + (model == 'small' ? '' : "-#{model}")
    assert(target_names.include?(target), "handoff omitted #{model} Ninja install target")
    subdir = model == 'small' ? 'baremetal' : "baremetal/#{model}"
    expected = "lib/clang/24/lib/#{subdir}/libclang_rt.builtins-ia16.a"
    runtime = manifest.fetch('runtimes').fetch(model)
    assert(runtime.fetch('runtime_query_result') == expected, "wrong #{model} runtime query")
    assert(runtime.fetch('runtime_abi').include?(model), "missing #{model} ABI metadata")
    assert(manifest.fetch('files').key?(expected), "manifest omitted #{model} archive")
  end
  assert(manifest.fetch('installed_prefix') == prefix, 'manifest records the pre-relocation prefix')
  assert(!File.writable?(File.join(prefix, 'IA16-HANDOFF.json')),
         'published manifest is not read-only')
  %w[ia16intrin.h stddef.h stdint.h].each do |header|
    relative = "lib/clang/24/include/#{header}"
    assert(manifest.fetch('files').key?(relative), "manifest omitted #{relative}")
    assert(manifest.fetch('files').fetch(relative).fetch('sha256') ==
             Digest::SHA256.file(File.join(prefix, relative)).hexdigest,
           "manifest hash for #{relative} does not match the relocated file")
  end
  assert(File.file?(File.join(prefix, 'lib/clang/24/include/ia16intrin.h')),
         'relocated resource headers are missing')
ensure
  make_writable(prefix) if prefix && File.directory?(prefix)
end

[
  [' M tracked.c\n', 'tracked source change'],
  [' M .ninja_log\n', 'tracked .ninja_log change'],
  ['?? nested/generated.h\n', 'other untracked source file']
].each do |source_status, description|
  Dir.mktmpdir('ia16-handoff-dirty-source-') do |tmp|
    build, source, env = fixture(tmp, source_status: source_status)
    prefix = File.join(tmp, 'published', 'usr', 'local')
    _stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, SCRIPT, build, source, prefix)
    assert(!status.success?, "packager accepted #{description}")
    assert(stderr.include?('source checkout'), "#{description} rejection was unclear: #{stderr}")
    assert(!File.exist?(File.join(tmp, 'ninja.log')), "Ninja ran with #{description}")
  end
end

Dir.mktmpdir('ia16-handoff-immutable-') do |tmp|
  build, source, env = fixture(tmp)
  prefix = File.join(tmp, 'published', 'usr', 'local')
  FileUtils.mkdir_p(prefix)
  manifest = File.join(prefix, 'IA16-HANDOFF.json')
  File.write(manifest, '{"published":true}\n')
  before = Digest::SHA256.file(manifest).hexdigest
  _stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, SCRIPT, build, source, prefix)
  assert(!status.success?, 'published handoff root was overwritten')
  assert(stderr.include?('immutable') || stderr.include?('already published'),
         "published-root rejection was unclear: #{stderr}")
  assert(Digest::SHA256.file(manifest).hexdigest == before, 'published manifest changed')
  assert(!File.exist?(File.join(tmp, 'ninja.log')), 'Ninja ran for an existing handoff')
end

Dir.mktmpdir('ia16-handoff-header-failure-') do |tmp|
  build, source, env = fixture(tmp, omit_headers: true)
  prefix = File.join(tmp, 'published', 'usr', 'local')
  _stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, SCRIPT, build, source, prefix)
  assert(!status.success?, 'handoff sealed without the three required resource headers')
  assert(stderr.include?('header') || stderr.include?('resource'),
         "header failure was unclear: #{stderr}")
  assert(!File.exist?(File.join(prefix, 'IA16-HANDOFF.json')),
         'failed header verification wrote a published manifest')
end

Dir.mktmpdir('ia16-handoff-wrong-model-') do |tmp|
  build, source, env = fixture(tmp)
  prefix = File.join(tmp, 'published', 'usr', 'local')
  _stdout, stderr, status = Open3.capture3(env.merge('FAKE_WRONG_MODEL' => 'large'),
                                         RbConfig.ruby, SCRIPT, build, source, prefix)
  assert(!status.success?, 'handoff sealed when large queried the small archive')
  assert(stderr.include?('large query selected an unexpected archive'), stderr)
  assert(!File.exist?(File.join(prefix, 'IA16-HANDOFF.json')),
         'wrong model query wrote a published manifest')
ensure
  make_writable(prefix) if prefix && File.directory?(prefix)
end

puts 'IA16 handoff packaging checks passed'
