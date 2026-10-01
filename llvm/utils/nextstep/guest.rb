#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Operator-driven NeXTSTEP guest launcher and QMP evidence helper.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'open3'
require 'rbconfig'
require 'securerandom'
require 'time'
require 'socket'

BRINGUP_DIR = '/mnt/build/llvm/nextstep-bringup'
RUNS_DIR = File.join(BRINGUP_DIR, 'guest-runs')
NEXT_ROOT = '/home/blanham/projects/NeXT'
QEMU_SOURCE = File.join(NEXT_ROOT, 'qemu')
LLVM_SOURCE = File.expand_path('../../..', __dir__)
DEFAULT_TOOLCHAIN = '/mnt/build/llvm/metachicken-llvm'
FIRMWARE = File.join(NEXT_ROOT, 'assets/firmware/Rev_2.5_v66.BIN')
BASE_DISK = File.join(NEXT_ROOT, 'assets/disks/next-old.img')
QEMU_REVISION = 'a69770301194d3ec4a0c08d3c253153d5f0c460a'
FIRMWARE_SHA256 = '1b753890b67095b73e104c939ddf62eca9e7d0aedde5108e3893b0ed9d8000a4'
BASE_DISK_SHA256 = '1828eac6839743346d9874c7902f4d6c98993d4717ae29381dc9bc4db4349cf1'
SMOKE_MARKERS = {
  'STATIC' => /\ALLVM-NEXTSTEP-STATIC-PASS\z/,
  'SDK' => /\ALLVM-NEXTSTEP-SDK-PASS argc=[1-9][0-9]*\z/,
  'OBJC' => /\ALLVM-NEXTSTEP-OBJC-PASS argc=[1-9][0-9]*\z/
}.freeze

def fail(message)
  warn "guest.rb: #{message}"
  exit 1
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def executable_path(command, description)
  candidates = if command.include?(File::SEPARATOR)
                 [File.expand_path(command)]
               else
                 ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).map { |dir| File.join(dir, command) }
               end
  path = candidates.find { |candidate| File.file?(candidate) && File.executable?(candidate) }
  fail("#{description} not found or not executable: #{command}") unless path
  File.realpath(path)
end

def path_within?(path, root)
  path == root || path.start_with?(root + File::SEPARATOR)
end

def bringup_root(create: false)
  build_root = File.realpath('/mnt/build/llvm')
  fail("refusing symlinked bring-up directory: #{BRINGUP_DIR}") if File.symlink?(BRINGUP_DIR)
  FileUtils.mkdir_p(BRINGUP_DIR) if create
  root = File.realpath(BRINGUP_DIR)
  fail("bring-up directory must resolve under #{build_root}") unless path_within?(root, build_root)
  root
rescue Errno::ENOENT
  fail("bring-up directory is unavailable: #{BRINGUP_DIR}")
end

def checked_path(path, root, description)
  expanded = File.expand_path(path)
  fail("refusing symlinked #{description}: #{expanded}") if File.symlink?(expanded)
  root_real = File.realpath(root)
  real = File.realpath(expanded)
  fail("#{description} must be under #{root_real}") unless path_within?(real, root_real)
  real
rescue Errno::ENOENT
  fail("#{description} does not exist: #{path}")
end

def write_manifest(run_dir, manifest)
  destination = File.join(run_dir, 'evidence.json')
  temporary = "#{destination}.#{Process.pid}.tmp"
  File.write(temporary, JSON.pretty_generate(manifest) + "\n")
  File.rename(temporary, destination)
end

def read_manifest(run_dir)
  root = bringup_root
  real = checked_path(run_dir, root, 'run directory')
  manifest_path = File.join(real, 'evidence.json')
  fail("refusing symlinked run evidence: #{manifest_path}") if File.symlink?(manifest_path)
  fail("missing run evidence: #{manifest_path}") unless File.file?(manifest_path)
  [real, JSON.parse(File.read(manifest_path), symbolize_names: true)]
