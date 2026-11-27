#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'

PINS = {
  boot_image: '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  cwsdpmi: 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  guest_runner: '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6',
  dos32_runtime: 'd71f2e0e2ef2b6493676d8ab7ad0c392988f9947989ede2a76cebaf7f74a7fad'
}.freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: run.rb --clang PATH --resource-dir DIR --boot-image IMG --cwsdpmi EXE --guest-runner RUBY --out DIR'
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--resource-dir DIR') { |value| options[:resource_dir] = value }
  parser.on('--boot-image IMG') { |value| options[:boot_image] = value }
  parser.on('--cwsdpmi EXE') { |value| options[:cwsdpmi] = value }
  parser.on('--guest-runner RUBY') { |value| options[:guest_runner] = value }
  parser.on('--out DIR') { |value| options[:out] = value }
end.parse!

required = %i[clang resource_dir boot_image cwsdpmi guest_runner out]
missing = required.reject { |key| options[key] && !options[key].empty? }
abort "missing arguments: #{missing.join(', ')}" unless missing.empty?
abort "unexpected arguments: #{ARGV.join(' ')}" unless ARGV.empty?

paths = %i[resource_dir boot_image cwsdpmi guest_runner].to_h do |key|
  [key, File.realpath(options.fetch(key))]
end
paths[:clang] = File.realpath(options.fetch(:clang))
paths[:tools_dir] = File.dirname(paths.fetch(:clang))
# Preserve `clang++` as argv[0], which makes the driver select C++ libraries.
paths[:clangxx] = File.expand_path(File.join(paths.fetch(:tools_dir), 'clang++'))
paths[:llvm_ar] = File.realpath(File.join(paths.fetch(:tools_dir), 'llvm-ar'))
paths[:llvm_nm] = File.realpath(File.join(paths.fetch(:tools_dir), 'llvm-nm'))
paths[:lld] = File.expand_path(File.join(paths.fetch(:tools_dir), 'ld.lld'))
paths[:dos32_lib] = File.join(paths.fetch(:resource_dir), 'lib/dos32')
paths[:dos32_linker_script] = File.join(paths.fetch(:dos32_lib), 'dos32.ld')
paths[:base_runtime] = File.join(paths.fetch(:dos32_lib), 'libdos32_runtime.a')
paths[:threaded_archive] = File.join(paths.fetch(:dos32_lib), 'threaded/DOS32THREADS.A')
paths[:libcxx] = File.join(paths.fetch(:dos32_lib), 'libc++.a')
paths[:libcxxabi] = File.join(paths.fetch(:dos32_lib), 'libc++abi.a')
paths[:libunwind] = File.join(paths.fetch(:dos32_lib), 'libunwind.a')

sha256 = ->(path) { Digest::SHA256.file(path).hexdigest }
PINS.each do |key, expected|
  path = case key
         when :boot_image then paths.fetch(:boot_image)
         when :cwsdpmi then paths.fetch(:cwsdpmi)
         when :guest_runner then paths.fetch(:guest_runner)
         when :dos32_runtime then paths.fetch(:base_runtime)
         end
  abort "missing acceptance input: #{path}" unless File.file?(path)
  actual = sha256.call(path)
  abort "#{key} SHA-256 mismatch: got #{actual}, expected #{expected}" unless actual == expected
end

source_dir = File.expand_path(__dir__)
threads_dir = File.expand_path('..', source_dir)
repo = File.expand_path('../../../../../..', source_dir)
libc = File.join(repo, 'libc')
runtime_source = File.join(threads_dir, 'thread_runtime.c')
runtime_header = File.join(threads_dir, 'include/dos32/thread_runtime.h')
context_source = File.join(threads_dir, 'context_i386.S')
tls_provider = File.join(source_dir, 'thread_local_runtime.cpp')
tls_fixture = File.join(source_dir, 'emutls_fixture.cpp')
exception_fixture = File.join(source_dir, 'threaded_exception_fixture.cpp')
worker_exit_fixture = File.join(source_dir, 'worker_exit_fixture.cpp')
legacy_fixture = File.join(source_dir, 'legacy_exit_fixture.c')
exit_source = File.join(libc, 'src/stdlib/exit.cpp')
cmake_source = File.join(repo, 'llvm/utils/dos32/native/CMakeLists.txt')
reporter_source = File.join(repo, 'llvm/utils/dos32/host/DOSMARK.asm')
inputs = [runtime_source, runtime_header, context_source, tls_provider,
          tls_fixture, exception_fixture, worker_exit_fixture, legacy_fixture, exit_source,
          cmake_source, reporter_source, paths.fetch(:dos32_linker_script),
          File.expand_path(__FILE__)]
