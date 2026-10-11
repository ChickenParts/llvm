#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'open3'
require 'optparse'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.on('--cmake PATH') { |value| options[:cmake] = value }
  parser.on('--ninja PATH') { |value| options[:ninja] = value }
  parser.on('--helper PATH') { |value| options[:helper] = value }
  parser.on('--work-root PATH') { |value| options[:work_root] = value }
end.parse!
abort 'usage: test-libc-static-optional-input.rb --cmake PATH --ninja PATH --helper PATH --work-root DIR' unless
  options.values_at(:cmake, :ninja, :helper, :work_root).all?

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  abort "command failed (#{status.exitstatus}): #{command.join(' ')}\n#{stdout}#{stderr}" unless
    status.success?
  stdout
end

Dir.mktmpdir('next-libc-optional-input-', options.fetch(:work_root)) do |directory|
  source_root = File.join(directory, 'source')
  libc_root = File.join(source_root, 'libc')
  save_root = File.join(source_root, 'save')
  build_root = File.join(directory, 'build')
  FileUtils.mkdir_p([libc_root, save_root])
  helper = File.expand_path(options.fetch(:helper))
  cmake_lists = <<~CMAKE
    cmake_minimum_required(VERSION 3.20)
    project(next_libc_optional_input_probe NONE)
    include([==[#{helper}]==])
    next_libc_static_optional_libcsave([==[#{libc_root}]==] optional_libcsave)
    set(receipt "${CMAKE_BINARY_DIR}/optional-input-receipt.txt")
    set(writer "${CMAKE_BINARY_DIR}/write-receipt.cmake")
    set(input_path [==[#{File.join(save_root, 'gnusoftfloat.o')}]==])
    set(writer_template "${CMAKE_BINARY_DIR}/write-receipt.cmake.in")
    file(WRITE "${writer_template}" [==[
      if(EXISTS "@INPUT_PATH@")
        file(SHA256 "@INPUT_PATH@" input_sha256)
        file(WRITE "@RECEIPT_PATH@" "present:${input_sha256}")
      else()
        file(WRITE "@RECEIPT_PATH@" "absent")
      endif()
    ]==])
    set(INPUT_PATH "${input_path}")
    set(RECEIPT_PATH "${receipt}")
    configure_file("${writer_template}" "${writer}" @ONLY)
    add_custom_command(OUTPUT "${receipt}"
      COMMAND "${CMAKE_COMMAND}" -P "${writer}"
      DEPENDS "${CMAKE_CURRENT_LIST_FILE}" [==[#{helper}]==] ${optional_libcsave}
      VERBATIM)
    add_custom_target(optional-input-probe ALL DEPENDS "${receipt}")
  CMAKE
  File.write(File.join(source_root, 'CMakeLists.txt'), cmake_lists)

  run!(options.fetch(:cmake), '-S', source_root, '-B', build_root, '-G', 'Ninja')
  receipt = File.join(build_root, 'optional-input-receipt.txt')
  run!(options.fetch(:ninja), '-C', build_root, 'optional-input-probe')
  abort 'absent optional input was not recorded' unless File.read(receipt) == 'absent'

  input = File.join(save_root, 'gnusoftfloat.o')
  File.binwrite(input, 'synthetic optional member, first version')
  first_time = Time.now + 4
  File.utime(first_time, first_time, input)
  run!(options.fetch(:ninja), '-C', build_root, 'optional-input-probe')
  first_hash = Digest::SHA256.file(input).hexdigest
  first_receipt = File.read(receipt)
  abort "new optional input did not regenerate and rebuild the output (#{first_receipt.inspect})" unless
    first_receipt == "present:#{first_hash}"

  File.binwrite(input, 'synthetic optional member, changed version')
  second_time = Time.now + 8
  File.utime(second_time, second_time, input)
  run!(options.fetch(:ninja), '-C', build_root, 'optional-input-probe')
  second_hash = Digest::SHA256.file(input).hexdigest
  second_receipt = File.read(receipt)
  abort "changed optional input did not rebuild the output (#{second_receipt.inspect})" unless
    second_receipt == "present:#{second_hash}" && second_hash != first_hash
end

puts 'optional libc save input freshness test passed: absent, present, changed'
