#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"

module NextstepWindowServerSourceAdapters
  def self.apply(relative_path, original, specifications)
    specification = specifications[relative_path]
    return [original, nil] unless specification

    input_sha256 = Digest::SHA256.hexdigest(original)
    expected_sha256 = specification.fetch("input_sha256")
    unless input_sha256 == expected_sha256
      raise ArgumentError,
            "source hash mismatch for #{relative_path}: expected #{expected_sha256}, got #{input_sha256}"
    end

    adapted = original.dup
    specification.fetch("replacements").each do |replacement|
      before = replacement.fetch("before")
      after = replacement.fetch("after")
      first = adapted.index(before)
      unless first && adapted.index(before, first + before.bytesize).nil?
        raise ArgumentError,
              "replacement must match exactly once for #{relative_path}: #{before.inspect}"
      end

      adapted = adapted.byteslice(0, first) + after +
                adapted.byteslice(first + before.bytesize..)
    end

    [adapted, {
      "id" => specification.fetch("id"),
      "source" => relative_path,
      "input_sha256" => input_sha256,
      "output_sha256" => Digest::SHA256.hexdigest(adapted),
      "replacement_count" => specification.fetch("replacements").size
    }]
  end
end