inputs.each { |path| abort "missing acceptance input: #{path}" unless File.file?(path) }

abi_symbols, abi_status = Open3.capture2e(paths.fetch(:llvm_nm), '-g', paths.fetch(:libcxxabi))
abort "llvm-nm failed for threaded libc++abi: #{abi_symbols}" unless abi_status.success?
abort 'resource libc++abi does not export thread-local exception globals' unless
  abi_symbols.include?(' T __cxa_get_globals') && abi_symbols.include?(' U __emutls_get_address')

output = File.expand_path(options.fetch(:out))
abort "output must be outside the source tree: #{output}" if
  output == repo || output.start_with?(repo + File::SEPARATOR)
if File.exist?(output) || File.symlink?(output)
  unless File.directory?(output) && File.file?(File.join(output, '.dos32-emutls'))
    abort "output directory is not owned by this runner: #{output}"
  end
else
  FileUtils.mkdir_p(output)
  File.write(File.join(output, '.dos32-emutls'), "DOS32 emutls acceptance\n")
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def shell_path(path)
  Shellwords.escape(path)
end

def run_logged(log_path, *command)
  status = nil
  File.open(log_path, 'wb') do |log|
    status = system(*command, out: log, err: [:child, :out])
  end
  puts File.read(log_path)
  abort "command failed: #{command.join(' ')}" unless status
end

def link_readonly(source, destination)
  if File.symlink?(destination)
    abort "unexpected symlink target: #{destination}" unless File.realpath(destination) == File.realpath(source)
  elsif File.exist?(destination)
    abort "unexpected existing overlay path: #{destination}"
  else
    File.symlink(source, destination)
  end
end

overlay = File.join(output, 'resource-overlay')
overlay_lib = File.join(overlay, 'lib/dos32')
FileUtils.mkdir_p(overlay_lib)
link_readonly(File.join(paths.fetch(:resource_dir), 'include'), File.join(overlay, 'include'))
Dir.children(paths.fetch(:dos32_lib)).each do |name|
  next if %w[DOS32.A libdos32_runtime.a threaded].include?(name)
  source = File.join(paths.fetch(:dos32_lib), name)
  if name == 'include'
    FileUtils.cp_r(source, overlay_lib)
    FileUtils.copy_file(runtime_header,
                        File.join(overlay_lib, 'include/dos32/thread_runtime.h'))
  elsif name == 'dos32.ld'
    script = File.binread(source)
    default_heap = 'PROVIDE(__dos32_heap_size = 0x40000);'
    abort 'unexpected DOS32 linker script heap default' unless script.scan(default_heap).length == 1
    destination = File.join(overlay_lib, name)
    File.binwrite(destination,
                  script.sub(default_heap, 'PROVIDE(__dos32_heap_size = 0x100000);'))
  else
    link_readonly(source, File.join(overlay_lib, name))
  end
end
staged_thread_header = File.join(overlay_lib, 'include/dos32/thread_runtime.h')
abort 'staged thread API header differs from current source' unless
  File.binread(staged_thread_header) == File.binread(runtime_header)
staged_dos32_linker_script = File.join(overlay_lib, 'dos32.ld')
base_dos32_linker_script = File.binread(paths.fetch(:dos32_linker_script))
expected_dos32_linker_script = base_dos32_linker_script.sub(
  'PROVIDE(__dos32_heap_size = 0x40000);',
  'PROVIDE(__dos32_heap_size = 0x100000);')
abort 'private DOS32 linker script does not reserve 1 MB for the TLS fixtures' unless
  File.binread(staged_dos32_linker_script) == expected_dos32_linker_script
threaded_overlay = File.join(overlay_lib, 'threaded')
FileUtils.mkdir_p(threaded_overlay)
Dir.children(File.join(paths.fetch(:dos32_lib), 'threaded')).each do |name|
  next if name == 'DOS32THREADS.A'
  link_readonly(File.join(paths.fetch(:dos32_lib), 'threaded', name),
                File.join(threaded_overlay, name))
