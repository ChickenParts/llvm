# Run the static multi-GOT fixture on QEMU's M68k virt machine.
# Usage: ruby m68k-multigot-qemu.rb kernel.elf /path/to/unique-qmp.sock
require 'json'
require 'socket'

kernel, socket_path = ARGV
abort 'expected kernel and QMP socket path' unless kernel && socket_path
abort 'QMP socket path already exists' if File.exist?(socket_path)
pid = Process.spawn('qemu-system-m68k', '-M', 'virt', '-cpu', 'm68040',
                    '-m', '16M', '-display', 'none', '-serial', 'none',
                    '-monitor', 'none', '-qmp', "unix:#{socket_path},server=on,wait=off",
                    '-kernel', kernel, '-S', out: File::NULL)
socket = nil
begin
  until File.socket?(socket_path)
    abort 'QEMU exited before opening QMP' if Process.waitpid(pid, Process::WNOHANG)
    sleep 0.01
  end
  socket = UNIXSocket.new(socket_path)
  JSON.parse(socket.gets)
  command = lambda do |name, arguments = {}|
    socket.puts(JSON.generate('execute' => name, 'arguments' => arguments))
    loop do
      response = JSON.parse(socket.gets)
      raise response['error'].inspect if response['error']
      break response['return'] if response.key?('return')
    end
  end
  command.call('qmp_capabilities')
  command.call('cont')
  result = nil
  loop do
    result = command.call('human-monitor-command', 'command-line' => 'xp /2wx 0x700000')
    words = result.scan(/0x[0-9a-fA-F]+/).map { |word| word.to_i(16) }
    break if words.size == 2 && words[1] != 0
    sleep 0.01
  end
  command.call('stop')
  puts result
  abort 'unexpected GOT-loaded values' unless result.include?('0x11223344') && result.include?('0x55667788')
ensure
  if socket
    begin
      socket.puts(JSON.generate('execute' => 'quit'))
    rescue IOError, Errno::EPIPE
    end
    socket.close
  end
  begin
    Process.wait(pid)
  rescue Errno::ECHILD
  end
  File.unlink(socket_path) if File.socket?(socket_path)
end
