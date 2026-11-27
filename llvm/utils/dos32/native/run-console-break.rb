#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'json'
require 'open3'
require 'shellwords'
require 'socket'

abort 'Usage: run-console-break.rb CLANG BOOT_IMAGE CWSDPMI_EXE MSDOS_GUEST_RB OUTPUT' unless ARGV.length == 5
clang, boot, dpmi, runner = ARGV.first(4).map { |path| File.realpath(path) }
out = File.join(File.realpath(File.dirname(ARGV.fetch(4))), File.basename(ARGV.fetch(4)))
repo = File.realpath(File.expand_path('../../../..', __dir__))
abort 'Use a fresh output directory outside the repository' if out == repo || out.start_with?(repo + '/')
Dir.mkdir(out)

inputs = {
  boot => '439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0',
  dpmi => 'd382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8',
  runner => '2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6'
}
inputs.each do |path, expected|
  abort "Unexpected SHA-256 for #{path}" unless Digest::SHA256.file(path).hexdigest == expected
end

source = File.join(__dir__, 'console-break.c')
reporter_source = File.expand_path('../host/DOSMARK.asm', __dir__)
ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
shell = ->(path) { Shellwords.escape(path).gsub('$', '$$') }
# Use the Clang driver's normal resource selection and static native SDK link.
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule c
    command = #{shell.call(clang)} --target=i386-pc-msdos -std=c23 -O2 -Wall -Wextra -Werror $in -o $out
  rule marker
    command = nasm -w+error -f bin $in -o $out
  build CTLPROBE.EXE: c #{ninja_path.call(source)}
  build DOSMARK.COM: marker #{ninja_path.call(reporter_source)}
  build SIGNAL.EXE: c signal-header.c
NINJA
File.write(File.join(out, 'signal-header.c'), "#include <signal.h>\nint main(void) { return raise(SIGINT); }\n")
abort 'Could not build the DOS32 console fixture' unless system('ninja', '-C', out, 'CTLPROBE.EXE', 'DOSMARK.COM')
diagnostic, status = Open3.capture2e('ninja', '-C', out, 'SIGNAL.EXE')
File.write(File.join(out, 'signal-header.log'), diagnostic)
abort 'Expected the native SDK to reject <signal.h>' if status.success? ||
                                                       !diagnostic.include?("'signal.h' file not found")

def qmp(socket, command, arguments = {})
  socket.puts(JSON.generate(execute: command, arguments: arguments))
  loop do
    line = socket.gets || raise(EOFError, "QMP closed during #{command}")
    reply = JSON.parse(line)
    raise reply.fetch('error').inspect if reply.key?('error')
    return reply.fetch('return') if reply.key?('return')
  end
end

def open_monitor(path)
  socket = UNIXSocket.new(path)
  socket.gets || raise('QMP greeting missing')
  qmp(socket, 'qmp_capabilities')
  socket
rescue StandardError
  socket&.close
  raise
end

def send_keys(socket, codes)
  qmp(socket, 'send-key', keys: codes.map { |code| {type: 'qcode', data: code} })
end

batch = [
  'SET TMP=A:', 'SET TEMP=A:', 'CWSDPMI -p', 'BREAK ON',
  'DOSMARK DOS32BREAK_BEGIN', 'CTLPROBE.EXE > OUTPUT.BIN',
  'IF ERRORLEVEL 38 GOTO FAIL', 'IF NOT ERRORLEVEL 37 GOTO FAIL',
  'DOSMARK DOS32BREAK_DONE', 'GOTO END', ':FAIL',
  'DOSMARK DOS32BREAK_FAIL: expected status 37', ':END'
]
expected_markers = %w[DOS32BREAK_BEGIN DOS32BREAK_READY DOS32BREAK_DONE]
expected_output = "n\r\n".b + [71, 37].pack('v*')
{ 'control' => [], 'ctrl-c' => %w[ctrl c], 'ctrl-break' => %w[ctrl pause] }.each do |lane, chord|
  guest = File.join(out, lane)
  serial = File.join(guest, 'serial.log')
  monitor = File.join(out, "#{lane}.sock")
  abort 'Use a shorter output path for the keyboard monitor' if monitor.bytesize > 100
  pid = Process.spawn(
    'ruby', runner, '--name', 'DOS32BREAK', '--boot-image', boot,
    '--program', File.join(out, 'CTLPROBE.EXE'), '--out', guest,
    '--source', source, '--stage', "#{dpmi}=CWSDPMI.EXE",
    '--stage', "#{File.join(out, 'DOSMARK.COM')}=DOSMARK.COM", '--cpu', '486', '--memory', '128',
    '--autoexec', batch.join('\n'), '--extra-qemu=-qmp',
    "--extra-qemu=unix:#{monitor},server=on,wait=off",
    '--extra-qemu=-name', "--extra-qemu=llvm-dos32-console-#{lane}",
    out: File.join(out, "#{lane}.log"), err: [:child, :out]
  )
  guest_status = nil
  socket = nil
  begin
    loop do
      finished = Process.waitpid2(pid, Process::WNOHANG)
      if finished
        guest_status = finished.last
        raise "DOS guest exited before console readiness: #{lane}"
      end
      break if File.file?(serial) && File.binread(serial).include?("DOS32BREAK_READY\r\n")
      sleep 0.05
    end
    socket = open_monitor(monitor)
    unless chord.empty?
      send_keys(socket, chord)
      sleep 0.15 # Release the chord before typing the control input.
    end
    send_keys(socket, ['n'])
    sleep 0.15
    send_keys(socket, ['ret'])
    guest_status = Process.waitpid2(pid).last
    raise "DOS guest failed: #{lane}" unless guest_status.success?
  ensure
    unless guest_status
      begin
        socket ||= open_monitor(monitor) if File.socket?(monitor)
        qmp(socket, 'quit') if socket
      rescue EOFError, SystemCallError
        # QEMU may have exited while processing the request.
      end
      Process.waitpid2(pid)
    end
    socket&.close
  end

  result = JSON.parse(File.read(File.join(guest, 'result.json')))
  unless result.fetch('finished') && result.fetch('failure_lines').empty? &&
         result.fetch('qemu_exit_status').zero? && result.fetch('boot_image_unchanged') &&
         result.fetch('cpu') == '486' && result.fetch('memory_mb') == 128 &&
         result.fetch('autoexec_bat') == (['@ECHO OFF'] + batch).join("\r\n") + "\r\n" &&
         File.binread(serial).lines.map(&:chomp) == expected_markers
    abort "Incomplete guest console acceptance: #{lane}"
  end
  output = File.join(guest, 'OUTPUT.BIN')
  abort "Could not read the DOS result: #{lane}" unless system(
    'mcopy', '-i', File.join(guest, 'dos32break.img'), '::OUTPUT.BIN', output
  )
  actual = File.binread(output)
  abort "Unexpected console bytes or DOS child status in #{lane}: #{actual.unpack1('H*')}" unless actual == expected_output
  puts "PASS #{lane}: console line, normal child exit 71, and subsequent child exit 37"
end