end

clang = shell_path(paths.fetch(:clang))
clangxx = shell_path(paths.fetch(:clangxx))
llvm_ar = shell_path(paths.fetch(:llvm_ar))
resource = shell_path(overlay)
base_resource = shell_path(paths.fetch(:resource_dir))
base_runtime = shell_path(paths.fetch(:base_runtime))
threads = shell_path(threads_dir)
libc_path = shell_path(libc)
thread_archive = ninja_path(File.join(overlay_lib, 'threaded/DOS32THREADS.A'))
runtime_archive = ninja_path(File.join(overlay_lib, 'libdos32_runtime.a'))
exit_source_ninja = ninja_path(exit_source)
reporter_source_ninja = ninja_path(reporter_source)
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  ninja_required_version = 1.10
  clang = #{clang}
  clangxx = #{clangxx}
  llvm_ar = #{llvm_ar}
  resource = #{resource}
  base_resource = #{base_resource}
  base_runtime = #{base_runtime}
  threads = #{threads}
  libc = #{libc_path}
  thread_archive = #{thread_archive}
  runtime_archive = #{runtime_archive}

  rule thread_c
    command = $clang --target=i386-pc-msdos -resource-dir $resource -I$threads/include -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -march=i386 -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CC $out with Clang

  rule thread_cxx
    command = $clangxx --target=i386-pc-msdos -resource-dir $resource -I$threads/include -std=c++17 -O2 -Wall -Wextra -Werror -fno-exceptions -fno-rtti -ffreestanding -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -march=i386 -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CXX $out with Clang

  rule tls_cxx
    command = $clangxx --target=i386-pc-msdos -resource-dir $resource -I$resource/lib/dos32/include -march=i386 -femulated-tls -std=c++17 -O2 -Wall -Wextra -Werror -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = CXX $out with emulated TLS

  rule legacy_c
    command = $clang --target=i386-pc-msdos -resource-dir $resource -march=i386 -O2 -Wall -Wextra -Werror -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = C $out with Clang

  rule context_asm
    command = $clang --target=i386-pc-msdos -resource-dir $resource -march=i386 -c "$in" -o "$out"
    description = AS $out with Clang

  rule exit_hook
    command = $clangxx --target=i386-unknown-none-elf -DLIBC_COPT_PUBLIC_PACKAGING -DLIBC_COPT_SUPPORT_ENVIRON -DLIBC_ERRNO_MODE=LIBC_ERRNO_MODE_SHARED -DLIBC_FULL_BUILD -DLIBC_NAMESPACE=__llvm_libc -DLIBC_TARGET_OS_IS_DOS32 -DLIBC_THREAD_MODE=LIBC_THREAD_MODE_SINGLE -I$libc -I$libc/include -I$resource/lib/dos32/include -march=i386 -Os -ffreestanding -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -fno-exceptions -fno-rtti -Wall -Wextra -Werror -MD -MF "$out.d" -MT "$out" -c "$in" -o "$out"
    depfile = $out.d
    deps = gcc
    description = Compile weak DOS32 exit hook

  rule archive_threads
    command = rm -f "$out" && $llvm_ar rcs "$out" $in
    description = AR $out with llvm-ar

  rule patch_runtime
    command = cp $base_runtime "$out" && $llvm_ar dN 2 "$out" exit.cpp.obj && $llvm_ar rcs "$out" dos32_exit_hook.obj
    description = Add weak DOS32 exit hook to private runtime copy

  rule copy_runtime
    command = cp "$in" "$out"
    description = Stage DOS32 runtime alias

  rule tls_link
    command = $clangxx --target=i386-pc-msdos -resource-dir $resource -march=i386 -fuse-ld=lld -femulated-tls -Wl,-Map=TLSRUN.MAP -v $in -o TLSRUN.EXE
    description = Link TLS guest with Clang and LLD

  rule eh_link
    command = $clangxx --target=i386-pc-msdos -resource-dir $resource -march=i386 -fuse-ld=lld -femulated-tls -Wl,-Map=EXCTHR.MAP -v $in -o EXCTHR.EXE
    description = Link threaded exception guest with Clang and LLD

  rule worker_exit_link
    command = $clangxx --target=i386-pc-msdos -resource-dir $resource -march=i386 -fuse-ld=lld -femulated-tls -Wl,-Map=WORKEXIT.MAP -v $in -o WORKEXIT.EXE
    description = Link worker-exit TLS fixture with Clang and LLD

  rule legacy_link
    command = $clang --target=i386-pc-msdos -resource-dir $resource -march=i386 -fuse-ld=lld -Wl,-Map=LEGACY.MAP -v $in -o LEGACY.EXE
    description = Link threadless control with Clang and LLD

  rule reporter
    command = nasm -w+error -f bin "$in" -o "$out"
    description = NASM $out

  build thread_runtime.o: thread_c #{ninja_path(runtime_source)} | #{ninja_path(runtime_header)}
  build context_i386.o: context_asm #{ninja_path(context_source)}
  build thread_local_runtime.o: thread_cxx #{ninja_path(tls_provider)} | #{ninja_path(runtime_header)}
  build #{thread_archive}: archive_threads thread_runtime.o context_i386.o thread_local_runtime.o
  build dos32_exit_hook.obj: exit_hook #{exit_source_ninja}
  build #{runtime_archive}: patch_runtime dos32_exit_hook.obj | #{ninja_path(paths.fetch(:base_runtime))}
  build #{ninja_path(File.join(overlay_lib, 'DOS32.A'))}: copy_runtime #{runtime_archive}
  build TLS-FIXTURE.O: tls_cxx #{ninja_path(tls_fixture)} | #{ninja_path(runtime_header)}
  build EXCEPTION-FIXTURE.O: tls_cxx #{ninja_path(exception_fixture)} | #{ninja_path(runtime_header)}
  build WORKER-EXIT-FIXTURE.O: tls_cxx #{ninja_path(worker_exit_fixture)} | #{ninja_path(runtime_header)}
  build LEGACY-FIXTURE.O: legacy_c #{ninja_path(legacy_fixture)}
  build TLSRUN.EXE TLSRUN.MAP: tls_link TLS-FIXTURE.O #{thread_archive} | #{runtime_archive}
  build EXCTHR.EXE EXCTHR.MAP: eh_link EXCEPTION-FIXTURE.O #{thread_archive} | #{runtime_archive}
  build WORKEXIT.EXE WORKEXIT.MAP: worker_exit_link WORKER-EXIT-FIXTURE.O #{thread_archive} | #{runtime_archive}
  build LEGACY.EXE LEGACY.MAP: legacy_link LEGACY-FIXTURE.O | #{runtime_archive}
  build DOSMARK.COM: reporter #{reporter_source_ninja}
  build dos32_emutls_sdk: phony #{thread_archive} #{runtime_archive} #{ninja_path(File.join(overlay_lib, 'DOS32.A'))} TLSRUN.EXE EXCTHR.EXE WORKEXIT.EXE LEGACY.EXE DOSMARK.COM
