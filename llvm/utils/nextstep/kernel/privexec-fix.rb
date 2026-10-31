#!/usr/bin/env ruby
require 'digest'
require 'fileutils'
require 'json'
root, output, mode = ARGV
abort 'usage: privexec-fix.rb ORIGINAL_ROOT OUTPUT_DIR [--verify]' unless ARGV.size.between?(2, 3) && (mode.nil? || mode == '--verify')
root = File.realpath(root)
output = File.expand_path(output)
abort 'output overlaps original source' if output == root || output.start_with?(root + '/') || root.start_with?(output + '/')
expected = {
  'sys/proc.h' => '0c9b33dc8dcb8eddfe207e189d7e4e28b0752de6a2e4d9dd07c0483996d81077',
  'bsd/init_main.c' => '52a551894f436dc8c154c43e52229ba5bfc7933c5f68d816126e01ea1c510577',
  'bsd/kern_fork.c' => 'acf3bbcf59c920cf3388670e6796eeab64a263cabb9be413bd445ae58519ee6d',
  'bsd/kern_prot.c' => 'ed338f906ebfdaf9ce9782754c1642f1e63df7d70769fe18ac3588f3ced9ce30',
  'bsd/init_sysent.c' => '8dd52764618e7f3ed95338230a2cb9cfafdefb27a96fd9fa3b0723159d9736db',
  'kern/ipc_tt.c' => 'ddd663ec2897f89def38a78aca49adccaae1318268104ee66ecde495d997a478',
  'vm/vm_unix.c' => 'ea3e3132514b7ae5395d3654a12c964c070bf2f8e12e2cf0251ea7e5921a5baf'
}
contents = expected.to_h do |path, digest|
  data = File.binread(File.join(root, path))
  abort "unexpected original #{path}" unless Digest::SHA256.hexdigest(data) == digest
  [path, data]
end
def replace!(data, from, to)
  abort "missing or ambiguous anchor #{from.inspect}" unless data.scan(from).one?
  data.sub!(from, to)
end
replace!(contents['sys/proc.h'], "\tchar\tpad;\t\t/* keep fields aligned */", "\tunsigned char p_execflags; /* retained 3.1 process flags; same layout */\n#define P_PRIVEXEC 0x80")
replace!(contents['bsd/init_main.c'], "\tp = kernel_proc;\n", "\tp = kernel_proc;\n\tp->p_execflags &= ~P_PRIVEXEC;\n")
replace!(contents['bsd/kern_fork.c'], "\trpp->p_stat = SIDL;\n", "\trpp->p_execflags &= ~P_PRIVEXEC;\n\trpp->p_stat = SIDL;\n")
provider = <<~'C'
  setprivexec()
  {
      struct a { int enabled; } *uap = (struct a *)u.u_ap;
      struct proc *p = u.u_procp;

      u.u_r.r_val1 = (p->p_execflags & P_PRIVEXEC) ? -1 : 0;
      if (uap->enabled)
          p->p_execflags |= P_PRIVEXEC;
      else
          p->p_execflags &= ~P_PRIVEXEC;
  }

C
replace!(contents['bsd/kern_prot.c'], "void crfree();\n", "void crfree();\n" + provider)
replace!(contents['bsd/kern_prot.c'], "suser()\n{\n\tif (u.u_uid == 0) {", "suser()\n{\n\tif (u.u_procp == (struct proc *)0)\n\t\treturn (0);\n\tif (u.u_uid == 0) {")
replace!(contents['bsd/init_sysent.c'], "int\tnosys();", "int\tnosys();\nint\tsetprivexec();")
replace!(contents['bsd/init_sysent.c'], "\tsyss(machparam,2),\t\t/* 151 = machparam */\n\tsyss(nosys,0),\t\t\t/* 152 */", "\tsyss(machparam,2),\t\t/* 151 = machparam */\n\tsysp(setprivexec,1),\t\t/* 152 = setprivexec */")
replace!(contents['kern/ipc_tt.c'], "#import <sys/user.h>\t\t/* for port_secure, uggh */", "#import <sys/user.h>\t\t/* for port_secure, uggh */\n#import <sys/proc.h>")
replace!(contents['kern/ipc_tt.c'], "((sender->proc != 0) &&\n\t\t     (sender->u_address->uu_cred->cr_uid == 0))", "((sender->proc != 0) &&\n\t\t     (sender->proc->p_execflags & P_PRIVEXEC) &&\n\t\t     (sender->u_address->uu_cred->cr_uid == 0))")
replace!(contents['kern/ipc_tt.c'], "else if ((task->proc != 0) && (task->u_address->uu_cred->cr_uid == 0))", "else if ((task->proc != 0) &&\n\t (task->proc->p_execflags & P_PRIVEXEC) &&\n\t (task->u_address->uu_cred->cr_uid == 0))")
replace!(contents['vm/vm_unix.c'], "\t\t\t*t = p->task;\n\t\t\tunix_release();", "\t\t\t*t = p->task;\n\t\t\tif (suser() && current_task()->proc != (struct proc *)0)\n\t\t\t\tcurrent_task()->proc->p_execflags |= P_PRIVEXEC;\n\t\t\tunix_release();")
# Refuse symlinks and hard links before writing any generated output.
paths = contents.keys + ['receipt.json']
paths.each do |path|
  dest = File.join(output,path)
  current = dest
  while current != '/' && current != '.'
    abort "symlink in output path #{current}" if File.symlink?(current)
    current = File.dirname(current)
  end
  abort "existing output has multiple links #{dest}" if File.exist?(dest) && File.stat(dest).nlink != 1
end
if mode == '--verify'
  receipt = JSON.parse(File.read(File.join(output, 'receipt.json')))
  abort 'wrong overlay issue' unless receipt.fetch('issue') == 'https://github.com/ChickenParts/llvm/issues/278'
  abort 'wrong overlay file set' unless receipt.fetch('files').keys.sort == contents.keys.sort
  contents.each do |path, data|
    actual = File.binread(File.join(output, path))
    record = receipt.fetch('files').fetch(path)
    abort "changed generated #{path}" unless actual == data &&
      record.fetch('original_sha256') == expected.fetch(path) &&
      record.fetch('corrected_sha256') == Digest::SHA256.hexdigest(data)
  end
  puts 'privexec overlay verified'
  exit
end
records = {}
contents.each do |path, data|
  dest = File.join(output,path); FileUtils.mkdir_p(File.dirname(dest)); File.binwrite(dest,data)
  records[path] = {original_sha256: expected.fetch(path), corrected_sha256: Digest::SHA256.hexdigest(data)}
end
File.write(File.join(output,'receipt.json'), JSON.pretty_generate({issue:'https://github.com/ChickenParts/llvm/issues/278', files:records})+"\n")
