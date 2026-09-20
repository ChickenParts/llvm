require 'digest'

module HandoffEvidence
  CHECKS = %w[consumer-link consumer-run asan-link asan-run ubsan-link ubsan-run
              sso-link sso-run ubsan-standalone-link ubsan-standalone-run
              fuzzer-link fuzzer-run].freeze

  # These two publication files are created after verification.
  def self.payload(install)
    files, links = {}, {}
    Dir.glob(File.join(install, '**/*'), File::FNM_DOTMATCH).sort.each do |path|
      relative = path.delete_prefix(install + '/')
      next if %w[MANIFEST.json BUILD-CMAKE-CACHE.txt].include?(relative)
      if File.symlink?(path)
        links[relative] = File.readlink(path)
      elsif File.file?(path)
        files[relative] = Digest::SHA256.file(path).hexdigest
      end
    end
    { 'sha256' => files, 'symlinks' => links }
  end
end