rescue JSON::ParserError => e
  fail("invalid run evidence: #{e.message}")
end

def create_run_dir(requested)
  bringup_real = bringup_root(create: true)
  fail("refusing symlinked run directory parent: #{RUNS_DIR}") if File.symlink?(RUNS_DIR)
  FileUtils.mkdir_p(RUNS_DIR)
  runs_real = File.realpath(RUNS_DIR)
  fail("run directory parent escapes #{bringup_real}") unless path_within?(runs_real, bringup_real)

  if requested
    candidate = File.expand_path(requested)
    fail("run directory must be under #{bringup_real}") unless path_within?(candidate, bringup_real)
    parent = File.dirname(candidate)
    fail("run directory parent must already exist: #{parent}") unless File.directory?(parent)
    parent_real = File.realpath(parent)
    fail("run directory must be under #{bringup_real}") unless path_within?(parent_real, bringup_real)
    fail("run directory already exists: #{candidate}") if File.exist?(candidate) || File.symlink?(candidate)
    Dir.mkdir(candidate, 0o700)
    return File.realpath(candidate)
  end

  loop do
    name = "run-#{Time.now.utc.strftime('%Y%m%dT%H%M%SZ')}-#{SecureRandom.hex(4)}"
    candidate = File.join(runs_real, name)
    begin
      Dir.mkdir(candidate, 0o700)
      return File.realpath(candidate)
    rescue Errno::EEXIST
      # Generate another unique name; no existing run is opened or modified.
    end
  end
end

def repository_revision(source, project)
  output, status = Open3.capture2('git', '-C', source, 'rev-parse', 'HEAD')
  fail("cannot read #{project} source revision at #{source}") unless status.success?
  output.strip
rescue Errno::ENOENT
  fail('git is required to record source revisions')
end

def parse_options(arguments, banner)
  options = {}
  parser = OptionParser.new do |opts|
    opts.banner = banner
    yield opts, options
  end
  parser.parse!(arguments)
  fail('unexpected arguments: ' + arguments.join(' ')) unless arguments.empty?
  options
rescue OptionParser::ParseError => e
  fail(e.message)
end

