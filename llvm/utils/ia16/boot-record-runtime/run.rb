#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'shellwords'

abort 'Usage: run.rb LLVM_IA16_BOOT NEW_OUTPUT_DIR' unless ARGV.size == 2
tool, output = ARGV.map { |path| File.expand_path(path) }
abort "missing executable #{tool}" unless File.executable?(tool)
abort "output already exists: #{output}" if File.exist?(output) || File.symlink?(output)
FileUtils.mkdir_p(output)

options = {'CLANG' => '--clang', 'LD_LLD' => '--lld'}.flat_map do |name, flag|
  ENV.key?(name) ? [flag, File.expand_path(ENV.fetch(name))] : []
end
ninja_tool = ([tool] + options).shelljoin.gsub('$') { '$$' }
profiles = [
  {name: 'fat12', fat: 12, kilobytes: 1440, header_bytes: 62},
  {name: 'fat16', fat: 16, kilobytes: 16384, header_bytes: 62, partition_type: 6},
  {name: 'fat32', fat: 32, kilobytes: 65536, header_bytes: 90, partition_type: 12}
]

def run!(*command)
  abort "failed: #{command.shelljoin}" unless system(*command)
end

def read_sector(path, standalone: true)
  abort "invalid sector file size #{path}" if standalone && File.size(path) != 512
  sector = File.binread(path, 512)
  abort "invalid sector #{path}" unless sector.size == 512 && sector.byteslice(510, 2) == "\x55\xaa".b
  sector
end

def copy_sparse(source, destination)
  File.open(source, 'rb') do |input|
    while (chunk = input.read(64 * 1024))
      if chunk.count("\0") == chunk.bytesize
        destination.seek(chunk.bytesize, IO::SEEK_CUR)
      else
        destination.write(chunk)
      end
    end
  end
  destination.truncate(destination.pos)
end

def run_guest(profile, drive, source)
  before = Digest::SHA256.file(source).hexdigest
  command = [
    ENV.fetch('QEMU', 'qemu-system-i386'), '-machine', 'pc,accel=tcg',
    '-cpu', '486', '-m', '16', '-display', 'none', '-monitor', 'none',
    '-serial', 'none', '-nic', 'none', '-boot', drive.start_with?('if=ide') ? 'c' : 'a',
    '-drive', drive, '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04'
  ]
  child = Process.spawn(*command, out: "#{profile}.qemu.log", err: [:child, :out])
  begin
    File.write("#{profile}.owner", "pid=#{child}\n")
    _, status = Process.wait2(child)
    child = nil
    abort "#{profile}: expected guest exit 33, got #{status.inspect}" unless status.exitstatus == 33
  ensure
    if child
      begin
        Process.kill('TERM', child)
        Process.wait(child)
      rescue Errno::ESRCH, Errno::ECHILD
      end
    end
  end
  abort "#{profile}: input image changed" unless Digest::SHA256.file(source).hexdigest == before
  puts "#{profile}: booted, BIOS drive verified, input image unchanged"
end

