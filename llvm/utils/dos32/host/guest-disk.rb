# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

module DOS32GuestDisk
  HEADS = 16
  SECTORS_PER_TRACK = 63

  def self.format(path, cylinders, sectors_per_cluster: 8)
    total = cylinders * HEADS * SECTORS_PER_TRACK
    start = SECTORS_PER_TRACK
    sectors = total - start
    last_cylinder = cylinders - 1
    end_chs = [HEADS - 1, ((last_cylinder >> 2) & 0xc0) | SECTORS_PER_TRACK, last_cylinder & 0xff]
    mbr = "\0".b * 512
    mbr[446, 16] = [0, 1, 1, 0, 0x06, *end_chs, start, sectors].pack('C8V2')
    mbr[510, 2] = "\x55\xaa".b
    File.open(path, 'wb') do |image|
      image.write(mbr)
      image.truncate(total * 512)
    end
    unless system('mkfs.fat', '-F', '16', '-s', sectors_per_cluster.to_s,
                  '-h', start.to_s, '-g',
                  "#{HEADS}/#{SECTORS_PER_TRACK}", '-D', '0x80', '-n', 'LLVMHOST',
                  '--invariant', "--offset=#{start}", path, (sectors / 2).to_s)
      abort "Formatting the DOS guest disk failed: #{path}"
    end
    "#{path}@@#{start * 512}"
  end

  def self.qemu_args(path, cylinders)
    ['--extra-qemu=-drive', "--extra-qemu=if=none,id=hostfat,format=raw,file=#{path.gsub(',', ',,')}",
     '--extra-qemu=-device',
     "--extra-qemu=ide-hd,drive=hostfat,bus=ide.0,unit=0,cyls=#{cylinders},heads=#{HEADS},secs=#{SECTORS_PER_TRACK},bios-chs-trans=none"]
  end
end
