#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative 'link_server'
root = File.realpath(ARGV.fetch(1, '/home/blanham/projects/NeXT/references/original-source/NeXTDPS/ps-45.8'))
helper = File.join(__dir__, 'approved_repairs.rb')
Dir.mktmpdir('windowserver-repair-link-', '/mnt/build/llvm') do |dir|
  profiles = %w[cacheimpl fontshow]
  profiles.each do |name|
    out, status = Open3.capture2e(RbConfig.ruby, helper, '--source-root', root, '--output-dir', dir, '--profile', name, '--stage')
    abort out unless status.success?
  end
  record = { 'helper_sha256' => Digest::SHA256.file(helper).hexdigest,
             'metadata_sha256' => Digest::SHA256.file(File.join(__dir__, 'approved_repair_metadata.rb')).hexdigest,
             'profiles' => profiles.to_h { |name| [name, APPROVED_WINDOWSERVER_REPAIRS.fetch(name)] } }
  receipt = NextstepWindowServerLink.verify_approved_repairs!(record, source_root: root, derived_dir: dir, selection: profiles)
  abort 'repair selection absent from receipt' unless receipt.keys.sort == profiles.sort
  def reject(description)
    begin
      yield
      abort "#{description} accepted"
    rescue NextstepWindowServerLink::LinkError
    end
  end
  reject('stale selection') do
    NextstepWindowServerLink.verify_approved_repairs!(record, source_root: root, derived_dir: dir, selection: ['cacheimpl'])
  end
  reject('duplicate selection') do
    NextstepWindowServerLink.verify_approved_repairs!(record, source_root: root, derived_dir: dir, selection: profiles + ['cacheimpl'])
  end
  changed = Marshal.load(Marshal.dump(record))
  changed['profiles']['cacheimpl']['derived_sha256'] = '0' * 64
  reject('forged derived mapping') do
    NextstepWindowServerLink.verify_approved_repairs!(changed, source_root: root, derived_dir: dir, selection: profiles)
  end
  changed = Marshal.load(Marshal.dump(record))
  changed['profiles']['unknown'] = {}
  reject('unknown repair') do
    NextstepWindowServerLink.verify_approved_repairs!(changed, source_root: root, derived_dir: dir, selection: profiles + ['unknown'])
  end
  changed = Marshal.load(Marshal.dump(record))
  changed['helper_sha256'] = '0' * 64
  reject('stale helper hash') do
    NextstepWindowServerLink.verify_approved_repairs!(changed, source_root: root, derived_dir: dir, selection: profiles)
  end
  source_copy = Dir.mktmpdir('windowserver-original-', '/mnt/build/llvm')
  FileUtils.mkdir_p(File.join(source_copy, 'fonts'))
  profiles.each { |name| FileUtils.cp(File.join(root, 'fonts', "#{name}.c"), File.join(source_copy, 'fonts')) }
  File.open(File.join(source_copy, 'fonts', 'cacheimpl.c'), 'ab') { |f| f.write('tampered') }
  reject('tampered original') do
    NextstepWindowServerLink.verify_approved_repairs!(record, source_root: source_copy, derived_dir: dir, selection: profiles)
  end
  FileUtils.rm_rf(source_copy)
  File.binwrite(File.join(dir, 'fontshow.c'), 'tampered')
  begin
    NextstepWindowServerLink.verify_approved_repairs!(record, source_root: root, derived_dir: dir, selection: profiles)
    abort 'tampered derived input accepted at link'
  rescue NextstepWindowServerLink::LinkError
  end
end
puts 'repair link verification tests pass'

if ARGV[0] && JSON.parse(File.read(File.join(ARGV[0], 'staged-source', 'stage-status.json'))).fetch('stage') == 'DEVELOP'
  build = File.realpath(ARGV.fetch(0))
  provenance_path = File.join(build, 'generated', 'provenance.json')
  manifest_path = File.join(build, 'generated', 'source-manifest.json')
  provenance = JSON.parse(File.read(provenance_path))
  profiles = provenance.fetch('approved_source_repairs').fetch('profiles').keys
  Dir.mktmpdir('windowserver-link-receipt-', '/mnt/build/llvm') do |dir|
    archive_dir = File.join(dir, 'empty-archives')
    FileUtils.mkdir_p(archive_dir)
    startup_root = provenance.fetch('startup_source').fetch('root')
    tools = provenance.fetch('compiler').fetch('tools')
    opts = {
      output: File.join(dir, 'PS'), map: File.join(dir, 'PS.map'),
      log: File.join(dir, 'PS.log'), receipt: File.join(dir, 'PS.json'),
      normalized_dir: File.join(dir, 'normalized'), manifest: manifest_path,
      source_root: root, startup_root: startup_root, provenance: provenance_path,
      expected_provenance_fingerprint: provenance.fetch('fingerprint_sha256'),
      approved_repairs: profiles, approved_repair_dir: File.join(build, 'approved-repairs'),
      stage: 'DEVELOP', startup_object: File.join(startup_root, 'pscrt0.o'),
      syslib: provenance.dig('sdk', 'link_inputs', 'usr/lib/libsys_s.a', 'path'),
      compiler_rt: provenance.dig('compiler', 'compiler_rt', 'path'),
      linker: tools.dig('ld64.lld', 'path'), archiver: tools.dig('llvm-ar', 'path'),
      ranlib: tools.dig('llvm-ranlib', 'path'), stage_status: File.join(build, 'staged-source', 'stage-status.json'),
      stage_dir: File.join(build, 'staged-source'), archive_dir: archive_dir
    }
    code = NextstepWindowServerLink.execute(opts)
    receipt = JSON.parse(File.read(opts.fetch(:receipt)))
    abort "synthetic receipt did not reach expected missing archive: #{receipt['failure']}" unless
      code != 0 && receipt.fetch('failure').include?('missing package archive')
    abort 'synthetic receipt lost approved repair mapping' unless
      receipt.fetch('approved_source_repairs') == provenance.dig('approved_source_repairs', 'profiles')
    abort 'synthetic receipt omitted original staged input validation' unless receipt.fetch('stage_status').fetch('original_source_input_count') > 0
    opts[:source_root] = dir
    code = NextstepWindowServerLink.execute(opts)
    receipt = JSON.parse(File.read(opts.fetch(:receipt)))
    abort "alternate original source root accepted by link" unless code != 0 && receipt.fetch("failure").include?("source root differs")
    opts[:source_root] = root
    unless profiles.empty?
      opts[:approved_repairs] = []
      code = NextstepWindowServerLink.execute(opts)
      receipt = JSON.parse(File.read(opts.fetch(:receipt)))
      abort 'stale profile selection accepted by link' unless code != 0 && receipt.fetch('failure').include?('repair selection differs')
    end
  end
  puts 'synthetic link receipt tests pass'
end