Dir.chdir(output) do
  fixture = File.join(__dir__, 'boot.c')
  {'mbr' => 'BOOT_MBR', 'floppy' => 'BOOT_FLOPPY', 'hdd' => 'BOOT_HDD'}.each do |name, define|
    File.write("#{name}.c", "#define #{define}\n#include #{fixture.dump}\n")
  end

  graph = <<~NINJA
    tool = #{ninja_tool}
    rule format
      command = mkfs.fat -F $fat -h $hidden -C $out $kilobytes
    rule mbr
      command = $tool mbr --layout $layout $source -o $sector
    rule vbr
      command = $tool fat-vbr --layout $layout --from $volume $source -o $sector
  NINJA
  sectors = []
  profiles.each do |profile|
    name = profile.fetch(:name)
    partition = profile[:partition_type]
    hidden = partition ? 1 : 0
    File.write("#{name}.json", JSON.generate(format: name) + "\n")
    source = partition ? 'hdd.c' : 'floppy.c'
    graph << <<~NINJA
      build #{name}.base: format
        fat = #{profile.fetch(:fat)}
        hidden = #{hidden}
        kilobytes = #{profile.fetch(:kilobytes)}
      build #{name}.vbr: vbr #{name}.base #{name}.json #{source}
        layout = #{name}.json
        volume = #{name}.base
        source = #{source}
        sector = #{name}.vbr
    NINJA
    sectors << "#{name}.vbr"
    next unless partition

    layout = {
      format: 'mbr', disk_signature: 0x12345678,
      partitions: [{bootable: true, type: partition, first_lba: 1,
                    sector_count: profile.fetch(:kilobytes) * 2}]
    }
    File.write("#{name}-mbr.json", JSON.generate(layout) + "\n")
    graph << <<~NINJA
      build #{name}.mbr: mbr #{name}-mbr.json mbr.c
        layout = #{name}-mbr.json
        source = mbr.c
        sector = #{name}.mbr
    NINJA
    sectors << "#{name}.mbr"
  end
  File.write('build.ninja', graph + "default #{sectors.join(' ')}\n")
  volumes = profiles.map { |profile| "#{profile.fetch(:name)}.base" }
  run!('ninja', *volumes)
  volume_hashes = volumes.to_h { |volume| [volume, Digest::SHA256.file(volume).hexdigest] }
  run!('ninja')
  volume_hashes.each do |volume, hash|
    abort "#{volume}: sector generation changed the input volume" unless Digest::SHA256.file(volume).hexdigest == hash
  end

  profiles.each do |profile|
    name = profile.fetch(:name)
    prefix = profile.fetch(:header_bytes)
    vbr = read_sector("#{name}.vbr")
    original = read_sector("#{name}.base", standalone: false)
    abort "#{name}: entry jump is wrong" unless vbr.byteslice(0, 3).unpack('C*') == [0xeb, prefix - 2, 0x90]
    abort "#{name}: imported metadata changed" unless vbr.byteslice(3, prefix - 3) == original.byteslice(3, prefix - 3)
    File.open("#{name}.img", "wb") { |image| copy_sparse("#{name}.base", image) }
    File.open("#{name}.img", 'r+b') do |image|
      image.write(vbr)
      if profile.fetch(:fat) == 32
        backup = original.byteslice(50, 2).unpack1('v')
        reserved = original.byteslice(14, 2).unpack1('v')
        abort "invalid FAT32 backup location" unless (1...reserved).cover?(backup)
        image.seek(backup * 512)
        image.write(vbr)
      end
    end
    run!('fsck.fat', '-n', "#{name}.img")
    unless profile[:partition_type]
      run_guest(name, "if=floppy,format=raw,readonly=on,file=#{name}.img", "#{name}.img")
      next
    end

    mbr = read_sector("#{name}.mbr")
    abort "#{name}: MBR disk identity is wrong" unless mbr.byteslice(440, 6).unpack('Vv') == [0x12345678, 0]
    entry = mbr.byteslice(446, 16).unpack('C8V2').values_at(0, 4, 8, 9)
    abort "#{name}: partition record is wrong" unless entry == [0x80, profile.fetch(:partition_type), 1, profile.fetch(:kilobytes) * 2]
    abort "#{name}: unused partition records are nonzero" unless mbr.byteslice(462, 48) == "\0" * 48
    File.open("#{name}.disk", 'wb') do |disk|
      disk.write(mbr)
      copy_sparse("#{name}.img", disk)
    end
    run!('qemu-img', 'create', '-f', 'qcow2', '-F', 'raw', '-b', File.expand_path("#{name}.disk"), "#{name}.qcow2")
    run_guest(name, "if=ide,format=qcow2,file=#{name}.qcow2", "#{name}.disk")
  end
end
