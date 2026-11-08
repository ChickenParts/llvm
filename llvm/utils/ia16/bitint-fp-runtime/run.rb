#!/usr/bin/env ruby
# Build compiler-rt from this source tree and exercise its TI conversions in DOS.
# The runner gives every CMake build its own model and leaves artifacts in place.

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'

MODELS = %w[tiny small medium compact large].freeze
ROOT = Pathname(__dir__).realpath
SOURCE_ROOT = (ROOT / '../../../..').realpath

options = { models: MODELS, emulator: ENV.fetch('DOSBOX', 'dosbox') }
OptionParser.new do |parser|
  parser.banner = 'Usage: run.rb --clang PATH --profile PATH --out DIR [--models LIST]'
  parser.on('--clang PATH', 'Clang built from the source under test') { |value| options[:clang] = value }
  parser.on('--profile PATH', 'Generated IA16 DOS profile with model driver functions') { |value| options[:profile] = value }
  parser.on('--out DIR', 'Build and acceptance output under /mnt/build/llvm') { |value| options[:out] = value }
  parser.on('--models LIST', 'Comma-separated model list (default: all five)') { |value| options[:models] = value.split(',') }
  parser.on('--emulator PATH', 'DOSBox executable') { |value| options[:emulator] = value }
end.parse!
abort OptionParser.new.to_s unless options[:clang] && options[:profile] && options[:out]
options[:models] = options[:models].map(&:strip)
abort "unsupported model in #{options[:models].inspect}" unless (options[:models] - MODELS).empty?
abort 'select at least one model' if options[:models].empty?

clang = Pathname(options[:clang]).realpath
profile = Pathname(options[:profile]).realpath
out = Pathname(options[:out]).expand_path
abort 'output directory must be under /mnt/build/llvm/' unless out.to_s.start_with?('/mnt/build/llvm/')
abort 'acceptance paths may not contain whitespace or $' if [clang, profile, out].any? { |path| path.to_s.match?(/[\s$]/) }
abort "missing clang: #{clang}" unless clang.file? && clang.executable?
abort "missing profile: #{profile}" unless profile.file?
abort 'missing compiler-rt CMake project' unless (SOURCE_ROOT / 'compiler-rt/CMakeLists.txt').file?
abort 'missing IA16 compiler-rt cache' unless (SOURCE_ROOT / 'compiler-rt/cmake/caches/IA16Builtins.cmake').file?
out.mkpath
source_headers = SOURCE_ROOT / 'clang/lib/Headers'
abort 'missing Clang builtin headers in source tree' unless (source_headers / 'float.h').file?
clang_resource = out / 'clang-resource'
clang_resource.mkpath
resource_include = clang_resource / 'include'
if resource_include.symlink?
  FileUtils.rm_f(resource_include)
elsif resource_include.exist?
  abort "resource include path already exists and is not a symlink: #{resource_include}"
end
File.symlink(source_headers.to_s, resource_include.to_s)

def run_to_log(path, *command)
  stdout, stderr, status = Open3.capture3(*command)
  File.write(path, "$ #{command.join(' ')}\n#{stdout}#{stderr}")
  abort "command failed (#{status.exitstatus}): #{command.join(' ')}\n#{stdout}#{stderr}" unless status.success?
  stdout
end

def profile_output(profile, command)
  stdout, stderr, status = Open3.capture3('bash', '-e', '-c', ". #{Shellwords.escape(profile.to_s)} && #{command}")
  abort "profile command failed: #{command}\n#{stdout}#{stderr}" unless status.success?
  stdout.strip
end

def shell_rule(command)
  "bash -e -c #{Shellwords.escape(command).gsub('$', '$$')}"
end

def ninja_path(path)
  path.to_s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