def run_launch(arguments)
  options = parse_options(arguments, <<~USAGE.chomp) do |parser, values|
    usage: guest.rb launch --qemu PATH [--libslirp-lib DIR] [options]

    Start one fresh NeXTSTEP 3.1 guest on a new copy-on-write disk overlay.
    The guest program is recorded and checked, but is never injected or run.
  USAGE
    parser.on('--qemu PATH', 'Pinned QEMU executable (required)') { |v| values[:qemu] = v }
    parser.on('--qemu-source DIR', 'Source checkout for the selected QEMU binary') { |v| values[:qemu_source] = v }
    parser.on('--qemu-revision HASH', 'Expected QEMU source commit') { |v| values[:qemu_revision] = v }
    parser.on('--tftp-dir DIR', 'Read-only TFTP export under nextstep-bringup') { |v| values[:tftp_dir] = v }
    parser.on('--qemu-img PATH', 'qemu-img executable (default: qemu-img from PATH)') { |v| values[:qemu_img] = v }
    parser.on('--libslirp-lib DIR', 'Directory containing staged libslirp.so* (optional)') { |v| values[:libslirp_lib] = v }
    parser.on('--toolchain DIR', "LLVM toolchain directory (default: #{DEFAULT_TOOLCHAIN})") { |v| values[:toolchain] = v }
    parser.on('--program PATH', 'NeXT Mach-O smoke executable to hash and inspect') { |v| values[:program] = v }
    parser.on('--allow-fvmlib', 'Permit historical fixed-VM shared library load commands') { values[:allow_fvmlib] = true }
    parser.on('--display BACKEND', %w[gtk none], 'Display backend: gtk or none (default: gtk)') { |v| values[:display] = v }
    parser.on('--run-dir DIR', 'New run directory under nextstep-bringup') { |v| values[:run_dir] = v }
  end

  fail('--qemu is required') unless options[:qemu]
  qemu = File.expand_path(options[:qemu])
  fail("QEMU executable not found or not executable: #{qemu}") unless File.file?(qemu) && File.executable?(qemu)
  qemu_source = File.realpath(options[:qemu_source] || QEMU_SOURCE)
  expected_revision = options[:qemu_revision] || QEMU_REVISION
  fail('QEMU revision must be a full commit hash') unless expected_revision.match?(/\A[0-9a-f]{40}\z/)
  actual_revision = repository_revision(qemu_source, 'QEMU')
  fail("QEMU source revision mismatch: expected #{expected_revision}, got #{actual_revision}") unless actual_revision == expected_revision
  source_diff, diff_status = Open3.capture2('git', '-c', 'core.fsmonitor=false', '-C', qemu_source, 'diff', 'HEAD', '--binary')
  fail('cannot record QEMU source changes') unless diff_status.success?
  tftp_dir = options[:tftp_dir] && checked_path(options[:tftp_dir], bringup_root, 'TFTP directory')
  fail('TFTP export must be a directory without commas') if tftp_dir && (!File.directory?(tftp_dir) || tftp_dir.include?(','))
  llvm_revision = repository_revision(LLVM_SOURCE, 'LLVM')

  libslirp_lib = nil
  if options[:libslirp_lib]
    fail("libslirp library directory not found: #{options[:libslirp_lib]}") unless File.directory?(options[:libslirp_lib])
    libslirp_lib = File.realpath(options[:libslirp_lib])
    fail('libslirp library directory cannot contain a colon') if libslirp_lib.include?(':')
    fail("no staged libslirp.so library found in #{libslirp_lib}") unless Dir.glob(File.join(libslirp_lib, 'libslirp.so*')).any?
  end

  fail("firmware not found: #{FIRMWARE}") unless File.file?(FIRMWARE)
  firmware_hash = sha256(FIRMWARE)
  fail("firmware SHA-256 mismatch: #{firmware_hash}") unless firmware_hash == FIRMWARE_SHA256
  fail("base disk not found: #{BASE_DISK}") unless File.file?(BASE_DISK)
  base_disk_hash = sha256(BASE_DISK)
  fail("base disk SHA-256 mismatch: #{base_disk_hash}") unless base_disk_hash == BASE_DISK_SHA256

  program = nil
  toolchain_record = nil
  if options[:program]
    fail("program not found: #{options[:program]}") unless File.file?(options[:program])
    program = File.realpath(options[:program])
    checker = File.join(__dir__, 'check-static.rb')
    checker_args = options[:allow_fvmlib] ? ['--allow-fvmlib', program] : [program]
    checker_status = system(RbConfig.ruby, checker, *checker_args)
    fail('NeXT executable format check failed; QEMU was not started') unless checker_status

    toolchain = File.expand_path(options[:toolchain] || DEFAULT_TOOLCHAIN)
    compiler_binaries = %w[clang llvm-mc ld64.lld].to_h do |name|
      path = File.join(toolchain, 'bin', name)
      fail("missing executable: #{path}") unless File.file?(path) && File.executable?(path)
      [name, {path: path, sha256: sha256(path)}]
    end
    toolchain_record = {path: toolchain, binaries: compiler_binaries}
  end

  fail('run directory path cannot contain a comma') if options[:run_dir]&.include?(',')
  run_dir = create_run_dir(options[:run_dir])
  overlay = File.join(run_dir, 'next-overlay.qcow2')
  socket = File.join(run_dir, 'qmp.sock')
  log = File.join(run_dir, 'qemu.log')
  [overlay, socket, log, FIRMWARE].each do |path|
    fail("QEMU path contains a comma, which its option syntax cannot quote safely: #{path}") if path.include?(',')
  end

  qemu_img = options[:qemu_img] || 'qemu-img'
  qemu_img = executable_path(qemu_img, 'qemu-img')
  overlay_command = [qemu_img, 'create', '-f', 'qcow2', '-F', 'qcow2',
                     '-b', BASE_DISK, overlay]
  puts "Creating fresh overlay: #{overlay}"
  fail('qemu-img failed to create the fresh overlay') unless system(*overlay_command)

  program_record = if program
                     record = {path: program, sha256: sha256(program)}
                     rules = File.join(File.dirname(program), 'build.ninja')
                     record[:build_rules] = {path: rules, sha256: sha256(rules)} if File.file?(rules)
                     record
                   end
  manifest = {
    schema: 1,
    created_utc: Time.now.utc.iso8601,
    run_directory: run_dir,
    profile: {
      machine: 'next-cube', cpu: 'MC68040', memory_mb: 64,
      firmware: {path: FIRMWARE, sha256: FIRMWARE_SHA256},
      base_disk: {path: BASE_DISK, sha256: BASE_DISK_SHA256},
      overlay: overlay,
      boot: 'operator-controlled ROM boot; no automatic boot command',
      network: '128.135.11.0/24; host 128.135.11.1; DNS 128.135.247.50'
    },
    qemu: {
      source: qemu_source, source_revision: actual_revision,
      source_dirty: !source_diff.empty?, source_diff_sha256: Digest::SHA256.hexdigest(source_diff),
      tftp_directory: tftp_dir,
      binary: qemu, binary_sha256: sha256(qemu),
      libslirp_library_directory: libslirp_lib,
      qemu_img_binary: {path: qemu_img, sha256: sha256(qemu_img)},
      qemu_img_command: overlay_command
    },
    llvm: {source: LLVM_SOURCE, source_revision: llvm_revision},
    toolchain: toolchain_record,
    program: program_record,
    qemu_process: {started: false, exit_status: nil},
    guest_observation: {recorded: false}
  }
  qemu_arguments = [
    '-M', 'next-cube', '-cpu', 'm68040',
    '-bios', FIRMWARE,
    '-qmp', "unix:#{socket},server=on,wait=off",
    '-m', '64',
    '-display', options[:display] || 'gtk',
    '-drive', "file=#{overlay},if=scsi,unit=0,format=qcow2",
    '-icount', 'ns-per-insn=155,align=off,sleep=on',
    '-rtc', 'clock=vm',
    '-netdev', 'user,id=nextnet,ipv6=off,net=128.135.11.0/24,host=128.135.11.1,dns=128.135.247.50' + (tftp_dir ? ",tftp=#{tftp_dir}" : ''),
    '-net', 'nic,model=next-mb8795,netdev=nextnet',
    '-no-reboot',
    '-D', log,
    '-d', 'guest_errors,unimp'
  ]
  manifest[:qemu][:arguments] = qemu_arguments
  manifest[:qemu_process][:started] = true
  write_manifest(run_dir, manifest)

  puts "Run directory: #{run_dir}"
  puts "QMP socket: #{socket}"
  puts 'QEMU remains operator-controlled; close it manually when finished.'
  status = nil
  begin
    environment = {}
    if libslirp_lib
      existing_library_path = ENV['LD_LIBRARY_PATH']
      environment['LD_LIBRARY_PATH'] = [libslirp_lib, existing_library_path].compact.reject(&:empty?).join(':')
    end
    system(environment, qemu, *qemu_arguments)
    process_status = $?
    status = process_status&.exitstatus
    manifest[:qemu_process][:exit_status] = status
    manifest[:qemu_process][:signal] = process_status.termsig if process_status&.signaled?
  ensure
    # Operator observations may have been added while QEMU was running.
    _, latest_manifest = read_manifest(run_dir)
    manifest = latest_manifest.merge(qemu_process: manifest[:qemu_process])
    manifest[:qemu_process][:finished_utc] = Time.now.utc.iso8601
    write_manifest(run_dir, manifest)
  end
  status || 1
