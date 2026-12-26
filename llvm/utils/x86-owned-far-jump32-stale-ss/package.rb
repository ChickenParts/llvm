boot_path, payload_path, image_path = ARGV
abort 'usage: package.rb BOOT.BIN PAYLOAD.BIN GUEST.IMG' unless image_path

boot = File.binread(boot_path)
payload = File.binread(payload_path)
abort 'boot sector must be exactly 512 bytes' unless boot.bytesize == 512
abort 'payload exceeds the BIOS 16-sector read' if payload.bytesize > 16 * 512

image = boot + payload.ljust(16 * 512, "\0")
image = image.ljust(1_474_560, "\0")
File.binwrite(image_path, image)