prefix = { 'tiny' => 't', 'small' => 's', 'medium' => 'm', 'compact' => 'c', 'large' => 'l' }
results = {}
options[:models].each do |model|
  model_out = out / model
  build = model_out / 'compiler-rt-build'
  resource = model_out / 'resource'
  model_out.mkpath
  resource.mkpath

  cmake_log = model_out / 'compiler-rt-configure.log'
  cmake_command = [
    'cmake', '-S', (SOURCE_ROOT / 'compiler-rt').to_s, '-B', build.to_s,
    '-G', 'Ninja', '-C', (SOURCE_ROOT / 'compiler-rt/cmake/caches/IA16Builtins.cmake').to_s,
    '-DCMAKE_BUILD_TYPE=Release', "-DCMAKE_C_COMPILER=#{clang}",
    "-DCMAKE_ASM_COMPILER=#{clang}", '-DCMAKE_INSTALL_PREFIX=/',
    "-DCOMPILER_RT_OUTPUT_DIR=#{resource}", '-DCOMPILER_RT_INSTALL_PATH=lib/clang/24',
    "-DLLVM_CMAKE_DIR=#{SOURCE_ROOT / 'llvm/cmake/modules'}",
    "-DCOMPILER_RT_IA16_MEMORY_MODEL=#{model}",
    "-DCMAKE_C_FLAGS=-march=8086 -mmemory-model=#{model} -ffreestanding -fno-stack-protector -fno-pic -fno-pie -resource-dir=#{clang_resource} -I#{source_headers}",
    "-DCMAKE_ASM_FLAGS=-march=8086 -mmemory-model=#{model}",
    "-DCOMPILER_RT_OS_DIR=#{model == 'small' ? 'baremetal' : "baremetal/#{model}"}"
  ]
  run_to_log(cmake_log, *cmake_command)
  run_to_log(model_out / 'compiler-rt-ninja.log', 'ninja', '-C', build.to_s, 'builtins')

  archives = Dir.glob((resource / '**/libclang_rt.builtins-ia16.a').to_s)
  abort "#{model}: expected one source-built IA16 archive below #{resource}, found #{archives.inspect}" unless archives.size == 1
  archive = Pathname(archives.fetch(0)).realpath
  resource_dir = resource
  selected_archive = profile_output(profile, "ia16_link_#{model} -resource-dir=#{resource_dir} --print-libgcc-file-name")
  abort "#{model}: driver selected #{selected_archive}, expected #{archive}" unless Pathname(selected_archive).realpath == archive

  profile_body = profile.read.split("ia16_clang_#{model}() {", 2).last.to_s.split('}', 2).first
  sysroot_match = profile_body.match(/--sysroot\\?=([^\s]+)/)
  abort "#{model}: cannot find its sysroot in #{profile}" unless sysroot_match
  sysroot = Pathname(sysroot_match[1]).realpath
  linker = Pathname(profile_output(profile, 'command -v ld.lld')).realpath
  abort "#{model}: missing sysroot #{sysroot}" unless sysroot.directory?
  startup = sysroot / "lib/dos-#{prefix.fetch(model)}-c0.o"
  linker_script = sysroot / "lib/dos-clang-#{model}.ld"
  abort "#{model}: missing startup or linker script" unless startup.file? && linker_script.file?

  source = ROOT / 'conversions.c'
  graph = model_out / 'build.ninja'
  object = model_out / 'conversions.o'
  driver_image = model_out / (model == 'tiny' ? 'DRIVER.COM' : 'DRIVER.EXE')
  direct_image = model_out / (model == 'tiny' ? 'DIRECT.COM' : 'DIRECT.EXE')
  common = Shellwords.escape(profile.to_s)
  compile_command = ". #{common} && ia16_clang_#{model} -O2 -resource-dir=#{Shellwords.escape(clang_resource.to_s)} -I#{Shellwords.escape(source_headers.to_s)} -ffunction-sections -fdata-sections -c #{Shellwords.escape(source.to_s)} -o #{Shellwords.escape(object.to_s)}"
  driver_command = ". #{common} && ia16_link_#{model} -resource-dir=#{Shellwords.escape(resource_dir.to_s)} -Wl,--gc-sections -Wl,-Map,#{Shellwords.escape((model_out / 'driver.map').to_s)} #{Shellwords.escape(object.to_s)} -o #{Shellwords.escape(driver_image.to_s)}"
  format = model == 'tiny' ? '--oformat=binary' : '--oformat=mz'
  direct_command = Shellwords.join([
    linker.to_s, '-m', 'elf_ia16', '-plugin-opt=mcpu=8086', '-plugin-opt=-emulated-tls',
    '-T', linker_script.to_s, '-L', (sysroot / 'lib').to_s, startup.to_s, format,
    object.to_s, '--start-group', '-lc', "-ldos-#{prefix.fetch(model)}", '-lm', archive.to_s,
    '--end-group', "--Map=#{model_out / 'direct.map'}", '-o', direct_image.to_s
  ])
  ninja_contents = <<~NINJA
    ninja_required_version = 1.3
    rule compile
      command = #{shell_rule(compile_command)}
      description = Clang IA16 #{model} BitInt FP caller
    rule driver_link
      command = #{shell_rule(driver_command)}
      description = Driver link IA16 #{model} BitInt FP guest
    rule direct_link
      command = #{shell_rule(direct_command)}
      description = Direct link IA16 #{model} BitInt FP guest
    build #{ninja_path(object)}: compile #{ninja_path(source)} | #{ninja_path(profile)}
    build #{ninja_path(driver_image)}: driver_link #{ninja_path(object)} | #{ninja_path(profile)}
    build #{ninja_path(direct_image)}: direct_link #{ninja_path(object)} | #{ninja_path(profile)}
    build all: phony #{ninja_path(driver_image)} #{ninja_path(direct_image)}
    default all
  NINJA
  File.write(graph, ninja_contents)
  run_to_log(model_out / 'guest-build.log', 'ninja', '-C', model_out.to_s, 'all')

  required_symbols = %w[
    __floatuntisf __floattisf __floatuntidf __floattidf
    __fixunssfti __fixsfti __fixunsdfti __fixdfti __clzti2 __muldi3
  ]
  %w[driver direct].each do |link|
    map = (model_out / "#{link}.map").read
    missing = required_symbols.reject { |symbol| map.include?(symbol) }
    abort "#{model}/#{link}: source-built link map misses #{missing.join(', ')}" unless missing.empty?
  end

  guest_drive = model_out / 'drive'
  guest_drive.mkpath
  FileUtils.rm_f(%w[DONE.TXT FAIL.TXT DRIVER.TXT DIRECT.TXT].map { |name| guest_drive / name })
  FileUtils.cp(driver_image, guest_drive / driver_image.basename)
  FileUtils.cp(direct_image, guest_drive / direct_image.basename)
  driver_name = driver_image.basename.to_s
  direct_name = direct_image.basename.to_s
  batch = <<~BAT.gsub("\n", "\r\n")
    @echo off
    #{driver_name} > DRIVER.TXT
    if errorlevel 1 goto fail
    #{direct_name} > DIRECT.TXT
    if errorlevel 1 goto fail
    echo DONE> DONE.TXT
    goto end
    :fail
    echo FAIL> FAIL.TXT
    :end
  BAT
  File.binwrite(guest_drive / 'RUN.BAT', batch)
  config = <<~CONF
    [sdl]
    fullscreen=false
    output=texture
    texture_renderer=software
    [mouse]
    mouse_capture=nomouse
    mouse_raw_input=false
    [cpu]
    core=normal
    cputype=386
    cycles=max
    [mixer]
    nosound=true
    [autoexec]
    @echo off
    mount c "#{guest_drive}"
    c:
    RUN.BAT
    exit
  CONF
  File.write(model_out / 'dosbox.conf', config)
  %w[config data cache].each { |name| (model_out / name).mkpath }
  guest_env = {
    'SDL_VIDEODRIVER' => 'offscreen',
    'SDL_AUDIODRIVER' => 'dummy',
    'XDG_CONFIG_HOME' => (model_out / 'config').to_s,
    'XDG_DATA_HOME' => (model_out / 'data').to_s,
    'XDG_CACHE_HOME' => (model_out / 'cache').to_s
  }
  guest_log = model_out / 'dosbox.log'
  guest_argv = [options[:emulator], '--set', 'mouse_capture=nomouse', '--set', 'mouse_raw_input=false',
                '--noprimaryconf', '--nolocalconf', '--conf', (model_out / 'dosbox.conf').to_s, '--exit']
  pid = nil
  status = nil
  stopped_after_receipt = false
  File.open(guest_log, 'w') do |stream|
    pid = Process.spawn(guest_env, *guest_argv, chdir: model_out.to_s,
                        out: stream, err: [:child, :out], pgroup: true)
    ownership_path = model_out / 'guest-ownership.json'
    ownership = { 'state' => 'running', 'pid' => pid, 'command' => guest_argv,
                  'started_utc' => Time.now.utc.to_s }
    File.write(ownership_path, JSON.pretty_generate(ownership) + "\n")
    loop do
      waited, status = Process.wait2(pid, Process::WNOHANG)
      break if waited
      done = (guest_drive / 'DONE.TXT').file?
      failed = (guest_drive / 'FAIL.TXT').file?
      if done || failed
        stopped_after_receipt = true
        begin
          Process.kill('INT', -pid)
        rescue Errno::ESRCH
          # DOSBox already exited after writing the guest receipt.
        end
        _, status = Process.wait2(pid)
        break
      end
      sleep 0.25
    end
    ownership['state'] = 'reaped'
    ownership['exit'] = status.exitstatus
    ownership['signal'] = status.termsig
    File.write(ownership_path, JSON.pretty_generate(ownership) + "\n")
  end

  receipts = %w[DRIVER.TXT DIRECT.TXT].to_h do |name|
    path = guest_drive / name
    [name, path.file? ? path.read.strip : nil]
  end
  passed = (guest_drive / 'DONE.TXT').file? && receipts.values.all? { |value| value == 'PASS BITINT FP 226' } && !(guest_drive / 'FAIL.TXT').exist?
  results[model] = {
    status: passed ? 'pass' : 'fail', archive: archive.to_s,
    archive_sha256: Digest::SHA256.file(archive).hexdigest,
    fixture_sha256: Digest::SHA256.file(source).hexdigest,
    driver_map: (model_out / 'driver.map').to_s, direct_map: (model_out / 'direct.map').to_s,
    guest_receipts: receipts, guest_exit: status&.exitstatus,
    guest_signal: status&.termsig,
    stopped_after_receipt: stopped_after_receipt, guest_log: guest_log.to_s
  }
  File.write(model_out / 'result.json', JSON.pretty_generate(results[model]) + "\n")
  puts "#{model}: #{passed ? 'PASS' : 'FAIL'}; driver=#{receipts['DRIVER.TXT'].inspect}; direct=#{receipts['DIRECT.TXT'].inspect}"
  abort "#{model}: guest acceptance failed; inspect #{guest_log}" unless passed
end

File.write(out / 'results.json', JSON.pretty_generate({ status: 'pass', models: results,
                                                        profile_sha256: Digest::SHA256.file(profile).hexdigest }) + "\n")
puts 'IA16 _BitInt(128) floating conversion runtime PASS'