NINJA

run_logged(File.join(output, 'build.log'), 'ninja', '-C', output, '-v', 'dos32_emutls_sdk')
commands, command_status = Open3.capture2('ninja', '-C', output, '-t', 'commands',
                                         'TLSRUN.EXE', 'EXCTHR.EXE', 'WORKEXIT.EXE', 'LEGACY.EXE')
abort "ninja command inspection failed: #{commands}" unless command_status.success?
abort 'Clang link commands do not select LLD' unless commands.scan('-fuse-ld=lld').length == 4
abort 'link command selected a GNU C++ runtime' if commands.match?(/libgcc|libstdc\+\+/)

def run_checked(log_path, *command)
  stdout, status = Open3.capture2e(*command)
  File.write(log_path, stdout)
  puts stdout
  abort "command failed (#{status.exitstatus}): #{command.join(' ')}" unless status.success?
  stdout
end

nm_tls, nm_tls_status = Open3.capture2e(paths.fetch(:llvm_nm), '-u',
                                       File.join(output, 'TLS-FIXTURE.O'))
abort "llvm-nm failed: #{nm_tls}" unless nm_tls_status.success?
%w[__emutls_get_address __cxa_thread_atexit].each do |symbol|
  abort "TLS fixture does not reference #{symbol}" unless nm_tls.include?(symbol)
end

