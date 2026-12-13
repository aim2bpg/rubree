class RegularExpression
  # Runs an attack string reported by a ReDoS checker on this Ruby. The checker
  # reasons about backtracking and cannot see optimizations such as the
  # memoization of Ruby 3.2+, so the measured time complements its verdict.
  class RedosVerification
    include ActiveModel::Model

    TIMEOUT = 1.0
    MAX_LENGTH = 300_000 # the default maxAttackStringSize of recheck

    attr_accessor :regular_expression, :options, :attack_string
    attr_reader :status, :elapsed_ms

    def run
      return @status = :invalid unless runnable?

      regexp = Regexp.new(regular_expression, RegularExpression.regexp_options(options), timeout: TIMEOUT)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      regexp.match?(attack_string)
      @elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round(3)
      @status = :completed
    rescue Regexp::TimeoutError
      @status = :timed_out
    rescue RegexpError, ArgumentError, Encoding::CompatibilityError
      @status = :invalid
    end

    def length
      attack_string.to_s.length
    end

    private

    def runnable?
      regular_expression.present? && attack_string.is_a?(String) &&
        !attack_string.empty? && attack_string.length <= MAX_LENGTH
    end
  end
end