end

def resolve_socket(options)
  fail('--run-dir is required') unless options[:run_dir]
  run_dir, = read_manifest(options[:run_dir])
  socket = File.join(run_dir, 'qmp.sock')
  fail("refusing symlinked QMP socket: #{socket}") if File.symlink?(socket)
  fail("QMP socket not found: #{socket}") unless File.socket?(socket)
  socket
end

def qmp_request(socket_path, command, arguments = {})
  UNIXSocket.open(socket_path) do |socket|
    greeting = JSON.parse(socket.gets || '')
    fail('QMP greeting was not received') unless greeting.key?('QMP')
    socket.puts(JSON.generate({execute: 'qmp_capabilities', id: 'capabilities'}))
    loop do
      message = JSON.parse(socket.gets || '')
      next unless message['id'] == 'capabilities'
      fail("QMP capability negotiation failed: #{message['error']}") if message['error']
      break
    end
    socket.puts(JSON.generate({execute: command, arguments: arguments, id: 'request'}))
    loop do
      message = JSON.parse(socket.gets || '')
      next unless message['id'] == 'request'
      fail("QMP #{command} failed: #{message['error']}") if message['error']
      return message['return']
    end
  end
rescue Errno::ENOENT, Errno::ECONNREFUSED => e
  fail("cannot connect to QMP socket #{socket_path}: #{e.message}")
