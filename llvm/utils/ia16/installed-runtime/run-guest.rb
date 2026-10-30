#!/usr/bin/env ruby
# Run the exact installed-runtime acceptance images in a headless DOSBox guest.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'

options = { emulator: '/usr/bin/dosbox' }
OptionParser.new do |parser|
  parser.banner = 'Usage: run-guest.rb --manifest PATH --out DIR [--emulator PATH]'
  parser.on('--manifest PATH') { |value| options[:manifest] = value }
  parser.on('--out DIR') { |value| options[:out] = value }
  parser.on('--emulator PATH') { |value| options[:emulator] = value }
end.parse!
abort 'missing --manifest or --out' unless options[:manifest] && options[:out]
manifest_path = Pathname(options[:manifest]).realpath
manifest = JSON.parse(manifest_path.read)
abort 'compile/link acceptance has not passed' unless manifest.fetch('status') == 'pass'
out = Pathname(options[:out]).expand_path
abort "output directory contains files: #{out}" if out.exist? && !out.children.empty?
emulator = Pathname(options[:emulator]).realpath
out.mkpath
drive = out / 'drive'
drive.mkpath
images = []
batch = ['@echo off']
manifest.fetch('models').each do |model, entry|
  entry.fetch('lanes').each do |lto, lane|
    %w[driver direct].each do |kind|
      source = Pathname(lane.fetch(kind))
      abort "image changed after acceptance: #{source}" unless Digest::SHA256.file(source).hexdigest == lane.fetch('sha256')
      stem = format('P%03d', images.length)
      image = stem + (model == 'tiny' ? '.COM' : '.EXE')
      receipt = stem + '.TXT'
      FileUtils.cp(source, drive / image)
      batch += ["#{image} > #{receipt}", 'if errorlevel 1 goto fail']
      images << { 'model' => model, 'lto' => lto, 'link' => kind, 'image' => image,
                  'sha256' => lane.fetch('sha256'), 'receipt' => receipt }
    end
  end
end
batch += ['echo DONE> DONE.TXT', 'goto end', ':fail', 'echo FAIL> FAIL.TXT', ':end']
File.binwrite(drive / 'RUN.BAT', batch.join("\r\n") + "\r\n")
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
  mount c "#{drive}"
  c:
  RUN.BAT
  exit
CONF
File.write(out / 'dosbox.conf', config)
%w[config data cache].each { |name| (out / name).mkpath }
env = { 'SDL_VIDEODRIVER' => 'offscreen', 'SDL_AUDIODRIVER' => 'dummy',
        'XDG_CONFIG_HOME' => (out / 'config').to_s, 'XDG_DATA_HOME' => (out / 'data').to_s,
        'XDG_CACHE_HOME' => (out / 'cache').to_s }
argv = [emulator, '--set', 'mouse_capture=nomouse', '--set', 'mouse_raw_input=false',
        '--noprimaryconf', '--nolocalconf', '--conf', out / 'dosbox.conf', '--exit']
pid = nil
status = nil
stopped_after_receipt = false
begin
  File.open(out / 'dosbox.log', 'w') do |log|
    pid = Process.spawn(env, *argv.map(&:to_s), chdir: out.to_s, out: log, err: [:child, :out], pgroup: true)
    loop do
      waited, status = Process.wait2(pid, Process::WNOHANG)
      break if waited
      if (drive / 'DONE.TXT').file? || (drive / 'FAIL.TXT').file?
        stopped_after_receipt = true
        begin
          Process.kill('INT', -pid)
        rescue Errno::ESRCH
        end
        _, status = Process.wait2(pid)
        break
      end
      sleep 0.25
    end
  end
ensure
  if pid && !status
    begin
      Process.kill('TERM', -pid)
      Process.wait(pid)
    rescue Errno::ESRCH, Errno::ECHILD
    end
  end
end
images.each do |entry|
  path = drive / entry.fetch('receipt')
  entry['output'] = path.file? ? path.read.strip : nil
  entry['status'] = entry['output'] == 'PASS installed 276' ? 'pass' : 'fail'
end
passed = (drive / 'DONE.TXT').file? && !(drive / 'FAIL.TXT').exist? && images.all? { |entry| entry['status'] == 'pass' }
result = { 'status' => passed ? 'pass' : 'fail', 'images' => images,
           'manifest_sha256' => Digest::SHA256.file(manifest_path).hexdigest,
           'emulator' => emulator.to_s, 'emulator_sha256' => Digest::SHA256.file(emulator).hexdigest,
           'emulated_cpu' => '386', 'emulator_exit' => status.exitstatus,
           'emulator_signal' => status.termsig, 'stopped_after_guest_receipt' => stopped_after_receipt }
File.write(out / 'results.json', JSON.pretty_generate(result) + "\n")
puts "#{passed ? 'PASS' : 'FAIL'}: #{images.count { |entry| entry['status'] == 'pass' }}/#{images.length} installed images"
abort "guest acceptance failed; inspect #{out}" unless passed
