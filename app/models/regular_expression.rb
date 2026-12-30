class RegularExpression
  include ActiveModel::Model

  attr_accessor :regular_expression, :test_string, :options, :substitution_string,
                :interpret_escapes

  validates :regular_expression, exclusion: { in: [nil, ""], message: :blank }
  validates :test_string, exclusion: { in: [nil, ""], message: :blank }

  validate :validate_regular_expression

  attr_reader :match_data, :elapsed_time_ms, :average_elapsed_time_ms,
              :match_success, :diagram_error_message,
              :substitution_result, :substitution_error

  # Set when Regexp.timeout stopped a match, typically catastrophic backtracking.
  def timed_out?
    @timed_out == true
  end

  def unready?
    regular_expression.nil? || regular_expression.empty? ||
      test_string.nil? || test_string.empty?
  end

  OPTION_FLAGS = {
    "i" => Regexp::IGNORECASE,
    "m" => Regexp::MULTILINE,
    "x" => Regexp::EXTENDED
  }.freeze

  # The bits for Regexp.new from the letters of the options field.
  def self.regexp_options(options)
    options.to_s.downcase.chars.filter_map { |flag| OPTION_FLAGS[flag] }.inject(0, :|)
  end

  ESCAPE_DECODE_MAP = {
    "\\" => "\\", "n" => "\n", "t" => "\t", "r" => "\r",
    "f"  => "\f", "v" => "\v", "a" => "\a", "e" => "\e", "0" => "\0"
  }.freeze

  # The test string is taken as typed, the way Ruby would read it from a file.
  # Escape sequences in it are converted only when the user asks for that.
  def decoded_test_string
    return test_string if test_string.nil? || !ActiveModel::Type::Boolean.new.cast(interpret_escapes)

    test_string.gsub(/\\(\\|n|t|r|f|v|a|e|0|x[0-9a-fA-F]{2}|u\{[0-9a-fA-F]+\}|u[0-9a-fA-F]{4})/) do
      seq = Regexp.last_match(1)
      if (mapped = ESCAPE_DECODE_MAP[seq])
        mapped
      elsif seq.start_with?("x")
        seq[1..].to_i(16).chr(Encoding::UTF_8) rescue "\\#{seq}"
      elsif seq.start_with?("u{")
        seq[2..-2].to_i(16).chr(Encoding::UTF_8) rescue "\\#{seq}"
      else
        seq[1..].to_i(16).chr(Encoding::UTF_8) rescue "\\#{seq}"
      end
    end
  end

  def named_groups?
    !unready? && !regexp.nil? && regexp.names.any?
  end

  # One entry per match, so that the position is the match number. Each entry
  # lists [name, value] for every group in pattern order: MatchData#named_captures
  # keeps a single value per name, so it would hide groups that share one. A group
  # that did not take part in a match stays as nil.
  def named_capture_groups
    return [] unless named_groups?

    # Names come from #names: the keys of #named_captures are BINARY for non-ASCII.
    numbers_by_name = regexp.names.zip(regexp.named_captures.values)
    groups = numbers_by_name.flat_map { |name, numbers| numbers.map { |number| [ number, name ] } }.sort
    scan_matches.map { |match| groups.map { |number, name| [ name, match[number] ] } }
  end

  def capture_groups
    return [] if unready? || regexp.nil?

    scan_matches.map(&:captures).reject(&:empty?)
  end

  def display_captures
    return [] if unready? || regexp.nil?

    captures = regexp.names.any? ? scan_matches.map(&:named_captures) : capture_groups
    captures.flatten.map do |capture|
      if capture.is_a?(String)
        "<mark class=\"bg-green-300 p-0.5 rounded-xs text-green-900\">#{capture}</mark>"
      else
        capture
      end
    end
  end

  def match_spans
    return [] if unready? || regexp.nil?

    scan_matches.map.with_index do |match, i|
      {
        start: match.begin(0),
        end: match.end(0),
        index: i,
        invisible: true
      }
    end
  rescue RegexpError
    []
  end

  # The steps of the match for the UI to replay, or nil while there is nothing sound to replay.
  def match_trace
    return if unready? || regexp.nil? || timed_out?

    @match_trace ||= MatchTrace.new(pattern: regular_expression, string: decoded_test_string, options:)
  end

  def diagram_svg
    return nil if regular_expression.nil? || regular_expression.empty?

    railroad_diagram = RegularExpression::RailroadDiagram.new(regular_expression:, options:)
    svg = railroad_diagram.generate
    @diagram_error_message = railroad_diagram.error_message
    svg
  end

  def substitute
    return nil if unready? || regexp.nil? || substitution_string.nil?

    scan_matches
    return nil if timed_out?

    substitution = RegularExpression::Substitution.new(regular_expression: regexp, test_string: decoded_test_string, substitution_string:)
    @substitution_error = substitution.error_message
    @substitution_result = substitution.result
  rescue Regexp::TimeoutError
    @timed_out = true
    nil
  end

  def ruby_code
    return nil if unready? || regexp.nil?

    generator = RegularExpression::RubyCode.new(regular_expression: regexp, test_string: decoded_test_string, substitution_string:)
    generator.generate
  end

  private

  # Scanned once: a slow pattern must not run again for every part of the page.
  def scan_matches
    return [] if timed_out?

    @scan_matches ||= decoded_test_string.to_enum(:scan, regexp).map { Regexp.last_match }
  rescue Regexp::TimeoutError
    @timed_out = true
    []
  end

  def regexp
    return @regexp if defined?(@regexp)

    @regexp = Regexp.new(regular_expression, parse_options)
  rescue RegexpError => e
    # treat pattern parse errors as diagram/pattern errors so they can be
    # displayed near the railroad diagram and not duplicated in the results
    errors.add(:diagram, e.message) unless errors.added?(:diagram, e.message)
    @regexp = nil
  end

  def parse_options
    self.class.regexp_options(options)
  end

  def validate_regular_expression
    return if unready?

    if regexp.nil?
      errors.add(:base, "Invalid regular expression")
      return
    end

    # Every match is needed for the page, so a timeout has to surface here.
    scan_matches
    return errors.add(:base, "Match timed out") if timed_out?

    times = []
    last_match = nil
    matched = false

    5.times do
      start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      last_match = regexp.match(decoded_test_string)
      matched = !last_match.nil?
      end_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      times << (end_time - start_time)
    end

    @elapsed_time_ms = (times.last * 1000).round(3)
    @average_elapsed_time_ms = (times.sum / times.size * 1000).round(3)
    @match_success = matched
    @match_data = last_match
  rescue Regexp::TimeoutError
    @timed_out = true
    errors.add(:base, "Match timed out")
  end
end
