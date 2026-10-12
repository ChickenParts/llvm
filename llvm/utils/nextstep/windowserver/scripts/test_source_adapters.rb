#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require_relative "source_adapters"

def assert(condition, message)
  abort message unless condition
end

def assert_rejected(message)
  yield
  abort "#{message}: input was accepted"
rescue ArgumentError => error
  abort "#{message}: rejected for the wrong reason: #{error.message}" unless
    error.message.include?(message)
end

original = "before\nlegacy_assignment = value;\nafter\n"
spec = {
  "id" => "fixture-lvalue-repair",
  "input_sha256" => Digest::SHA256.hexdigest(original),
  "replacements" => [
    { "before" => "legacy_assignment = value;\n",
      "after" => "modern_assignment = value;\n" }
  ]
}

adapted, receipt = NextstepWindowServerSourceAdapters.apply(
  "fixture/source.c", original, "fixture/source.c" => spec)
assert(adapted == "before\nmodern_assignment = value;\nafter\n",
       "guarded source replacement did not produce the expected output")
assert(receipt.fetch("id") == "fixture-lvalue-repair",
       "source adapter receipt omitted its identifier")
assert(receipt.fetch("input_sha256") == spec.fetch("input_sha256"),
       "source adapter receipt omitted its input hash")

unchanged, no_receipt = NextstepWindowServerSourceAdapters.apply(
  "fixture/other.c", original, "fixture/source.c" => spec)
assert(unchanged == original && no_receipt.nil?,
       "unlisted source was unexpectedly adapted")

assert_rejected("source hash mismatch") do
  NextstepWindowServerSourceAdapters.apply(
    "fixture/source.c", original + "changed\n", "fixture/source.c" => spec)
end

duplicate = spec.merge("replacements" => [
  { "before" => "\n", "after" => "changed\n" }
])
assert_rejected("replacement must match exactly once") do
  NextstepWindowServerSourceAdapters.apply(
    "fixture/source.c", original, "fixture/source.c" => duplicate)
end

puts "source adapter tests pass: exact hash, one replacement, and unlisted passthrough"
