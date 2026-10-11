require 'json'
require 'open3'
require 'shellwords'
root=File.expand_path('..',__dir__)
build=File.join(root,'build','awk')
def run(*args)
  puts args.join(' ')
  system(*args) or abort "Failed: #{args.first}"
end
run('cmake','-S',__dir__,'-B',build,'-G','Ninja')
run('ninja','-C',build,'-j2','nextstep-test-original-awk-adapter','nextstep-original-awk-host-stage')
commands=JSON.parse(File.read(File.join(build,'compile_commands.json')))
expected=%w[b.c lib.c main.c parse.c freeze.c run.c token.c tran.c awk.lx.c proctab.c y.tab.c]
abort 'Historical 11 source units changed' unless commands.map{|c|File.basename(c.fetch('file'))}.sort==expected.sort
commands.each do |c|
  args=c.fetch('command').split
  abort 'Debug/O1 profile changed' unless args.include?('-g')&&args.include?('-O1')&&!args.include?('-g0')
end
if ARGV.include?('--declarations')
  selected=commands.select{|c|%w[parse.c run.c tran.c].include?(File.basename(c.fetch('file')))}
  abort 'Missing declaration units' unless selected.size==3
  objects=selected.map{|c|a=Shellwords.split(c.fetch('command'));a.fetch(a.index('-o')+1)}
  run('ninja','-C',build,'-j2','-k','0',*objects)
else
  run('ninja','-C',build,'-j2','-k','0','nextstep-original-awk-object-check')
end
puts 'NEXT82-AWK-11-OBJECTS-PASS'
