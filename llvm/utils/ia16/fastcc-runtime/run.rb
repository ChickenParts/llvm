#!/usr/bin/env ruby
# Build and execute the IA-16 WatCall ABI fixture in all DOS memory models.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'

MODELS = %w[tiny small medium compact large].freeze
ROOT = Pathname(__dir__).realpath

options = { models: MODELS, emulator: 'dosbox', extra_sources: [],
            optflag: '-Os', internal_fastcc: false }
OptionParser.new do |parser|
  parser.banner = 'Usage: run.rb --profile PATH --out DIR [--emulator PATH]'
  parser.on('--profile PATH', 'Generated profile.sh from build-clang-sysroot.rb') do |value|
    options[:profile] = value
  end
  parser.on('--out DIR', 'Fresh acceptance output directory') { |value| options[:out] = value }
  parser.on('--extra-source PATH', 'Additional TU defining ia16_fastcc_extra_test') do |value|
    options[:extra_sources] << value
  end
  parser.on('--optflag FLAG', 'One optimization level: -O0, -O1, -O2, -O3, -Os or -Oz') do |value|
    options[:optflag] = value
  end
  parser.on('--internal-fastcc', 'Use the C default and verify optimized internal fastcc calls') do
    options[:internal_fastcc] = true
  end
  parser.on('--models LIST', 'Comma-separated memory models') do |value|
    options[:models] = value.split(',').map(&:strip)
  end
  parser.on('--emulator PATH', 'DOSBox executable') { |value| options[:emulator] = value }
end.parse!
abort 'missing required option: --profile PATH' unless options[:profile]
abort 'missing required option: --out DIR' unless options[:out]
abort 'select at least one supported model' if
  options[:models].empty? || !(options[:models] - MODELS).empty?
abort "unsupported optimization flag: #{options[:optflag]}" unless
  %w[-O0 -O1 -O2 -O3 -Os -Oz].include?(options[:optflag])

profile = Pathname(options[:profile]).realpath
out = Pathname(options[:out]).expand_path
abort "output directory already contains files: #{out}" if out.exist? && !out.children.empty?
abort 'profile and output paths may not contain whitespace' if
  [profile, out].any? { |path| path.to_s.match?(/\s/) }

resolve_executable = lambda do |name|
  candidates = name.include?(File::SEPARATOR) ? [name] :
    ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).map { |directory| File.join(directory, name) }
  candidate = candidates.find { |path| File.file?(path) && File.executable?(path) }
  abort "executable not found: #{name}" unless candidate
  Pathname(candidate).realpath
end

emulator = resolve_executable.call(options[:emulator])
source = ROOT / 'fixture.c'
sources = [source] + options[:extra_sources].map { |path| Pathname(path).realpath }
abort 'fixture source basenames must be unique' unless
  sources.map(&:basename).uniq.length == sources.length
source_hashes = sources.to_h { |path| [path.to_s, Digest::SHA256.file(path).hexdigest] }
out.mkpath
manifest = { 'status' => 'running', 'profile' => profile.to_s,
             'profile_sha256' => Digest::SHA256.file(profile).hexdigest,
             'optimization' => options[:optflag],
             'abi_mode' => options[:internal_fastcc] ? 'internal-fastcc' : 'watcall-default',
             'fixture_sources' => sources.map do |path|
               { 'path' => path.to_s, 'sha256' => source_hashes.fetch(path.to_s) }
             end,
             'models' => {} }
save = lambda { File.write(out / 'results.json', JSON.pretty_generate(manifest) + "\n") }
save.call

ninja_path = lambda do |path|
  path.to_s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

