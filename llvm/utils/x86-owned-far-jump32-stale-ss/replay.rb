require 'fileutils'

compiler_root, output_root = ARGV
abort 'usage: replay.rb COMPILER_ROOT OUTPUT_ROOT' unless output_root

compiler_root = File.expand_path(compiler_root)
output_root = File.expand_path(output_root)
FileUtils.mkdir_p(File.join(output_root, 'ninja'))

source_root = File.expand_path(__dir__)
template_path = File.join(source_root, 'build.ninja')
build_path = File.join(output_root, 'replay.ninja')
template = File.read(template_path)
template.sub!(/^compiler_root = .*$/, "compiler_root = #{compiler_root}")
template.sub!(/^output_root = .*$/, "output_root = #{output_root}")
resource_headers = File.join(compiler_root, 'lib/clang/24/include')
unless File.file?(File.join(resource_headers, 'x86interruptintrin.h'))
  resource_headers = File.expand_path('../../../clang/lib/Headers', source_root)
end
template.sub!(/^resource_headers = .*$/, "resource_headers = #{resource_headers}")
File.write(build_path, template)

exec 'ninja', '-C', source_root, '-f', build_path, 'witness'
