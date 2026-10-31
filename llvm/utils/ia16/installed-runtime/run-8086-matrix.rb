#!/usr/bin/env ruby
# Qualify exact installed images on disposable, bootable 8086 DOS media.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'rbconfig'
require 'shellwords'
options = { deduplicate_invocations: false }
OptionParser.new do |parser|
  parser.banner = 'Usage: run-8086-matrix.rb --manifest PATH --dos-image DISK --out NEW_DIR --emulator DEBUG_86BOX --rom-root DIR'
  parser.on('--deduplicate-invocations') { options[:deduplicate_invocations] = true }
  %i[manifest images_json dos_image out emulator rom_root].each do |key|
    parser.on("--#{key.to_s.tr('_', '-')} PATH") { |value| options[key] = value }
  end
end.parse!
missing = %i[dos_image out emulator rom_root] - options.keys
abort "missing options: #{missing.join(', ')}" unless missing.empty?
abort 'select exactly one --manifest or --images-json' unless options.key?(:manifest) ^ options.key?(:images_json)
out = Pathname(options[:out]).expand_path
abort "output directory already exists: #{out}" if out.exist?
dos = Pathname(options[:dos_image]).realpath
input_sha256 = Digest::SHA256.file(options[:manifest] || options[:images_json]).hexdigest
inputs = if options[:manifest]
  manifest = JSON.parse(File.read(options[:manifest]))
  abort 'compile/link acceptance has not passed' unless manifest.fetch('status') == 'pass'
  manifest.fetch('models').flat_map do |model, entry|
    entry.fetch('lanes').flat_map do |lto, lane|
      %w[driver direct].map { |kind| { 'model' => model, 'lto' => lto, 'link' => kind,
        'path' => lane.fetch(kind), 'sha256' => lane.fetch('sha256'), 'expected' => 'PASS installed 276' } }
    end
  end
else
  JSON.parse(File.read(options[:images_json]))
