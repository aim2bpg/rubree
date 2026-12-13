class RegularExpression
  class Substitution
    include ActiveModel::Model

    attr_accessor :regular_expression, :test_string, :substitution_string
    attr_reader :substitution_result, :error_message

    # Private-use planes, searched for characters that neither input contains.
    MARKER_CANDIDATES = (0xF0000..0xFFFFD)

    validates :regular_expression, presence: true
    validates :test_string, presence: true
    validates :substitution_string, presence: true
    validate :validate_capture_references

    def initialize(regular_expression:, test_string:, substitution_string:)
      @regular_expression = regular_expression
      @test_string = test_string
      @substitution_string = substitution_string
      @substitution_result = nil

      begin
        @regexp = Regexp.new(regular_expression)
      rescue RegexpError => e
        @regexp = nil
        errors.add(:regular_expression, "is invalid: #{e.message}")
      end

      run_substitution if @regexp && !substitution_string.nil?
    end

    def result
      substitution_result
    end

    private

    # String#gsub expands the template itself, so every notation behaves as in
    # Ruby. Markers around the template show where each replacement landed.
    def run_substitution
      opening, closing = unused_markers
      marked = test_string.gsub(@regexp, "#{opening}#{substitution_string}#{closing}")

      if test_string.gsub(@regexp, substitution_string) == test_string
        @substitution_result = ERB::Util.h(test_string)
        return
      end

      @substitution_result = highlight(marked, opening, closing)
    rescue IndexError => e
      # e.g. \k<name> for a name the pattern does not define
      @error_message = e.message
    end

    def unused_markers
      MARKER_CANDIDATES.lazy
        .map { |codepoint| codepoint.chr(Encoding::UTF_8) }
        .reject { |char| test_string.include?(char) || substitution_string.include?(char) }
        .first(2)
    end

    def highlight(marked, opening, closing)
      inside = false

      marked.split(/(#{opening}|#{closing})/).each_with_object("".html_safe) do |part, html|
        case part
        when opening
          inside = true
          html << %(<mark class="bg-green-300 p-0.5 rounded-xs text-green-900">).html_safe
        when closing
          inside = false
          html << "</mark>".html_safe
        else
          html << ERB::Util.h(part)
        end
      end
    end

    # Parses capture group references from the template left to right, so that
    # \\ does not cause the following digit to be misidentified as a reference.
    def parse_refs(template)
      numbered = []
      named    = []
      i = 0
      while i < template.length
        if template[i] == "\\"
          break if i + 1 >= template.length

          nxt = template[i + 1]
          case nxt
          when "\\"
            i += 2
          when /[0-9]/
            numbered << nxt.to_i
            i += 2
          else
            tail = template[(i + 1)..]
            if tail =~ /\Ak<([^>]+)>/
              named << Regexp.last_match(1)
              i += 1 + Regexp.last_match(0).length
            else
              i += 2
            end
          end
        else
          i += 1
        end
      end
      { numbered:, named: }
    end

    def validate_capture_references
      return if @regexp.nil? || substitution_string.blank?

      refs = parse_refs(substitution_string)
      match = test_string.match(@regexp)
      valid_groups = match&.captures&.size.to_i
      valid_names = match&.names || []

      if refs[:numbered].any?
        max_ref = refs[:numbered].max
        if max_ref > valid_groups
          errors.add(:substitution_string, "References non-existent numbered capture group(s): (\\#{max_ref})")
        end
      end

      invalid_names = refs[:named].reject { |name| valid_names.include?(name) }
      if invalid_names.any?
        errors.add(:substitution_string, "References non-existent named capture group(s): #{invalid_names.join(', ')}")
      end
    end
  end
end