nm_runtime, nm_runtime_status = Open3.capture2e(paths.fetch(:llvm_nm), '-g', '--defined-only',
                                                File.join(output, 'resource-overlay/lib/dos32/threaded/DOS32THREADS.A'))
abort "llvm-nm failed: #{nm_runtime}" unless nm_runtime_status.success?
%w[__dos32_cleanup_exit_tls __emutls_get_address __cxa_thread_atexit].each do |symbol|
  abort "thread runtime archive does not define #{symbol}" unless nm_runtime.include?(symbol)
end

maps = {
  tls: File.join(output, 'TLSRUN.MAP'),
  exception: File.join(output, 'EXCTHR.MAP'),
  worker_exit: File.join(output, 'WORKEXIT.MAP'),
  legacy: File.join(output, 'LEGACY.MAP')
}
map_text = maps.transform_values { |path| File.read(path) }
%i[tls exception worker_exit].each do |key|
  abort "#{key} map does not extract the emutls provider" unless
    map_text.fetch(key).include?('DOS32THREADS.A(thread_local_runtime.o)')
  abort "#{key} map does not extract the scheduler cleanup hook" unless
    map_text.fetch(key).include?('DOS32THREADS.A(thread_runtime.o)') &&
    map_text.fetch(key).include?('__dos32_cleanup_exit_tls')
end
maps.each do |key, _path|
  abort "#{key} map does not extract the weak exit hook" unless
    map_text.fetch(key).include?('libdos32_runtime.a(dos32_exit_hook.obj)')
end

batch_for = lambda do |marker, commands|
  lines = ["DOSMARK #{marker}_BEGIN", 'SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p']
  lines.concat(commands)
  lines.concat(['DOSMARK ' + marker + '_DONE', 'GOTO END', ':FAIL',
                "DOSMARK #{marker}_FAIL: unexpected process exit", ':END'])
  lines
end

guest_number = 0
guest_results = []
run_guest = lambda do |marker, program, batch, expected_outputs|
  guest_number += 1
  guest = File.join(output, "guest-#{format('%03d', guest_number)}-#{marker.downcase}")
  while File.exist?(guest) || File.symlink?(guest)
    guest_number += 1
    guest = File.join(output, "guest-#{format('%03d', guest_number)}-#{marker.downcase}")
  end
  stages = ["#{paths.fetch(:cwsdpmi)}=CWSDPMI.EXE",
            "#{File.join(output, 'DOSMARK.COM')}=DOSMARK.COM"]
  guest_args = [
    'ruby', paths.fetch(:guest_runner), '--name', marker,
    '--boot-image', paths.fetch(:boot_image), '--program', program,
    '--out', guest, '--memory', '128', '--cpu', '486', '--config', 'FILES=64',
    '--stage', stages[0], '--stage', stages[1], '--autoexec', batch.join('\\n')
  ]
  inputs.each { |path| guest_args.concat(['--source', path]) }
  run_checked(File.join(output, "#{marker.downcase}-guest.log"), *guest_args)
  result_path = File.join(guest, 'result.json')
  result = JSON.parse(File.read(result_path))
  unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
         result.fetch('qemu_exit_status') == 0 && result.fetch('boot_image_unchanged')
    abort "incomplete guest acceptance: #{result_path}"
  end
  outputs = {}
  expected_outputs.each do |dos_name, expected|
    output_path = File.join(guest, dos_name)
    run_checked(File.join(output, "#{marker.downcase}-#{dos_name.downcase}.log"),
                'mcopy', '-i', File.join(guest, "#{marker.downcase}.img"),
                "::#{dos_name}", output_path)
    bytes = File.binread(output_path)
    abort "unexpected DOS output in #{dos_name}: #{bytes.inspect}" unless bytes == expected
    outputs[dos_name] = {sha256: sha256.call(output_path), bytes: bytes.bytesize}
  end
  qemu_listing, qemu_status = Open3.capture2('ps', '-eo', 'args')
  abort "ps failed while checking guest cleanup: #{qemu_listing}" unless qemu_status.success?
  abort "guest QEMU still references #{guest}" if qemu_listing.include?(guest)
  guest_results << {
    marker: marker,
    result_sha256: sha256.call(result_path),
    image_sha256: sha256.call(File.join(guest, "#{marker.downcase}.img")),
    serial_sha256: sha256.call(File.join(guest, 'serial.log')),
    outputs: outputs
  }
