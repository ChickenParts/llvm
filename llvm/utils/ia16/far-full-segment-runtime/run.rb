#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'shellwords'
require 'json'
require 'digest'
STDOUT.sync = true

root = File.expand_path(__dir__)
out = File.expand_path(ENV.fetch('IA16_RUNS'))
bin = File.realpath(ENV.fetch('IA16_BIN'))
profile = File.expand_path(ENV.fetch('IA16_PROFILE'))
abort 'select a fresh acceptance output directory' if File.directory?(out) && !Dir.empty?(out)
FileUtils.mkdir_p(out)
original = File.read(profile)
compiler = original[/\S+\/bin\/clang(?=\s)/]
abort 'profile does not identify Clang' unless compiler
profile_text = original.gsub(compiler, bin + '/clang')
File.write(out + '/profile.sh', profile_text)
results = {}
%w[compact large].product(%w[O0 O2]).each do |model, opt|
  lane = out + "/#{model}-#{opt}"
  FileUtils.mkdir_p(lane + '/drive')
  prefix = ". #{Shellwords.escape(out + '/profile.sh')} && "
  compile = prefix + "ia16_clang_#{model} -#{opt} -c #{Shellwords.escape(root + '/boundary.c')} -o #{lane}/boundary.o"
  link = prefix + "ia16_link_#{model} #{lane}/boundary.o -o #{lane}/drive/TEST.EXE"
  graph = "rule compile\n  command = #{compile.gsub('$', '$$')}\nrule link\n  command = #{link.gsub('$', '$$')}\nbuild compile: compile\nbuild link: link compile\ndefault link\n"
  File.write(lane + '/build.ninja', graph)
  output, status = Open3.capture2e('ninja', '-C', lane)
  File.write(lane + '/build.log', output)
  abort output unless status.success?
  File.binwrite(lane + '/drive/RUN.BAT', "@echo off\r\nTEST.EXE > RESULT.TXT\r\nif errorlevel 1 goto fail\r\necho DONE> DONE.TXT\r\ngoto end\r\n:fail\r\necho FAIL> FAIL.TXT\r\n:end\r\n")
  config = "[sdl]\nfullscreen=false\noutput=texture\ntexture_renderer=software\n[mouse]\nmouse_capture=nomouse\nmouse_raw_input=false\n[cpu]\ncore=normal\ncputype=386\ncycles=max\n[mixer]\nnosound=true\n[autoexec]\n@echo off\nmount c \"#{lane}/drive\"\nc:\nRUN.BAT\nexit\n"
  File.write(lane + '/dosbox.conf', config)
  env = {'SDL_VIDEODRIVER'=>'offscreen', 'SDL_AUDIODRIVER'=>'dummy',
    'XDG_CONFIG_HOME'=>lane + '/config', 'XDG_DATA_HOME'=>lane + '/data', 'XDG_CACHE_HOME'=>lane + '/cache'}
  %w[config data cache].each { |d| FileUtils.mkdir_p(lane + '/' + d) }
  status = nil
  File.open(lane + '/dosbox.log', 'w') do |log|
    pid = Process.spawn(env, ENV.fetch('DOSBOX_BIN', '/usr/bin/dosbox'), '--set', 'mouse_capture=nomouse', '--set', 'mouse_raw_input=false', '--noprimaryconf', '--nolocalconf', '--conf', lane + '/dosbox.conf', '--exit', out: log, err: [:child,:out], pgroup: true)
    ownership = {pid: pid, state: 'running', lane: lane}
    File.write(lane + '/guest-ownership.json', JSON.pretty_generate(ownership) + "\n")
    begin
      loop do
        waited, status = Process.wait2(pid, Process::WNOHANG)
        break if waited
        if File.exist?(lane + '/drive/DONE.TXT') || File.exist?(lane + '/drive/FAIL.TXT')
          Process.kill('INT', -pid) rescue Errno::ESRCH
          _, status = Process.wait2(pid)
          break
        end
        sleep 0.25
      end
    ensure
      unless status
        Process.kill('TERM', -pid) rescue Errno::ESRCH
        Process.wait(pid) rescue Errno::ECHILD
      end
      ownership[:state] = 'reaped'
      File.write(lane + '/guest-ownership.json', JSON.pretty_generate(ownership) + "\n")
    end
  end
  receipt = File.file?(lane + '/drive/RESULT.TXT') ? File.read(lane + '/drive/RESULT.TXT').strip : nil
  passed = receipt == 'PASS 320' && File.file?(lane + '/drive/DONE.TXT') && !File.exist?(lane + '/drive/FAIL.TXT')
  results["#{model}-#{opt}"] = {passed: passed, receipt: receipt, image_sha256: Digest::SHA256.file(lane + '/drive/TEST.EXE').hexdigest}
  File.write(out + '/results.json', JSON.pretty_generate(results) + "\n")
  abort "FAIL #{model}/#{opt}: #{receipt.inspect}" unless passed
  puts "PASS #{model}/#{opt}: complete-bank BSS, initialized and struct storage; first, high-half and last bytes; static last-byte pointer"
end
