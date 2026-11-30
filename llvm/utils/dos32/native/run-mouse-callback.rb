#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'socket'

abort 'Usage: run-mouse-callback.rb CLANG RESOURCE BOOT CWSDPMI CHKMOUSE DOSMARK NEW_OUTPUT' unless ARGV.size == 7
clang, resource, boot, dpmi, mouse, mark = ARGV.first(6).map { |p| File.realpath(p) }
out = File.expand_path(ARGV[6])
abort 'Output already exists' if File.exist?(out)
FileUtils.mkdir_p(out)
source = File.join(__dir__, 'mouse_callback_probe.c')
inputs = [clang, boot, dpmi, mouse, mark, source, __FILE__,
          File.join(resource, 'lib/dos32/include/dos32/bridge.h'),
          File.join(resource, 'lib/dos32/DOS32.A')]
hashes = inputs.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }
abort 'Paths with spaces are unsupported' if (inputs + [out]).any? { |p| p.match?(/\s/) }
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule cc
    command = #{clang} --target=i386-pc-msdos -march=i386 -mgeneral-regs-only -resource-dir #{resource} -std=gnu23 -O2 -fno-stack-protector -Wall -Wextra -Werror #{source} -o $out
  build CALLBACK.EXE: cc #{source}
NINJA
abort 'Ninja failed' unless system('ninja', '-C', out, 'CALLBACK.EXE')
disk = File.join(out, 'guest.img')
FileUtils.cp(boot, disk)
batch = [ '@ECHO OFF', 'CHKMOUSE /PS2', 'IF ERRORLEVEL 1 GOTO FAIL', 'CWSDPMI -p',
          'CALLBACK.EXE', 'IF ERRORLEVEL 1 GOTO FAIL', 'CHKMOUSE /U',
          'IF ERRORLEVEL 1 GOTO FAIL', 'DOSMARK CALLBACK_DONE', 'GOTO END',
          ':FAIL', 'DOSMARK CALLBACK_FAIL: batch', ':END' ].join("\r\n") + "\r\n"
bat = File.join(out, 'AUTOEXEC.BAT')
File.binwrite(bat, batch)
{bat => 'AUTOEXEC.BAT', mouse => 'CHKMOUSE.EXE', dpmi => 'CWSDPMI.EXE',
 mark => 'DOSMARK.COM', File.join(out, 'CALLBACK.EXE') => 'CALLBACK.EXE'}.each do |path, name|
  abort "mcopy #{name} failed" unless system('mcopy', '-o', '-i', disk, path, "::#{name}")
end
serial = File.join(out, 'serial.log')
qmp_path = File.join(out, 'qmp.sock')
name = "llvm-issue369-#{Process.pid}"
command = ['qemu-system-i386', '-name', name, '-machine', 'pc,accel=tcg',
           '-cpu', '486', '-m', '64', '-display', 'none', '-monitor', 'none',
           '-serial', "file:#{serial}", '-qmp', "unix:#{qmp_path},server=on,wait=off",
           '-no-reboot', '-boot', 'a', '-nic', 'none', '-drive', "file=#{disk},format=raw,if=floppy"]
pid = Process.spawn(*command, out: File.join(out, 'qemu.log'), err: [:child, :out])
receipt = {pid: pid, command: command, inputs: hashes, state: 'running'}
File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
reaped = false
begin
  until File.socket?(qmp_path)
    raise 'QEMU exited before QMP' if Process.waitpid(pid, Process::WNOHANG)
    sleep 0.02
  end
  socket = UNIXSocket.new(qmp_path)
  greeting = JSON.parse(socket.gets || '{}')
  raise 'Missing QMP greeting' unless greeting.key?('QMP')
  qmp = lambda do |execute, args = {}|
    socket.puts(JSON.generate(execute: execute, arguments: args))
    loop do
      reply = JSON.parse(socket.gets || raise('QMP closed'))
      raise reply['error'].inspect if reply.key?('error')
      break reply['return'] if reply.key?('return')
    end
  end
  qmp.call('qmp_capabilities')
  mice = qmp.call('query-mice')
  ps2 = mice.find { |m| m['name'].downcase.match?(/ps\/?2/) }
  qmp.call('human-monitor-command', {'command-line' => "mouse_set #{ps2.fetch('index')}"}) if ps2
  rel = lambda do |delta|
    qmp.call('input-send-event', {'events' => [{'type' => 'rel', 'data' => {'axis' => 'x', 'value' => delta}}]})
  end
  button = lambda do |down|
    qmp.call('input-send-event', {'events' => [{'type' => 'btn', 'data' => {'button' => 'left', 'down' => down}}]})
  end
  actions = [ ['CALLBACK_READY', -> { rel.call(20) }],
              ['CALLBACK_MOVED', -> { button.call(true) }],
              ['CALLBACK_PRESSED', -> { rel.call(12) }],
              ['CALLBACK_DRAGGED', -> { button.call(false) }],
              ['CALLBACK_RELEASED', -> { rel.call(4) }] ]
  9.times { |n| actions << ["CALLBACK_TICK#{n}", -> { rel.call(n.even? ? -4 : 4) }] }
  actions << ['CALLBACK_RESTORED', -> { button.call(true) }]
  actions << ['CALLBACK_REPRESSED', -> { button.call(false) }]
  actions << ['CALLBACK_REMOVED', -> { rel.call(20) }]
  index = 0
  loop do
    contents = File.exist?(serial) ? File.binread(serial) : ''
    raise contents if contents.include?('CALLBACK_FAIL:')
    if index < actions.size && contents.include?(actions[index][0])
      actions[index][1].call
      index += 1
    end
    break if contents.include?('CALLBACK_DONE')
    raise 'QEMU exited before completion' if Process.waitpid(pid, Process::WNOHANG)
    sleep 0.02
  end
  contents = File.binread(serial)
  raise 'Missing callback pass' unless contents.include?('CALLBACK_PASS') && index == actions.size
  qmp.call('quit')
  _, status = Process.wait2(pid)
  reaped = true
  receipt[:exit_status] = status.exitstatus
  receipt[:state] = 'passed'
ensure
  receipt[:state] = 'failed' unless receipt[:state] == 'passed'
  unless reaped
    begin
      Process.kill('TERM', pid)
      Process.wait(pid)
    rescue Errno::ESRCH, Errno::ECHILD
    end
  end
  socket&.close
  File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
end
ps, status = Open3.capture2('ps', '-eo', 'args')
abort 'Could not inspect process list' unless status.success?
abort 'Owned QEMU remains' if ps.lines.any? { |line| line.include?('qemu-system') && line.include?(name) }
abort 'Inputs changed' unless inputs.all? { |p| Digest::SHA256.file(p).hexdigest == hashes[p] }
puts 'PASS DOS32 mouse callback'