rescue JSON::ParserError => e
  fail("invalid QMP response: #{e.message}")
end

def control_options(arguments, banner)
  parse_options(arguments, banner) do |parser, values|
    parser.on('--run-dir DIR', 'Use this run directory QMP socket') { |v| values[:run_dir] = v }
  end
end

def run_status(arguments)
  options = control_options(arguments, 'usage: guest.rb status --run-dir DIR')
  puts JSON.pretty_generate(qmp_request(resolve_socket(options), 'query-status'))
end

def run_screenshot(arguments)
  options = parse_options(arguments, 'usage: guest.rb screenshot --run-dir DIR [--name screen.ppm]') do |parser, values|
    parser.on('--run-dir DIR', 'Run directory whose QMP socket and evidence hold the screenshot') { |v| values[:run_dir] = v }
    parser.on('--name NAME', 'New screenshot file name (default: screen.ppm)') { |v| values[:name] = v }
  end
  fail('--run-dir is required') unless options[:run_dir]
  run_dir, = read_manifest(options[:run_dir])
  name = options[:name] || 'screen.ppm'
  fail('screenshot name must be a simple file name') unless File.basename(name) == name && !name.empty? && !%w[. ..].include?(name)
  output = File.join(run_dir, name)
  fail("screenshot already exists: #{output}") if File.exist?(output) || File.symlink?(output)
  qmp_request(File.join(run_dir, 'qmp.sock'), 'screendump', {filename: output})
  puts output
end

def run_key(arguments)
  options = parse_options(arguments, 'usage: guest.rb key --run-dir DIR --keys KEY[,KEY...]') do |parser, values|
    parser.on('--run-dir DIR', 'Use this run directory QMP socket') { |v| values[:run_dir] = v }
    parser.on('--keys LIST', 'Send one key or chord as QEMU qcodes, separated by commas') { |v| values[:keys] = v }
  end
  fail('--keys is required') unless options[:keys]
  keys = options[:keys].split(',')
  fail('keys must be non-empty lower-case QEMU qcodes') unless !keys.empty? && keys.all? { |key| key.match?(/\A[a-z0-9_-]+\z/) }
  payload = keys.map { |key| {type: 'qcode', data: key} }
  qmp_request(resolve_socket(options), 'send-key', {keys: payload})
  puts "Sent QMP key chord: #{keys.join(',')}"
