#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Check MZ allocation headers across the IA-16 memory-model matrix.
require 'fileutils'
require 'open3'
require 'shellwords'
require_relative 'check_mz'

abort 'usage: test_maxalloc_models.rb CLANG LLD OUTPUT-DIRECTORY' unless ARGV.size == 3
clang, linker, output = ARGV.map { |path| File.expand_path(path) }
abort 'output must be under /mnt/build/llvm/' unless output.start_with?('/mnt/build/llvm/')
abort "missing Clang: #{clang}" unless File.file?(clang)
abort "missing LLD: #{linker}" unless File.file?(linker)

FileUtils.mkdir_p(output)
source = File.join(output, 'minimal.c')
File.write(source, "int main(void) { return 0; }\n")
models = %w[tiny small medium compact large]
image_fields = %i[signature file_bytes header_bytes load_bytes load_paragraphs
                  minalloc ss sp ip cs]

def link_image(clang, linker, source, output, model, name, options = [], expected: 0)
  image = File.join(output, "#{name}.exe")
  command = [clang, '--target=ia16-none-elf', '-fuse-ld=lld',
             "-B#{File.dirname(linker)}", '-march=8086', "-mmemory-model=#{model}",
             '-ffreestanding', '-fno-stack-protector', '-nostdlib',
             '-Wl,-m,elf_ia16', '-Wl,--oformat=mz', '-Wl,-e,main']
  options.each { |option| command << "-Wl,#{option}" }
  command.concat([source, '-o', image])
  stdout, stderr, status = Open3.capture3(*command)
  File.write(File.join(output, "#{name}.log"),
             "$ #{Shellwords.join(command)}\n#{stdout}#{stderr}\nexit #{status.exitstatus.inspect}\n")
  if expected.zero?
    abort "#{name}: link failed; see #{name}.log" unless status.success?
  else
    abort "#{name}: expected a linker error; see #{name}.log" if status.success?
    return nil
  end
  image
end

def read_header(image)
  [MZRuntime::Header.parse(image), MZRuntime::Header.segment_relocations(image)]
end

models.each do |model|
  default_image = link_image(clang, linker, source, output, model, "#{model}-default")
  minimum_image = link_image(clang, linker, source, output, model, "#{model}-minimum",
                             ['--mz-maxalloc=minimum'])
  default_header, default_relocations = read_header(default_image)
  minimum_header, minimum_relocations = read_header(minimum_image)
  abort "#{model}: default maxalloc changed from 65535" unless default_header[:maxalloc] == 0xffff
  abort "#{model}: minimum maxalloc does not equal minalloc" unless
    minimum_header[:maxalloc] == minimum_header[:minalloc]
  abort "#{model}: minimum mode changed MZ layout fields" unless
    image_fields.all? { |field| minimum_header[field] == default_header[field] }
  abort "#{model}: minimum mode changed MZ relocations" unless
    minimum_relocations == default_relocations
  puts "#{model}: default maxalloc=#{default_header[:maxalloc]}, minimum=#{minimum_header[:minalloc]}"

  zero_stack_image = link_image(clang, linker, source, output, model,
                               "#{model}-zero-stack-default",
                               ['--defsym=__stack_size=0'])
  zero_image = link_image(clang, linker, source, output, model,
                          "#{model}-zero-stack-maxalloc",
                          ['--defsym=__stack_size=0', '--mz-maxalloc=0'])
  zero_default_header, zero_default_relocations = read_header(zero_stack_image)
  zero_header, zero_relocations = read_header(zero_image)
  abort "#{model}: zero-stack fixture unexpectedly needs extra paragraphs" unless
    zero_default_header[:minalloc].zero?
  abort "#{model}: explicit zero maxalloc was not retained" unless zero_header[:maxalloc].zero?
  abort "#{model}: explicit zero maxalloc changed other header fields" unless
    image_fields.all? { |field| zero_header[field] == zero_default_header[field] }
  abort "#{model}: explicit zero maxalloc changed MZ relocations" unless
    zero_relocations == zero_default_relocations

  below = default_header[:minalloc] - 1
  abort "#{model}: test fixture must require at least one paragraph" if below.negative?
  link_image(clang, linker, source, output, model, "#{model}-below-minimum",
             ["--mz-maxalloc=#{below}"], expected: 1)
  below_log = File.read(File.join(output, "#{model}-below-minimum.log"))
  abort "#{model}: below-minimum diagnostic is missing" unless
    below_log.include?('below the required minimum')
end

medium_min = read_header(File.join(output, 'medium-default.exe')).first[:minalloc]
exact_image = link_image(clang, linker, source, output, 'medium', 'medium-exact',
                         ["--mz-maxalloc=#{medium_min}"])
larger_image = link_image(clang, linker, source, output, 'medium', 'medium-larger',
                          ["--mz-maxalloc=#{medium_min + 1}"])
maximum_image = link_image(clang, linker, source, output, 'medium', 'medium-maximum',
                           ['--mz-maxalloc=65535'])
abort 'medium: exact numeric maxalloc was not retained' unless
  read_header(exact_image).first[:maxalloc] == medium_min
abort 'medium: larger numeric maxalloc was not retained' unless
  read_header(larger_image).first[:maxalloc] == medium_min + 1
abort 'medium: maximum numeric maxalloc was not retained' unless
  read_header(maximum_image).first[:maxalloc] == 0xffff

puts 'All five IA-16 MZ maximum-allocation model checks passed.'