end
abort 'no input images' if inputs.empty?
inputs.each do |entry|
  path = Pathname(entry.fetch('path')).realpath
  abort "image changed: #{path}" unless Digest::SHA256.file(path).hexdigest == entry.fetch('sha256')
  entry['path'] = path.to_s
  entry.fetch('expected')
  # This is a DOS batch command, so reject shell syntax rather than attempting
  # host-shell escaping. Quoted arguments retain spaces for the CRT parser.
  arguments = entry.fetch('arguments', [])
  abort 'arguments must be an array' unless arguments.is_a?(Array)
  arguments.each do |argument|
    abort 'unsupported DOS argument' unless argument.is_a?(String) && !argument.match?(/["\r\n<>|%&]/)
  end
  environment = entry.fetch('environment', {})
  abort 'environment must be an object' unless environment.is_a?(Hash)
  environment.each do |name, value|
    abort 'unsupported DOS environment entry' unless name.match?(/\A[A-Za-z_][A-Za-z_0-9]*\z/) && value.is_a?(String) && !value.match?(/["\r\n<>|%&]/)
  end
end
out.mkpath
commands = []
run = lambda do |argv, name|
  argv = argv.map(&:to_s)
  stdout, stderr, status = Open3.capture3(*argv)
  log = out / "#{name}.log"
  File.write(log, "$ #{Shellwords.join(argv)}\n#{stdout}#{stderr}")
  commands << { 'argv' => argv, 'exit' => status.exitstatus, 'log' => log.to_s }
  File.write(out / 'commands.json', JSON.pretty_generate(commands) + "\n")
  abort "#{name} failed; inspect #{log}" unless status.success?
  stdout
end
base = out / 'dos'
base.mkpath
File.binwrite(out / 'boot-sector.bin', File.binread(dos, 512))
%w[IO.SYS MSDOS.SYS COMMAND.COM].each { |name| run.call(['mcopy', '-i', dos, "::#{name}", base / name], "extract-#{name}") }
%w[RECEIPT REJECT].zip([0, 23]).each do |name, code|
  run.call(['nasm', '-f', 'bin', "-DTEST_EXIT_CODE=#{code}", Pathname(__dir__) / 'receipt.asm', '-o', out / "#{name}.COM"], "assemble-#{name}")
end
# Identical link variants share disk storage but are invoked separately.
groups = []
inputs.group_by { |entry| entry.fetch('model') }.each do |model, entries|
  group, hashes = [], {}
  entries.each do |entry|
    bytes = File.size(entry.fetch('path'))
    abort 'one program exceeds the qualified 360 KB disk payload budget' if bytes > 200000
    sha = entry.fetch('sha256')
    if !hashes.key?(sha) && hashes.values.sum + bytes > 200000 && !group.empty?
      groups << [model, group]
      group, hashes = [], {}
    end
    hashes[sha] = bytes
    group << entry
  end
  groups << [model, group] unless group.empty?
end
results = []
groups.each_with_index do |(model, entries), index|
  lane = out / format('%02d-%s', index, model)
  lane.mkpath
  disk = lane / 'boot.img'
  run.call(['mformat', '-C', '-f', '360', '-B', out / 'boot-sector.bin', '-i', disk, '::'], "#{index}-format")
  %w[IO.SYS MSDOS.SYS COMMAND.COM].each { |name| run.call(['mcopy', '-i', disk, base / name, "::#{name}"], "#{index}-stage-#{name}") }
  %w[RECEIPT REJECT].each { |name| run.call(['mcopy', '-i', disk, out / "#{name}.COM", '::'], "#{index}-stage-#{name}") }
  names, receipts, invocations = {}, [], {}
  batch = ['@echo off']
  entries.each_with_index do |entry, n|
    sha = entry.fetch('sha256')
    unless names.key?(sha)
      extension = File.binread(entry.fetch('path'), 2) == 'MZ' ? 'EXE' : 'COM'
      names[sha] = format('P%03d.%s', names.length, extension)
      run.call(['mcopy', '-i', disk, entry.fetch('path'), "::#{names.fetch(sha)}"], "#{index}-stage-program-#{n}")
      bytes, error, status = Open3.capture3('mtype', '-i', disk.to_s, "::#{names.fetch(sha)}")
      abort "staged image hash mismatch: #{error}" unless status.success? && Digest::SHA256.hexdigest(bytes) == sha
    end
    environment = entry.fetch('environment', {})
    scenario = JSON.generate([sha, entry.fetch('expected'), entry.fetch('arguments', []), environment.sort])
    if options[:deduplicate_invocations] && (previous = invocations[scenario])
      receipts << entry.merge('guest_image' => names.fetch(sha), 'receipt' => previous.fetch('receipt'),
                              'execution_index' => previous.fetch('execution_index'), 'shared_receipt' => true)
      next
    end
    receipt = format('R%03d.TXT', n)
    invocations[scenario] = { 'receipt' => receipt, 'execution_index' => n }
    environment.each { |name, value| batch << "set #{name}=#{value}" }
    arguments = entry.fetch('arguments', []).map { |argument| "\"#{argument}\"" }
    batch += [[names.fetch(sha), *arguments, '>', receipt].join(' '), 'if errorlevel 1 goto fail']
    environment.each_key { |name| batch << "set #{name}=" }
    receipts << entry.merge('guest_image' => names.fetch(sha), 'receipt' => receipt,
                            'execution_index' => n, 'shared_receipt' => false)
  end
  batch += ['echo DONE> DONE.TXT', 'RECEIPT.COM', 'goto end', ':fail', 'echo FAIL> FAIL.TXT', 'REJECT.COM', ':end']
  File.binwrite(lane / 'AUTOEXEC.BAT', batch.join("\r\n") + "\r\n")
  run.call(['mcopy', '-i', disk, lane / 'AUTOEXEC.BAT', '::'], "#{index}-stage-autoexec")
  argv = [RbConfig.ruby, Pathname(__dir__) / 'run-8086.rb', '--image', disk, '--out', lane / 'vm',
          '--emulator', options.fetch(:emulator), '--rom-root', options.fetch(:rom_root)]
  stdout, stderr, status = Open3.capture3(*argv.map(&:to_s))
  File.write(lane / 'run.log', stdout + stderr)
  result_path = lane / 'vm/result.json'
  vm = result_path.file? ? JSON.parse(result_path.read) : nil
  guest_disk = lane / 'vm/fixture.img'
  receipts.each do |entry|
    text, _error, found = Open3.capture3('mtype', '-i', guest_disk.to_s, "::#{entry.fetch('receipt')}")
    entry['output'] = found.success? ? text.strip : nil
    entry['status'] = entry['output'] == entry.fetch('expected') ? 'pass' : 'fail'
  end
  _text, _error, done = Open3.capture3('mtype', '-i', guest_disk.to_s, '::DONE.TXT')
  _text, _error, failed = Open3.capture3('mtype', '-i', guest_disk.to_s, '::FAIL.TXT')
  passed = status.success? && vm && vm.fetch('status') == 'pass' && done.success? && !failed.success? && receipts.all? { |entry| entry['status'] == 'pass' }
  results << { 'status' => passed ? 'pass' : 'fail', 'model' => model, 'vm' => vm,
               'physical_invocations' => receipts.count { |entry| !entry.fetch('shared_receipt') }, 'images' => receipts }
  File.write(out / 'results.json', JSON.pretty_generate('status' => results.all? { |r| r['status'] == 'pass' } ? 'pass' : 'fail',
    'input_sha256' => input_sha256, 'dos_source_sha256' => Digest::SHA256.file(dos).hexdigest, 'groups' => results) + "\n")
  abort "8086 #{model} acceptance failed; inspect #{lane}" unless passed
  puts "#{model}: #{receipts.length} exact installed images passed on Intel 8086 (#{receipts.count { |entry| !entry.fetch('shared_receipt') }} executions)"
end