end

run_guest.call('TLSRETURN', File.join(output, 'TLSRUN.EXE'),
               batch_for.call('TLSRETURN', [
                 'TLSRUN > RETURN.OUT', 'IF ERRORLEVEL 38 GOTO FAIL',
                 'IF NOT ERRORLEVEL 37 GOTO FAIL',
                 'TLSRUN explicit > EXPLICIT.OUT', 'IF ERRORLEVEL 38 GOTO FAIL',
                 'IF NOT ERRORLEVEL 37 GOTO FAIL'
               ]),
               {'RETURN.OUT' => "DOS32 TLS PASS\r\n",
                'EXPLICIT.OUT' => "DOS32 TLS PASS\r\n"})
run_guest.call('THREADEH', File.join(output, 'EXCTHR.EXE'),
               batch_for.call('THREADEH', [
                 'EXCTHR > EXCEPT.OUT', 'IF ERRORLEVEL 1 GOTO FAIL'
               ]),
               {'EXCEPT.OUT' => "DOS32 THREADED EH PASS\r\n"})
run_guest.call('WORKEXIT', File.join(output, 'WORKEXIT.EXE'),
               batch_for.call('WORKEXIT', [
                 'WORKEXIT > WORKER.OUT', 'IF ERRORLEVEL 38 GOTO FAIL',
                 'IF NOT ERRORLEVEL 37 GOTO FAIL'
               ]),
               {'WORKER.OUT' => "DOS32 TLS WORKER EXIT PASS\r\n"})
run_guest.call('TLSLEGACY', File.join(output, 'LEGACY.EXE'),
               batch_for.call('TLSLEGACY', [
                 'LEGACY > LEGACY.OUT', 'IF ERRORLEVEL 38 GOTO FAIL',
                 'IF NOT ERRORLEVEL 37 GOTO FAIL'
               ]),
               {'LEGACY.OUT' => "DOS32 TLS LEGACY PASS\r\n"})

version, version_status = Open3.capture2(paths.fetch(:clang), '--version')
abort "clang --version failed: #{version}" unless version_status.success?
lld_version, lld_status = Open3.capture2(paths.fetch(:lld), '--version')
abort "ld.lld --version failed: #{lld_version}" unless lld_status.success?
revision, revision_status = Open3.capture2('git', '-C', repo, 'rev-parse', 'HEAD')
abort "git rev-parse failed: #{revision}" unless revision_status.success?

manifest = {
  llvm_revision: revision.strip,
  compiler: {path: paths.fetch(:clang), version: version.lines.first.chomp,
             sha256: sha256.call(paths.fetch(:clang))},
  linker: {path: paths.fetch(:lld), version: lld_version.lines.first.chomp,
           sha256: sha256.call(paths.fetch(:lld))},
  sdk: {
    resource_dir: paths.fetch(:resource_dir),
    libcxx_sha256: sha256.call(paths.fetch(:libcxx)),
    libcxxabi_sha256: sha256.call(paths.fetch(:libcxxabi)),
    libunwind_sha256: sha256.call(paths.fetch(:libunwind)),
    base_runtime_sha256: sha256.call(paths.fetch(:base_runtime)),
    patched_runtime_sha256: sha256.call(File.join(overlay_lib, 'libdos32_runtime.a')),
    threaded_archive_sha256: sha256.call(File.join(threaded_overlay, 'DOS32THREADS.A')),
    thread_header_sha256: sha256.call(staged_thread_header),
    dos32_linker_script_sha256: sha256.call(staged_dos32_linker_script),
    dos32_heap_reservation: '0x100000'
  },
  guest_inputs: {runner_sha256: PINS.fetch(:guest_runner),
                 boot_image_sha256: PINS.fetch(:boot_image),
                 cwsdpmi_sha256: PINS.fetch(:cwsdpmi)},
  source_hashes: inputs.to_h { |path| [path.delete_prefix(repo + File::SEPARATOR), sha256.call(path)] },
  maps: maps.to_h { |key, path| [key, sha256.call(path)] },
  guests: guest_results
}
File.write(File.join(output, 'emutls-acceptance.json'), JSON.pretty_generate(manifest) + "\n")
puts 'PASS native DOS32 emulated TLS, TLS exit ordering, threaded exception state, and threadless exit'
