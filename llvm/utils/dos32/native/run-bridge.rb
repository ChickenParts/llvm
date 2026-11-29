#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true
require 'fileutils'
require 'json'
require 'shellwords'

abort 'Usage: run-bridge.rb CLANG RESOURCE BOOT CWSDPMI CHKMOUSE DOSMARK GUEST_RUNNER NEW_OUTPUT' unless ARGV.size == 8
clang, resource, boot, dpmi, mouse, mark, runner = ARGV.first(7).map { |p| File.realpath(p) }
out = File.expand_path(ARGV[7])
abort 'Output already exists' if File.exist?(out)
FileUtils.mkdir_p(out)
source = File.join(__dir__, 'bridge_probe.c')
escape = ->(s) { Shellwords.escape(s).gsub('$', '$$') }
ninja_path = ->(s) { s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule cc
    command = #{escape.call(clang)} --target=i386-pc-msdos -resource-dir #{escape.call(resource)} -std=c23 -O2 -Wall -Wextra -Werror $in -o $out
  build BRIDGE.EXE: cc #{ninja_path.call(source)}
NINJA
abort 'Ninja failed' unless system('ninja', '-C', out, 'BRIDGE.EXE')
batch = ['DOSMARK BRIDGE367_BEGIN', 'CHKMOUSE /TEST', 'CWSDPMI -p', 'BRIDGE.EXE',
         'IF ERRORLEVEL 1 GOTO FAIL', 'DOSMARK BRIDGE367_DONE', 'GOTO END',
         ':FAIL', 'DOSMARK BRIDGE367_FAIL: probe', ':END']
name = "llvm-bridge-#{Process.pid}"
args = ['ruby', runner, '--name', 'BRIDGE367', '--boot-image', boot,
        '--program', mark, '--out', File.join(out, 'guest'), '--cpu', '486',
        '--memory', '64', '--source', source, '--stage', "#{dpmi}=CWSDPMI.EXE",
        '--stage', "#{mouse}=CHKMOUSE.EXE", '--stage', "#{out}/BRIDGE.EXE=BRIDGE.EXE",
        '--autoexec', batch.join('\\n'), '--extra-qemu=-name', "--extra-qemu=#{name}"]
abort 'Guest failed' unless system(*args)
result = JSON.parse(File.read(File.join(out, 'guest/result.json')))
abort 'Invalid guest result' unless result['finished'] && result['failure_lines'].empty? &&
                                    result['qemu_exit_status'] == 0 && result['boot_image_unchanged']
processes = IO.popen(['ps', '-eo', 'args'], &:read)
abort 'Owned QEMU process remains' if processes.lines.any? { |line| line.include?(name) && line.include?('qemu-system') }
puts 'PASS DOS32 bridge'