end

def run_record(arguments)
  options = parse_options(arguments, 'usage: guest.rb record --run-dir DIR --output TEXT --exit-status N [--marker STATIC|SDK|OBJC] [--screenshot NAME]') do |parser, values|
    parser.on('--run-dir DIR', 'Run directory to update') { |v| values[:run_dir] = v }
    parser.on('--output TEXT', 'Guest output observed manually (max 512 bytes)') { |v| values[:output] = v }
    parser.on('--exit-status N', Integer, 'Guest program status observed manually') { |v| values[:exit_status] = v }
    parser.on('--marker KIND', 'Expected marker: STATIC, SDK or OBJC (default: STATIC)') { |v| values[:marker] = v }
    parser.on('--screenshot NAME', 'Previously captured screenshot file name') { |v| values[:screenshot] = v }
  end
  fail('--run-dir, --output and --exit-status are required') unless options.key?(:run_dir) && options.key?(:output) && options.key?(:exit_status)
  fail('guest output is too long') if options[:output].bytesize > 512
  fail('guest exit status must be between 0 and 255') unless (0..255).cover?(options[:exit_status])
  marker_kind = options[:marker] || 'STATIC'
  fail('--marker must be STATIC, SDK or OBJC') unless SMOKE_MARKERS.key?(marker_kind)
  run_dir, manifest = read_manifest(options[:run_dir])
  screenshot = options[:screenshot]
  screenshot_hash = nil
  if screenshot
    fail('screenshot must be a simple file name') unless File.basename(screenshot) == screenshot && !screenshot.empty? && !%w[. ..].include?(screenshot)
    screenshot_path = File.join(run_dir, screenshot)
    fail("refusing symlinked screenshot: #{screenshot}") if File.symlink?(screenshot_path)
    fail("screenshot not found: #{screenshot}") unless File.file?(screenshot_path)
    screenshot_hash = sha256(screenshot_path)
  end
  marker_seen = options[:output].lines.any? do |line|
    SMOKE_MARKERS.fetch(marker_kind).match?(line.chomp)
  end
  manifest[:guest_observation] = {
    recorded: true,
    recorded_utc: Time.now.utc.iso8601,
    output: options[:output],
    exit_status: options[:exit_status],
    expected_marker: marker_kind,
    marker_seen: marker_seen,
    acceptance_passed: marker_seen && options[:exit_status].zero?,
    screenshot: screenshot,
    screenshot_sha256: screenshot_hash
  }
  write_manifest(run_dir, manifest)
  puts "Updated #{File.join(run_dir, 'evidence.json')}"
end

def usage
  <<~USAGE
    Operator-driven NeXTSTEP guest harness

    Commands:
      guest.rb launch --qemu PATH [--libslirp-lib DIR] [--program PATH]
                       [--toolchain DIR] [--qemu-img PATH] [--allow-fvmlib]
                       [--display gtk|none] [--run-dir DIR]
      guest.rb status --run-dir DIR
      guest.rb screenshot --run-dir DIR [--name screen.ppm]
      guest.rb key --run-dir DIR --keys KEY[,KEY...]
      guest.rb record --run-dir DIR --output TEXT --exit-status N
                      [--marker STATIC|SDK|OBJC] [--screenshot NAME]

    All new run artifacts live under #{BRINGUP_DIR}. The launch command never
    injects a guest program, types credentials, sets a deadline, or stops a guest.
  USAGE
end

command = ARGV.shift
case command
when 'launch'
  exit(run_launch(ARGV))
when 'status'
  run_status(ARGV)
when 'screenshot'
  run_screenshot(ARGV)
when 'key'
  run_key(ARGV)
when 'record'
  run_record(ARGV)
when '--help', '-h', nil
  puts usage
  exit(command ? 0 : 2)
else
  fail("unknown command #{command.inspect}\n#{usage}")
end
