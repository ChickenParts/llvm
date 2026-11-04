b = "\0".b * 0x220
def w(b, o, v); b[o, 2] = [v].pack('v'); end
w(b, 0, 0x5a4d); b[0x3c, 4] = [0x40].pack('V')
n = 0x40; w(b, n, 0x454e)
w(b, n+0x0c, 0x8302); w(b, n+0x0e, 1); w(b, n+0x10, 32); w(b, n+0x12, 64)
w(b, n+0x18, 0xfffe); w(b, n+0x1a, 1); w(b, n+0x1c, 1); w(b, n+0x1e, 1)
w(b, n+0x22, 0x40); w(b, n+0x28, 0x48); w(b, n+0x2a, 0x4a); w(b, n+0x32, 4); w(b, n+0x3e, 0x30a)
w(b, 0x80, 0x20); w(b, 0x82, 16); w(b, 0x84, 0x100); w(b, 0x86, 16)
w(b, 0x88, 0); b[0x8a, 5] = "\x04USER"; b[0x8f, 11] = "\x0aMessageBox"
w(b, 0x200, 0xffff); w(b, 0x210, 2); b[0x212, 8] = [3, 1, 0, 1, 42].pack('CCvvv'); b[0x21a, 8] = [5, 6, 4, 1, 5].pack('CCvvv')
case ARGV[0]
when 'bad-module' then w(b, 0x216, 2)
when 'bad-name' then w(b, 0x220, 0xffff)
when 'zero-tail' then w(b, 0x82, 6); w(b, 0x86, 8); w(b, 0x204, 0xffff); w(b, 0x206, 1); b[0x208, 8] = [3, 1, 4, 1, 42].pack('CCvvv')
when 'movable' then w(b, n+4, 0x60); w(b, n+6, 9); b[0xa0, 9] = [1, 255, 0, 0xcd, 0x3f, 1, 0, 0, 0].pack('C*'); b.setbyte(0x213, 0); w(b, 0x216, 0xff); w(b, 0x218, 1)
when 'bad-movable' then b.setbyte(0x213, 0); w(b, 0x216, 0xff); w(b, 0x218, 1)
when 'bad-source' then w(b, 0x214, 15)
when 'bad-segment' then b.setbyte(0x213, 0); w(b, 0x216, 2)
when 'bad-chain' then w(b, 0x200, 0)
when 'bad-shift' then w(b, n+0x32, 32)
when 'bad-module-name' then w(b, 0x88, 0xffff)
when 'bad-name-length' then w(b, 0x220, 0x175); b.setbyte(0x1ff, 255)
when 'full-segment' then b = b.ljust(0x10200, "when 'bss'"); w(b, 0x82, 0); w(b, 0x84, 0)
when 'bss' then w(b, 0x80, 0); w(b, 0x84, 1)
when 'truncated' then b = b[0...0x21d]
end
STDOUT.binmode; STDOUT.write(b)
