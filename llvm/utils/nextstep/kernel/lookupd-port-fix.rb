#!/usr/bin/env ruby
require 'digest'
require 'fileutils'
require 'json'

source, output = ARGV
abort 'usage: lookupd-port-fix.rb ORIGINAL_SYSCALL_SW OUTPUT' unless output && ARGV.size == 2
source = File.realpath(source)
output = File.expand_path(output)
receipt_output = output + '.receipt.json'
[output, receipt_output].each do |destination|
  abort 'output must not be a symlink' if File.symlink?(destination)
  abort 'output must not replace the archive' if destination == source ||
    (File.exist?(destination) && File.identical?(destination, source))
end
abort 'output and receipt must be distinct' if File.exist?(output) &&
  File.exist?(receipt_output) && File.identical?(output, receipt_output)

original = File.binread(source)
original_digest = Digest::SHA256.hexdigest(original)
abort 'unexpected original syscall_sw.c' unless original_digest ==
  'd9057acb481a661aafc54e0a74848b53a6de2acd1ff5ca8c9343f1a0babf8e2e'

include_anchor = "#import <vm/vnode_pager.h>\n"
extra_includes = <<~'C'
  #import <kern/task.h>
  #import <kern/thread.h>
  #import <kern/kern_port.h>
  #import <kern/ipc_copyin.h>
  #import <kern/ipc_copyout.h>
C
table_anchor = "mach_trap_t\tmach_trap_table[] = {\n"
implementation = <<'C'
kern_port_t lookupd_port = KERN_PORT_NULL;

port_name_t
_lookupd_port(name)
	port_name_t name;
{
	register task_t self = current_task();
	register kern_port_t port;
	port_name_t result;

	if (name != PORT_NULL) {
		if (!suser())
			return PORT_NULL;
		if (!object_copyin(self, name, MSG_TYPE_PORT, FALSE,
		    (kern_obj_t *)&port))
			return PORT_NULL;
		if (lookupd_port != KERN_PORT_NULL)
			port_release(lookupd_port);
		lookupd_port = port;
		return name;
	}

	port = lookupd_port;
	if (port != KERN_PORT_NULL)
		port_reference(port);
	if (port == KERN_PORT_NULL)
		return PORT_NULL;
	if (self->kernel_ipc_space)
		return (port_name_t)port;
	object_copyout(self, &port->port_obj, MSG_TYPE_PORT, &result);
	return result;
}

C
old_entry = "\tFN(kern_invalid, 0),\t\t\t/* 35 */"
new_entry = "\tFN(_lookupd_port, 1),\t\t\t/* 35 */"

abort 'expected one vnode-pager include anchor' unless original.scan(include_anchor).one?
abort 'expected one Mach trap table anchor' unless original.scan(table_anchor).one?
abort 'expected one invalid trap-35 entry' unless original.scan(old_entry).one?

corrected = original.sub(include_anchor, include_anchor + extra_includes)
corrected = corrected.sub(table_anchor, implementation + table_anchor)
corrected = corrected.sub(old_entry, new_entry)

FileUtils.mkdir_p(File.dirname(output))
File.binwrite(output, corrected)
File.write(receipt_output, JSON.pretty_generate({
  issue: 'https://github.com/ChickenParts/llvm/issues/275',
  authorization: 'Bryce approved the trap-35 overlay design on 2026-10-30',
  change: 'Restore the NeXTSTEP 3.1 lookupd-port provider and one-argument Mach trap 35 entry',
  original: {path: source, sha256: original_digest},
  corrected: {path: output, sha256: Digest::SHA256.hexdigest(corrected)}
}) + "\n")
