# frozen_string_literal: true

# Rewrites FOLD_GROUPS in app/models/regular_expression/case_fold_table.rb from
# the case folding of the running Ruby. Run it after a Ruby upgrade that brings a
# new Unicode version:
#
#   ruby script/generate_case_fold_table.rb
module CaseFoldTableGenerator
  TABLE_PATH = File.expand_path("../app/models/regular_expression/case_fold_table.rb", __dir__)
  BMP = 0x0000..0xFFFF
  SURROGATES = 0xD800..0xDFFF

  # { fold_key => chars with that full case fold }, for keys shared by 2+ chars.
  def self.groups
    chars = BMP.reject { |codepoint| SURROGATES.cover?(codepoint) }.map { |codepoint| codepoint.chr(Encoding::UTF_8) }

    chars.group_by { |char| char.downcase(:fold) }.select { |_, variants| variants.size > 1 }.sort.to_h
  end

  def self.write(path = TABLE_PATH)
    entries = groups.map do |key, variants|
      "      #{key.inspect} => [#{variants.map(&:inspect).join(", ")}].freeze"
    end

    source = File.read(path, encoding: Encoding::UTF_8)
    updated = source.sub(/(    FOLD_GROUPS = \{\n).*?(\n    \}\.freeze\n)/m) { "#{$1}#{entries.join(",\n")}#{$2}" }
    File.write(path, updated)
  end
end

CaseFoldTableGenerator.write if $PROGRAM_NAME == __FILE__