options[:models].each do |model|
  lane = out / model
  lane.mkpath
  lane_sources = sources.map do |input|
    lane_source = lane / input.basename
    FileUtils.cp(input, lane_source)
    lane_source
  end
  objects = lane_sources.each_index.map { |index| lane / "fixture-#{index}.o" }
  stem = "W#{model.upcase[0, 7]}"
  image = lane / (stem + (model == 'tiny' ? '.COM' : '.EXE'))
  map = lane / 'fixture.map'
  rules = []
  default_cc = options[:internal_fastcc] ? '' : '-fdefault-calling-conv=watcall '
  objects.each_index do |index|
    compile = ". #{Shellwords.escape(profile.to_s)} && " \
              "ia16_clang_#{model} #{default_cc}" \
              "#{options[:optflag]} -fwatcom-compat -fno-stack-protector " \
              "#{'-DIA16_FASTCC_EXTRA_TEST=1 ' if index.zero? && options[:extra_sources].any?}" \
              "-c #{Shellwords.escape(lane_sources[index].to_s)} " \
              "-o #{Shellwords.escape(objects[index].to_s)}"
    rules += [
      "rule compile_#{index}",
      '  command = ' + Shellwords.join(['bash', '-e', '-c', compile]).gsub('$', '$$'),
      "build #{ninja_path.call(objects[index])}: compile_#{index} " \
        "#{ninja_path.call(lane_sources[index])} | #{ninja_path.call(profile)}"
    ]
  end
  ir = lane / 'fixture.ll'
  if options[:internal_fastcc]
    emit_ir = ". #{Shellwords.escape(profile.to_s)} && " \
              "ia16_clang_#{model} #{default_cc}" \
              "#{options[:optflag]} -fwatcom-compat -fno-stack-protector " \
              "#{'-DIA16_FASTCC_EXTRA_TEST=1 ' if options[:extra_sources].any?}" \
              "-S -emit-llvm #{Shellwords.escape(lane_sources.first.to_s)} " \
              "-o #{Shellwords.escape(ir.to_s)}"
    rules += [
      'rule emit_internal_fastcc_ir',
      '  command = ' + Shellwords.join(['bash', '-e', '-c', emit_ir]).gsub('$', '$$'),
      "build #{ninja_path.call(ir)}: emit_internal_fastcc_ir " \
        "#{ninja_path.call(lane_sources.first)} | #{ninja_path.call(profile)}"
    ]
  end
  link = ". #{Shellwords.escape(profile.to_s)} && " \
         "ia16_link_#{model} -Wl,--gc-sections " \
         "-Wl,-Map,#{Shellwords.escape(map.to_s)} " \
         "#{objects.map { |object| Shellwords.escape(object.to_s) }.join(' ')} " \
         "-o #{Shellwords.escape(image.to_s)}"
  rules += [
    'rule link',
    '  command = ' + Shellwords.join(['bash', '-e', '-c', link]).gsub('$', '$$'),
    "build #{ninja_path.call(image)}: link #{objects.map { |object| ninja_path.call(object) }.join(' ')} | #{ninja_path.call(profile)}",
    "build all: phony #{([image] + (options[:internal_fastcc] ? [ir] : [])).map { |path| ninja_path.call(path) }.join(' ')}",
    'default all'
  ]
  File.write(lane / 'build.ninja', rules.join("\n") + "\n")
  stdout, stderr, status = Open3.capture3('ninja', '-C', lane.to_s, '-v', 'all')
  File.write(lane / 'build.log', stdout + stderr)
  unless status.success?
    manifest['status'] = 'fail'
    manifest['error'] = "#{model}: Ninja compile/link failed"
    save.call
    abort "#{model}: Ninja compile/link failed; inspect #{lane / 'build.log'}"
  end
  if options[:internal_fastcc]
    optimized_ir = ir.read
    function_is_fastcc = optimized_ir.match?(/define internal fastcc [^\n]*@f\(i16\b/)
    calls = optimized_ir.lines.grep(/call fastcc [^\n]*@f\(/)
    calls_have_dynamic_args = calls.length == 2 && calls.all? do |line|
      line.match?(/@f\(i16 (?:noundef )?%[^,]+, i16 (?:noundef )?%/)
    end
    unless function_is_fastcc && calls_have_dynamic_args
      manifest['status'] = 'fail'
      manifest['error'] = "#{model}: optimized IR does not contain two dynamic-argument internal fastcc calls"
      save.call
      abort manifest['error']
    end
  end
  abort "#{model}: empty DOS image" unless image.file? && image.size.positive?
  mz = File.binread(image, 2) == 'MZ'
  abort "#{model}: expected #{model == 'tiny' ? 'COM' : 'MZ'} image" unless
    mz == (model != 'tiny')

  manifest['models'][model] = {
    'image' => image.to_s, 'image_sha256' => Digest::SHA256.file(image).hexdigest,
    'image_bytes' => image.size, 'format' => model == 'tiny' ? 'COM' : 'MZ',
    'build_graph' => (lane / 'build.ninja').to_s
  }
  if options[:internal_fastcc]
    manifest['models'][model]['optimized_ir'] = ir.to_s
    manifest['models'][model]['optimized_ir_sha256'] = Digest::SHA256.file(ir).hexdigest
  end
  save.call
end

drive = out / 'drive'
drive.mkpath
batch = ['@echo off']
options[:models].each do |model|
  row = manifest.fetch('models').fetch(model)
  image = Pathname(row.fetch('image'))
  FileUtils.cp(image, drive / image.basename)
  receipt = "#{model.upcase}.TXT"
  batch += [image.basename.to_s, 'if errorlevel 1 goto fail',
            "echo PASS #{model}> #{receipt}"]
  row['receipt'] = receipt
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
        'XDG_CONFIG_HOME' => (out / 'config').to_s,
        'XDG_DATA_HOME' => (out / 'data').to_s,
        'XDG_CACHE_HOME' => (out / 'cache').to_s }
argv = [emulator, '--set', 'mouse_capture=nomouse', '--set', 'mouse_raw_input=false',
        '--noprimaryconf', '--nolocalconf', '--conf', out / 'dosbox.conf', '--exit']
pid = nil
status = nil
stopped_after_receipt = false
begin
  File.open(out / 'dosbox.log', 'w') do |log|
    pid = Process.spawn(env, *argv.map(&:to_s), chdir: out.to_s,
                        out: log, err: [:child, :out], pgroup: true)
    ownership = { 'state' => 'running', 'namespace_pid' => pid,
                  'command' => argv.map(&:to_s) }
    File.write(out / 'guest-ownership.json', JSON.pretty_generate(ownership) + "\n")
    loop do
      waited, status = Process.wait2(pid, Process::WNOHANG)
      break if waited
      if (drive / 'DONE.TXT').file? || (drive / 'FAIL.TXT').file?
        stopped_after_receipt = true
        begin
          Process.kill('INT', -pid)
        rescue Errno::ESRCH
          # The emulator may exit as soon as the batch file reaches EXIT.
        end
        _, status = Process.wait2(pid)
        break
      end
      sleep 0.25
    end
    ownership['state'] = 'reaped'
    ownership['exit'] = status.exitstatus
    ownership['signal'] = status.termsig
    File.write(out / 'guest-ownership.json', JSON.pretty_generate(ownership) + "\n")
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

options[:models].each do |model|
  row = manifest.fetch('models').fetch(model)
  receipt = drive / row.fetch('receipt')
  row['guest_output'] = receipt.file? ? receipt.read.strip : nil
  row['status'] = row['guest_output'] == "PASS #{model}" ? 'pass' : 'fail'
end
passed = (drive / 'DONE.TXT').file? && !(drive / 'FAIL.TXT').exist? &&
         options[:models].all? { |model| manifest.dig('models', model, 'status') == 'pass' }
manifest['status'] = passed ? 'pass' : 'fail'
manifest['emulator'] = emulator.to_s
manifest['emulator_sha256'] = Digest::SHA256.file(emulator).hexdigest
manifest['emulator_exit'] = status&.exitstatus
manifest['emulator_signal'] = status&.termsig
manifest['stopped_after_guest_receipt'] = stopped_after_receipt
save.call
puts "#{passed ? 'PASS' : 'FAIL'}: WatCall runtime #{passed ? 'passed' : 'failed'} in #{options[:models].length} model(s)"
abort "guest acceptance failed; inspect #{out}" unless passed
