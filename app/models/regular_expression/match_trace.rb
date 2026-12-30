class RegularExpression
  # Walks a pattern over a test string with a small backtracking matcher and records every step it
  # takes, so that the UI can replay the match: which part of the pattern is tried, where in the string,
  # and when it gives up and goes back.
  #
  # The tree comes from regexp_parser (the same one the railroad diagram is drawn from), so each node
  # knows where it sits in the pattern. That is what lets a step light the box that took it.
  #
  # A step is [attempt, pos, ts, te, kind, node, note]:
  #   attempt  the position the attempt began at
  #   pos      where in the string the step happens (for "ok", where it ends up after taking the step)
  #   ts, te   the part of the pattern (offsets, the end excluded)
  #   kind     "try" (a branch, a repeat, a lookahead or a start is tried), "ok" (a node took the step),
  #            "fail", "back" (what came after failed, so the node gives up this choice),
  #            "done" (a match ends: attempt is where it began, pos where it ended)
  #            A character, a set or an anchor is one step, "ok" or "fail": it has no "try" of its own.
  #   node     the kind of node ("lit", "set", "quant", ...)
  #   note     a short key for the UI, such as "branch:2" or "repeat:3", or nil
  #
  # The matcher is the reference for what the steps look like, not for what Ruby matches: the result
  # is checked against Regexp in the specs, and what it cannot read is reported as unsupported.
  class MatchTrace
    MAX_STEPS = 2000
    MAX_STRING_LENGTH = 400

    class Unsupported < StandardError; end
    class TooManySteps < StandardError; end

    Node = Struct.new(:type, :ts, :te, :kids, :re, :min, :max, :greedy, :index, :name, :neg, :ic, keyword_init: true)

    WORD = /\A[[:word:]]\z/
    END_NODE = Node.new(type: :end, ts: 0, te: 0)

    LOOKAHEADS = {
      Regexp::Expression::Assertion::Lookahead => false,
      Regexp::Expression::Assertion::NegativeLookahead => true
    }.freeze

    ANCHORS = {
      Regexp::Expression::Anchor::BeginningOfLine => :bol,
      Regexp::Expression::Anchor::EndOfLine => :eol,
      Regexp::Expression::Anchor::BOS => :bos,
      Regexp::Expression::Anchor::EOS => :eos,
      Regexp::Expression::Anchor::EOSobEOL => :eos_nl,
      Regexp::Expression::Anchor::WordBoundary => :wordb,
      Regexp::Expression::Anchor::NonWordBoundary => :nwordb
    }.freeze

    attr_reader :pattern, :string

    def initialize(pattern:, string:, options: nil)
      @pattern = pattern.to_s
      @string = string.to_s
      @regexp_options = RegularExpression.regexp_options(options)
    end

    def result
      @result ||= compute
    end

    private

    def compute
      return { reason: "too_long", steps: [] } if @string.length > MAX_STRING_LENGTH

      root = build_tree
      raise Unsupported, "multi-character case folding" if @ignore_case && multi_character_fold?

      matcher = Matcher.new(@string, MAX_STEPS)
      matcher.search(root, @group_count).merge(steps: matcher.steps)
    rescue Unsupported => e
      { reason: "unsupported", feature: e.message, steps: [] }
    rescue RegexpError, Regexp::Parser::Error
      { reason: "invalid", steps: [] }
    end

    # ---- regexp_parser expressions -> nodes ----

    def build_tree
      ast = Regexp::Parser.parse(@pattern, options: @regexp_options)
      number_groups(ast)
      sequence(ast.expressions, 0, @pattern.length)
    end

    # Ruby numbers only the named groups once there is one, so the numbering is worked out up front.
    def number_groups(ast)
      groups = []
      ast.each_expression { |exp| groups << exp if exp.is_a?(Regexp::Expression::Group::Capture) }
      groups.select! { |g| g.is_a?(Regexp::Expression::Group::Named) } if groups.any?(Regexp::Expression::Group::Named)
      @indexes = groups.each_with_index.to_h { |g, i| [g.object_id, i + 1] }
      @group_count = groups.size
    end

    def sequence(expressions, ts, te)
      Node.new(type: :seq, ts:, te:, kids: expressions.flat_map { |exp| convert(exp) })
    end

    # Returns a list: a run of literals becomes one node a character, and a comment or free space none.
    def convert(exp)
      return [] if skipped?(exp)

      nodes = base_nodes(exp)
      return nodes unless exp.quantified?

      raise Unsupported, "quantified run" unless nodes.size == 1

      [quantified(exp, nodes.first)]
    end

    def skipped?(exp)
      exp.is_a?(Regexp::Expression::FreeSpace) || exp.is_a?(Regexp::Expression::Group::Comment) ||
        (exp.instance_of?(Regexp::Expression::Group::Options) && exp.expressions.empty?)
    end

    def quantified(exp, inner)
      quantifier = exp.quantifier
      max = quantifier.max.negative? ? nil : quantifier.max
      node = Node.new(type: :quant, ts: exp.starts_at, te: exp.starts_at + exp.full_length, kids: [inner],
                      min: quantifier.min, max:, greedy: quantifier.mode != :reluctant)
      return node unless quantifier.mode == :possessive

      Node.new(type: :atomic, ts: node.ts, te: node.te, kids: [node])
    end

    def base_nodes(exp)
      ts = exp.starts_at
      te = ts + exp.base_length

      case exp
      when Regexp::Expression::Literal then literal_nodes(exp)
      when Regexp::Expression::Alternation
        [Node.new(type: :alt, ts:, te:, kids: exp.expressions.map { |alt| sequence(alt.expressions, alt.starts_at, alt.starts_at + alt.full_length) })]
      when Regexp::Expression::Anchor::Base then [anchor(exp, ts, te)]
      when Regexp::Expression::Backreference::Base then [backreference(exp, ts, te)]
      when Regexp::Expression::Group::Base, Regexp::Expression::Assertion::Base then [group(exp, ts, te)]
      when Regexp::Expression::EscapeSequence::Base then [leaf(:lit, exp, ts, te)]
      when Regexp::Expression::CharacterType::Any then [leaf(:any, exp, ts, te)]
      # These take more than one character, so a single character cannot judge them.
      when Regexp::Expression::CharacterType::Linebreak, Regexp::Expression::CharacterType::ExtendedGrapheme
        raise Unsupported, feature_name(exp)
      when Regexp::Expression::CharacterType::Base, Regexp::Expression::CharacterSet,
           Regexp::Expression::UnicodeProperty::Base
        [leaf(:set, exp, ts, te)]
      else raise Unsupported, feature_name(exp)
      end
    end

    def literal_nodes(exp)
      ts = exp.starts_at
      exp.text.each_char.with_index.map do |char, i|
        Node.new(type: :lit, ts: ts + i, te: ts + i + 1, re: char_regexp(Regexp.escape(char), exp))
      end
    end

    # A single character is judged by Ruby's own Regexp for just that part of the pattern, which keeps
    # classes, properties, escapes and case folding exactly as Ruby reads them.
    def leaf(type, exp, ts, te)
      Node.new(type:, ts:, te:, re: char_regexp(exp.to_s(:base), exp))
    end

    # Under /i Ruby also reads one character as several (ß as ss, ﬁ as fi), and the other way round.
    # A character at a time cannot judge that, so such a pattern is declined instead of replayed wrongly.
    def multi_character_fold?
      (@string + @pattern).each_char.any? { |char| char.downcase(:fold).length > 1 }
    end

    def char_regexp(source, exp)
      flags = 0
      @ignore_case ||= exp.options[:i]
      flags |= Regexp::IGNORECASE if exp.options[:i]
      flags |= Regexp::MULTILINE if exp.options[:m]
      Regexp.new("\\A(?:#{source})\\z", flags)
    end

    def anchor(exp, ts, te)
      type = ANCHORS.fetch(exp.class) { raise Unsupported, feature_name(exp) }
      Node.new(type:, ts:, te:)
    end

    # Relative references and calls (\g<1>) are subclasses of these, and mean something else.
    def backreference(exp, ts, te)
      if exp.instance_of?(Regexp::Expression::Backreference::Number)
        @ignore_case ||= exp.options[:i]
        Node.new(type: :backref, ts:, te:, index: exp.number, ic: exp.options[:i])
      elsif exp.instance_of?(Regexp::Expression::Backreference::Name)
        @ignore_case ||= exp.options[:i]
        Node.new(type: :backref, ts:, te:, name: exp.name, ic: exp.options[:i])
      else
        raise Unsupported, feature_name(exp)
      end
    end

    def group(exp, ts, te)
      kid = sequence(exp.expressions, ts, te)
      case exp
      when Regexp::Expression::Group::Named, Regexp::Expression::Group::Capture
        Node.new(type: :group, ts:, te:, kids: [kid], index: @indexes[exp.object_id], name: exp.try(:name))
      when Regexp::Expression::Group::Passive, Regexp::Expression::Group::Options
        Node.new(type: :group, ts:, te:, kids: [kid])
      when Regexp::Expression::Group::Atomic then Node.new(type: :atomic, ts:, te:, kids: [kid])
      else lookahead(exp, ts, te, kid)
      end
    end

    def lookahead(exp, ts, te, kid)
      raise Unsupported, feature_name(exp) unless LOOKAHEADS.key?(exp.class)

      Node.new(type: :look, ts:, te:, kids: [kid], neg: LOOKAHEADS[exp.class])
    end

    FEATURE_NAMES = {
      Regexp::Expression::Assertion::Lookbehind => "lookbehind",
      Regexp::Expression::Assertion::NegativeLookbehind => "lookbehind",
      Regexp::Expression::Anchor::MatchStart => "\\G",
      Regexp::Expression::Keep::Mark => "\\K",
      Regexp::Expression::Conditional::Expression => "conditional",
      Regexp::Expression::Backreference::NumberCall => "subexpression call",
      Regexp::Expression::Backreference::NameCall => "subexpression call",
      Regexp::Expression::Backreference::NumberRelative => "relative backreference",
      Regexp::Expression::Group::Absence => "absence operator",
      Regexp::Expression::CharacterType::Linebreak => "\\R",
      Regexp::Expression::CharacterType::ExtendedGrapheme => "\\X"
    }.freeze

    # What to tell the user the trace cannot read: a name they would know from the pattern.
    def feature_name(exp)
      FEATURE_NAMES.fetch(exp.class) do
        exp.class.name.split("::").last.gsub(/([a-z])([A-Z])/, '\1 \2').downcase
      end
    end

    # ---- the matcher ----

    class Matcher
      attr_reader :steps

      def initialize(string, max_steps)
        @str = string.chars
        @max = max_steps
        @steps = []
        @attempt = 0
        @names = {}
      end

      # Every match, the way String#scan finds them: the next one is looked for from where the last one
      # ended, or one character on when it was empty.
      def search(root, group_count)
        matches = []
        from = 0
        while from <= @str.size
          found = find(root, group_count, from)
          # The tries after the last match stay: they are how the engine knows there is no other.
          break if found.nil?

          matches << found
          emit_done(found, matches.size)
          from = found.first[1] == found.first[0] ? found.first[1] + 1 : found.first[1]
        end
        { matched: matches.any?, matches:, truncated: false }
      rescue TooManySteps
        { matched: matches.any?, matches:, truncated: true }
      end

      private

      # The groups of the first match from `from` on (the first is the whole match), or nil.
      def find(root, group_count, from)
        from.upto(@str.size) do |start|
          @attempt = start
          emit("try", start, root, "start")
          found = nil
          run(root, start, Array.new(group_count + 1)) { |pos, caps| (found = [pos, caps]) && true }
          next unless found

          groups = found[1].dup
          groups[0] = [start, found[0]]
          return groups
        end
        nil
      end

      # A match is a step of its own, so that the replay shows where each one ends.
      def emit_done(groups, number)
        @attempt = groups.first[0]
        emit("done", groups.first[1], END_NODE, "match:#{number}")
      end

      def emit(kind, pos, node, note = nil)
        raise TooManySteps if @steps.size >= @max

        @steps << [@attempt, pos, node.ts, node.te, kind, node.type.to_s, note]
      end

      def word?(index) = index >= 0 && index < @str.size && @str[index].match?(WORD)

      # Calls k.(pos, caps) for each way the node can match at pos, in the order of priority, until it is true.
      def run(node, pos, caps, &k)
        case node.type
        when :lit, :any, :set then consume(node, pos, caps, &k)
        when :seq then seq(node, 0, pos, caps, &k)
        when :alt then alt(node, pos, caps, &k)
        when :group then group(node, pos, caps, &k)
        when :quant then quant(node, 0, pos, caps, &k)
        when :look then look(node, pos, caps, &k)
        when :atomic then atomic(node, pos, caps, &k)
        when :backref then backref(node, pos, caps, &k)
        else zero(node, pos, caps, &k)
        end
      end

      def consume(node, pos, caps, &k)
        taken = pos < @str.size && node.re.match?(@str[pos])
        emit(taken ? "ok" : "fail", taken ? pos + 1 : pos, node)
        return false unless taken

        r = k.call(pos + 1, caps)
        emit("back", pos + 1, node) unless r
        r
      end

      def anchor_holds?(type, pos)
        case type
        when :bol then pos.zero? || (@str[pos - 1] == "\n" && pos < @str.size)
        when :eol then pos == @str.size || @str[pos] == "\n"
        when :bos then pos.zero?
        when :eos then pos == @str.size
        when :eos_nl then pos == @str.size || (pos == @str.size - 1 && @str[pos] == "\n")
        when :wordb then word?(pos - 1) != word?(pos)
        when :nwordb then word?(pos - 1) == word?(pos)
        end
      end

      def zero(node, pos, caps, &k)
        unless anchor_holds?(node.type, pos)
          emit("fail", pos, node)
          return false
        end
        emit("ok", pos, node)
        r = k.call(pos, caps)
        emit("back", pos, node) unless r
        r
      end

      def backref(node, pos, caps, &k)
        span = captured(node, caps)
        text = span && @str[span[0]...span[1]]
        if text && same_text?(text, pos, node.ic)
          emit("ok", pos + text.size, node)
          r = k.call(pos + text.size, caps)
          emit("back", pos + text.size, node) unless r
          r
        else
          emit("fail", pos, node)
          false
        end
      end

      def captured(node, caps) = caps[node.index || @names[node.name]]

      def same_text?(text, pos, ignore_case)
        text.each_with_index.all? do |ch, i|
          other = @str[pos + i]
          !other.nil? && (ignore_case ? ch.casecmp?(other) : ch == other)
        end
      end

      def seq(node, i, pos, caps, &k)
        return k.call(pos, caps) if i == node.kids.size

        run(node.kids[i], pos, caps) { |p, c| seq(node, i + 1, p, c, &k) }
      end

      def alt(node, pos, caps, &k)
        node.kids.each_with_index do |kid, n|
          emit("try", pos, kid, "branch:#{n + 1}")
          return true if run(kid, pos, caps, &k)

          emit("back", pos, kid, "branch:#{n + 1}")
        end
        emit("fail", pos, node)
        false
      end

      def group(node, pos, caps, &k)
        run(node.kids[0], pos, caps) do |p, c|
          c2 = c.dup
          if node.index
            c2[node.index] = [pos, p]
            @names[node.name] = node.index if node.name
          end
          k.call(p, c2)
        end
      end

      def look(node, pos, caps, &k)
        emit("try", pos, node, node.neg ? "negative_lookahead" : "lookahead")
        inner = nil
        run(node.kids[0], pos, caps) { |_p, c| (inner = c) && true }
        holds = inner.nil? == node.neg
        emit(holds ? "ok" : "fail", pos, node)
        return false unless holds

        # A lookahead that holds keeps what it captured; a negative one captures nothing.
        r = k.call(pos, node.neg ? caps : inner)
        emit("back", pos, node) unless r
        r
      end

      # What is inside is matched once and never given back.
      def atomic(node, pos, caps, &k)
        emit("try", pos, node, "atomic")
        found = nil
        run(node.kids[0], pos, caps) { |p, c| (found = [p, c]) && true }
        emit(found ? "ok" : "fail", found ? found[0] : pos, node)
        return false unless found

        r = k.call(*found)
        emit("back", found[0], node) unless r
        r
      end

      def quant(node, count, pos, caps, &k)
        node.greedy ? (repeat(node, count, pos, caps, &k) || leave(node, count, pos, caps, &k)) : (leave(node, count, pos, caps, &k) || repeat(node, count, pos, caps, &k))
      end

      def repeat(node, count, pos, caps, &k)
        return false if node.max && count >= node.max

        note = "repeat:#{count + 1}"
        emit("try", pos, node, note)
        r = run(node.kids[0], pos, caps) do |p, c|
          # An empty repeat could go on for ever. Onigmo leaves the loop then, keeping what the repeat captured.
          next k.call(p, c) if p == pos && count >= node.min

          quant(node, count + 1, p, c, &k)
        end
        emit("back", pos, node, note) unless r
        r
      end

      def leave(node, count, pos, caps, &k)
        return false if count < node.min

        note = "leave:#{count}"
        emit("try", pos, node, note)
        r = k.call(pos, caps)
        emit("back", pos, node, note) unless r
        r
      end
    end
  end
end
