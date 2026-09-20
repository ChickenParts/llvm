#!/usr/bin/env ruby
require 'tmpdir'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require_relative 'evidence'

Dir.mktmpdir('handoff-evidence-') do |tmp|
  %w[correct wrong-compiler stale-payload duplicate-check incomplete].each do |name|
    root = File.join(tmp, name)
    install = File.join(root, 'install')
    FileUtils.mkdir_p([File.join(install, 'bin'), File.join(root, 'evidence/verification'), File.join(root, 'build')])
    File.write(File.join(install, 'bin/clang'), 'compiler fixture')
    File.write(File.join(root, 'build/CMakeCache.txt'), 'config fixture')
    File.write(File.join(root, 'evidence/compiler-version.txt'), 'version fixture')
    File.write(File.join(root, 'evidence/runtime-revision.txt'), 'revision fixture')
    record = { 'complete' => true, 'compiler_realpath' => File.realpath(File.join(install, 'bin/clang')),
               'payload' => HandoffEvidence.payload(install),
               'checks' => HandoffEvidence::CHECKS.map { |n| { 'name' => n, 'passed' => true } } }
    case name
    when 'wrong-compiler' then record['compiler_realpath'] = '/another/compiler'
    when 'stale-payload' then File.write(File.join(install, 'bin/clang'), 'changed')
    when 'duplicate-check' then record['checks'][0] = record['checks'][1]
    when 'incomplete' then record['complete'] = false
    end
    File.write(File.join(root, 'evidence/verification/results.json'), JSON.generate(record))
    output, status = Open3.capture2e(RbConfig.ruby, File.join(__dir__, 'seal.rb'), root)
    expected = { 'wrong-compiler' => 'another compiler', 'stale-payload' => 'changed since verification',
                 'duplicate-check' => 'verification incomplete', 'incomplete' => 'verification incomplete' }
    if name == 'correct'
      abort output unless status.success? && File.exist?(File.join(install, 'MANIFEST.json'))
      FileUtils.chmod_R('u+w', install)
    else
      abort "unexpected #{name}: #{output}" if status.success? || !output.include?(expected.fetch(name)) || File.exist?(File.join(install, 'MANIFEST.json'))
    end
  end
end
puts '5 sealing evidence checks passed'
