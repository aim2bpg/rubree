require 'rails_helper'

RSpec.describe RegularExpression::RailroadDiagram do
  describe '#generate' do
    context 'when the regex contains quantifiers' do
      it 'generates valid SVG for zero or more quantifier (*)' do
        svg = described_class.new(regular_expression: 'a*').generate
        expect(svg).to include('<svg')
        expect(svg).to include('0 time or more (greedy)')
      end

      it 'generates valid SVG for one or more quantifier (+)' do
        svg = described_class.new(regular_expression: 'a+').generate
        expect(svg).to include('<svg')
        expect(svg).to include('1 time or more (greedy)')
      end

      it 'generates valid SVG for complex quantifier with nested groups (a{2,4})+' do
        svg = described_class.new(regular_expression: '(a{2,4})+').generate
        expect(svg).to include('<svg')
        expect(svg).to include('1 time or more (greedy)')
      end

      it 'generates valid SVG for possessive quantifier with nested groups (a{2,4})++' do
        svg = described_class.new(regular_expression: '(a{2,4})++').generate
        expect(svg).to include('<svg')
        expect(svg).to include('1 time or more (possessive)')
      end

      it 'generates valid SVG for optional quantifier (?)' do
        svg = described_class.new(regular_expression: 'a?').generate
        expect(svg).to include('<svg')
        expect(svg).to include(/<text[^>]*>"a"<\/text>/)
      end

      it 'generates valid SVG for lazy quantifier (+?)' do
        svg = described_class.new(regular_expression: 'a+?').generate
        expect(svg).to include('<svg')
        expect(svg).to include('1 time or more (lazy)')
      end

      # In Ruby only {n,m}? and {n,}? are lazy. {n}? makes a repetition optional,
      # and a + after a range repeats it again instead of being possessive.
      {
        'a{1,3}?' => ['1-3 time(s) (lazy)'],
        'a{2,}?' => ['2 time(s) or more (lazy)'],
        'a{,3}?' => ['0 - 3 time(s) (lazy)'],
        'a{0,3}?' => ['0-3 time(s) (lazy)'],
        'a{2}?' => ['2 time(s)'],
        '(abc){2}?' => ['2 time(s)'],
        'a{2}+' => ['2 time(s)', '1 time or more (greedy)'],
        'a{1,3}+' => ['1-3 time(s)', '1 time or more (greedy)']
      }.each do |pattern, labels|
        it "draws #{pattern}" do
          diagram = described_class.new(regular_expression: pattern)
          svg = diagram.generate

          expect(diagram.error_message).to be_nil
          expect(svg).to include(*labels)
          expect(svg).not_to include('non-capturing group', 'possessive')
        end
      end

      it 'generates valid SVG for single occurrence quantifier (a{1})' do
        svg = described_class.new(regular_expression: 'a{1}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('1 time(s)')
      end

      it 'generates valid SVG for exact occurrence quantifier (a{2,2})' do
        svg = described_class.new(regular_expression: 'a{2,2}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('2 time(s)')
      end

      it 'generates valid SVG for range quantifier (a{0,4})' do
        svg = described_class.new(regular_expression: 'a{0,4}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('0-4 time(s)')
      end

      it 'generates valid SVG for range quantifier (a{2,4})' do
        svg = described_class.new(regular_expression: 'a{2,4}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('2-4 time(s)')
      end

      it 'generates valid SVG for zero or more quantifier (a{0,})' do
        svg = described_class.new(regular_expression: 'a{0,}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('0 time or more')
      end

      it 'generates valid SVG for two or more quantifier (a{2,})' do
        svg = described_class.new(regular_expression: 'a{2,}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('2 time(s) or more')
      end

      it 'generates valid SVG for quantifier with an upper bound (,4)' do
        svg = described_class.new(regular_expression: 'a{,4}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('0 - 4 time(s)')
      end

      it 'generates valid SVG for complex range quantifier (a{,0})' do
        svg = described_class.new(regular_expression: 'a{,0}').generate
        expect(svg).to include('<svg')
        expect(svg).not_to include('</text>')
      end

      it 'handles multiple consecutive quantifiers (a{2,4}b{1,3})' do
        svg = described_class.new(regular_expression: 'a{2,4}b{1,3}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('2-4 time(s)')
        expect(svg).to include('1-3 time(s)')
      end
    end

    context 'when the regex contains anchors' do
      it 'generates valid SVG for the beginning of line anchor (^)' do
        svg = described_class.new(regular_expression: '^a').generate
        expect(svg).to include('<svg')
        expect(svg).to include('beginning of line')
      end

      it 'generates valid SVG for the end of line anchor ($)' do
        svg = described_class.new(regular_expression: 'a$').generate
        expect(svg).to include('<svg')
        expect(svg).to include('end of line')
      end

      it 'generates valid SVG for the beginning of string anchor (\A)' do
        svg = described_class.new(regular_expression: '\A').generate
        expect(svg).to include('<svg')
        expect(svg).to include('beginning of string')
      end

      it 'generates valid SVG for the end of string anchor (\z)' do
        svg = described_class.new(regular_expression: '\z').generate
        expect(svg).to include('<svg')
        expect(svg).to include('end of string')
      end

      it 'generates valid SVG for the end of string or before end of line anchor' do
        svg = described_class.new(regular_expression: 'a$|\Z').generate
        expect(svg).to include('<svg')
        expect(svg).to include('end of string or before end of line')
      end

      it 'generates valid SVG for word boundary anchor (\b)' do
        svg = described_class.new(regular_expression: '\b').generate
        expect(svg).to include('<svg')
        expect(svg).to include('word boundary')
      end

      it 'generates valid SVG for non-word boundary anchor (\B)' do
        svg = described_class.new(regular_expression: '\B').generate
        expect(svg).to include('<svg')
        expect(svg).to include('non-word boundary')
      end

      it 'generates valid SVG for match start anchor (\G)' do
        svg = described_class.new(regular_expression: '\G').generate
        expect(svg).to include('<svg')
        expect(svg).to include('match start')
      end
    end

    context 'when regex contains backreferences' do
      it 'returns valid SVG for a backreference number' do
        svg = described_class.new(regular_expression: '(abc)\1').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backreference number')
      end

      it 'returns valid SVG for backreference number recursion level' do
        svg = described_class.new(regular_expression: '(abc)\k<1-0>').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backreference number recursion level')
      end

      it 'returns valid SVG for backreference number call' do
        svg = described_class.new(regular_expression: '(abc)\g<1>').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backreference number call')
      end

      it 'returns valid SVG for backreference number call relative' do
        svg = described_class.new(regular_expression: '(abc)\g<-1>').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backreference number call relative')
      end

      it 'returns valid SVG for backreference number relative' do
        svg = described_class.new(regular_expression: '(abc)\k<-1>').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backreference number relative')
      end

      it 'returns valid SVG for backreference name' do
        svg = described_class.new(regular_expression: '(?<name>abc)\k<name>').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backreference name')
      end

      it 'returns valid SVG for backreference by name with recursion level' do
        svg = described_class.new(regular_expression: '(?<name>abc)\k<name-0>').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backreference name recursion level')
      end

      it 'returns valid SVG for backreference by name call' do
        svg = described_class.new(regular_expression: '(?<name>abc)\g<name>').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backreference name call')
      end
    end

    context 'when regex contains character types' do
      it 'returns valid SVG for any character (.)' do
        svg = described_class.new(regular_expression: '.').generate
        expect(svg).to include('<svg')
        expect(svg).to include('any character')
        expect(svg).not_to include('including newline')
      end

      it 'shows "including newline" label for dot with m flag (./m)' do
        svg = described_class.new(regular_expression: '.', options: 'm').generate
        expect(svg).to include('<svg')
        expect(svg).to include('any character (including newline)')
      end

      it 'returns valid SVG for a digit (\d)' do
        svg = described_class.new(regular_expression: '\d').generate
        expect(svg).to include('<svg')
        expect(svg).to include('digit')
      end

      it 'returns valid SVG for a non-digit (\D)' do
        svg = described_class.new(regular_expression: '\D').generate
        expect(svg).to include('<svg')
        expect(svg).to include('non-digit')
      end

      it 'returns valid SVG for a hex character (\h)' do
        svg = described_class.new(regular_expression: '\h').generate
        expect(svg).to include('<svg')
        expect(svg).to include('hex character')
      end

      it 'returns valid SVG for a non-hex character (\H)' do
        svg = described_class.new(regular_expression: '\H').generate
        expect(svg).to include('<svg')
        expect(svg).to include('non-hex character')
      end

      it 'returns valid SVG for a word character (\w)' do
        svg = described_class.new(regular_expression: '\w').generate
        expect(svg).to include('<svg')
        expect(svg).to include('word character')
      end

      it 'returns valid SVG for a non-word character (\W)' do
        svg = described_class.new(regular_expression: '\W').generate
        expect(svg).to include('<svg')
        expect(svg).to include('non-word character')
      end

      it 'returns valid SVG for whitespace (\s)' do
        svg = described_class.new(regular_expression: '\s').generate
        expect(svg).to include('<svg')
        expect(svg).to include('whitespace')
      end

      it 'returns valid SVG for non-whitespace (\S)' do
        svg = described_class.new(regular_expression: '\S').generate
        expect(svg).to include('<svg')
        expect(svg).to include('non-whitespace')
      end

      it 'returns valid SVG for a line break (\R)' do
        svg = described_class.new(regular_expression: '\R').generate
        expect(svg).to include('<svg')
        expect(svg).to include('line break')
      end

      it 'returns valid SVG for an extended grapheme (\X)' do
        svg = described_class.new(regular_expression: '\X').generate
        expect(svg).to include('<svg')
        expect(svg).to include('extended grapheme')
      end

      it 'returns valid SVG for a space character' do
        svg = described_class.new(regular_expression: ' ').generate
        expect(svg).to include('<svg')
        expect(svg).to include('" "')
      end

      it 'returns valid SVG for a comment' do
        svg = described_class.new(regular_expression: '(?x)a # comment').generate
        expect(svg).to include('<svg')
        expect(svg).to include('class="comment"')
      end

      it 'returns valid SVG for a conditional expression (1)' do
        svg = described_class.new(regular_expression: '(?<A>a)(?(<A>)T|)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('Condition: A')
      end

      it 'returns valid SVG for a conditional expression (2)' do
        svg = described_class.new(regular_expression: '(a)(?(001)T)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('Condition: group #1')
      end

      it 'returns valid SVG for an atomic group (?>)' do
        svg = described_class.new(regular_expression: '(?>a)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('atomic group')
      end

      it 'returns valid SVG for an absence group (?~)' do
        svg = described_class.new(regular_expression: '(?~a)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('absence group')
      end

      it 'returns valid SVG for a named group (?<groupname>)' do
        svg = described_class.new(regular_expression: '(?<groupname>a)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('group: groupname')
      end

      it 'returns valid SVG for an options group (?ix)' do
        svg = described_class.new(regular_expression: '(?ix)a').generate
        expect(svg).to include('<svg')
        expect(svg).to include('options')
        expect(svg).to include('i, x')
      end

      it 'returns valid SVG for a non-capturing group (?:)' do
        svg = described_class.new(regular_expression: '(?:a)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('non-capturing group')
      end

      it 'returns valid SVG for a negated character set ([^a])' do
        svg = described_class.new(regular_expression: '[^a]').generate
        expect(svg).to include('<svg')
        expect(svg).to include('negated character set')
      end

      it 'returns valid SVG for a character set ([a])' do
        svg = described_class.new(regular_expression: '[a]').generate
        expect(svg).to include('<svg')
        expect(svg).to include(/<text[^>]*>"a"<\/text>/)
      end

      it 'returns valid SVG for a character set with range ([a-d])' do
        svg = described_class.new(regular_expression: '[a-d]').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"a" - "d"')
      end

      it 'shows CI alternative range for a lowercase range with i flag ([a-z]/i)' do
        svg = described_class.new(regular_expression: '[a-z]', options: 'i').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"a" - "z"')
        expect(svg).to include('"A" - "Z"')
      end

      it 'shows CI alternative range for an uppercase range with i flag ([A-F]/i)' do
        svg = described_class.new(regular_expression: '[A-F]', options: 'i').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"A" - "F"')
        expect(svg).to include('"a" - "f"')
      end

      it 'does not show CI alternative for digit range ([0-9]/i)' do
        svg = described_class.new(regular_expression: '[0-9]', options: 'i').generate
        expect(svg).to include('<svg')
        # digits have no case variants: only one range should appear
        expect(svg.scan('"0" - "9"').size).to eq(1)
      end

      it 'expands a simple CI literal (a/i) into case variants' do
        svg = described_class.new(regular_expression: 'a', options: 'i').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"a"')
        expect(svg).to include('"A"')
      end

      it 'expands ß/i (multi-char fold) into ss-sequence and ß/ẞ alternatives' do
        svg = described_class.new(regular_expression: 'ß', options: 'i').generate
        expect(svg).to include('<svg')
        # ß and ẞ as compact single-char alternatives
        expect(svg).to include('"ß"')
        expect(svg).to include('"ẞ"')
      end

      it 'expands a multi-char CI literal containing ß (e.g. aß/i)' do
        svg = described_class.new(regular_expression: 'aß', options: 'i').generate
        expect(svg).to include('<svg')
        # 'a' expands to A/a; ß (multi-char fold) expands via build_ci_sequence_nodes
        expect(svg).to include('"ß"')
        expect(svg).to include('"ẞ"')
      end

      it 'returns valid SVG for a character set intersection ([a-d&&aeiou])' do
        svg = described_class.new(regular_expression: '[a-d&&aeiou]').generate
        expect(svg).to include('<svg')
        expect(svg).to include('intersection of character sets')
      end

      it 'returns valid SVG for a conditional expression with group (a$|\Z)' do
        svg = described_class.new(regular_expression: 'a$|\Z').generate
        expect(svg).to include('<svg')
        expect(svg).to include('end of string or before end of line')
      end

      it 'returns valid SVG for an optional quantifier with group ((a)?)' do
        svg = described_class.new(regular_expression: '(a)?').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"a"')
      end

      # it 'handles invalid regex gracefully' do
      #   instance = described_class.new(regular_expression: '[a')
      #   expect { instance.generate }.to raise_error(RegexpError)
      # end

      it 'returns valid SVG for a conditional group (a(b|c))' do
        svg = described_class.new(regular_expression: 'a(b|c)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"b"')
      end

      it 'returns valid SVG for a keep mark (ab\Kcd)' do
        svg = described_class.new(regular_expression: 'ab\Kcd').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"cd"')
      end

      it 'returns valid SVG for a single literal (\g)' do
        svg = described_class.new(regular_expression: '\g').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"g"')
      end

      it 'returns valid SVG for a multi literal (c\gt)' do
        svg = described_class.new(regular_expression: 'c\gt').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"cgt"')
      end

      it 'returns valid SVG for POSIX class ([[:digit:]])' do
        svg = described_class.new(regular_expression: '[[:digit:]]').generate
        expect(svg).to include('<svg')
        expect(svg).to include('[:digit:]')
      end

      it 'returns valid SVG for Unicode property base ([\p{L}])' do
        svg = described_class.new(regular_expression: '[\p{L}]').generate
        expect(svg).to include('<svg')
        expect(svg).to include('\p{L}')
      end

      it 'returns valid SVG for properties added in Unicode 18.0' do
        ['\p{Age=18.0}', '\p{In_Jurchen}', '\p{Jurchen}', '\p{Seal}'].each do |property|
          instance = described_class.new(regular_expression: property)
          expect(instance.generate).to include('<svg'), "#{property}: #{instance.error_message}"
        end
      end

      it 'returns valid SVG for ASCII escape sequence (a\ec)' do
        svg = described_class.new(regular_expression: 'a\ec').generate
        expect(svg).to include('<svg')
        expect(svg).to include('escape (0x1B)')
      end

      it 'returns valid SVG for backspace escape sequence ([\b])' do
        svg = described_class.new(regular_expression: '[\b]').generate
        expect(svg).to include('<svg')
        expect(svg).to include('backspace')
      end

      it 'returns valid SVG for bell escape sequence (\a)' do
        svg = described_class.new(regular_expression: '\a').generate
        expect(svg).to include('<svg')
        expect(svg).to include('bell')
      end

      it 'returns valid SVG for form feed escape sequence (\f)' do
        svg = described_class.new(regular_expression: '\f').generate
        expect(svg).to include('<svg')
        expect(svg).to include('form feed')
      end

      it 'returns valid SVG for newline escape sequence (\n)' do
        svg = described_class.new(regular_expression: '\n').generate
        expect(svg).to include('<svg')
        expect(svg).to include('line feed (0x0A)')
      end

      it 'returns valid SVG for carriage return escape sequence (\r)' do
        svg = described_class.new(regular_expression: '\r').generate
        expect(svg).to include('<svg')
        expect(svg).to include('carriage return')
      end

      it 'returns valid SVG for tab escape sequence (\t)' do
        svg = described_class.new(regular_expression: '\t').generate
        expect(svg).to include('<svg')
        expect(svg).to include('tab')
      end

      it 'returns valid SVG for vertical tab escape sequence (\v)' do
        svg = described_class.new(regular_expression: '\v').generate
        expect(svg).to include('<svg')
        expect(svg).to include('vertical tab')
      end

      it 'returns valid SVG for literal escape sequence (\")' do
        svg = described_class.new(regular_expression: '\\"').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"""')
      end

      it 'returns valid SVG for octal escape sequence (\0)' do
        svg = described_class.new(regular_expression: '\0').generate
        expect(svg).to include('<svg')
        expect(svg).to include('octal')
      end

      it 'returns valid SVG for hex escape sequence (\x41)' do
        svg = described_class.new(regular_expression: '\x41').generate
        expect(svg).to include('<svg')
        expect(svg).to include('hex')
      end

      it 'returns valid SVG for codepoint escape sequence (\u0640)' do
        svg = described_class.new(regular_expression: '\u0640').generate
        expect(svg).to include('<svg')
        expect(svg).to include('codepoint</text>')
      end

      it 'returns valid SVG for codepoint list escape sequence (\u{640 0641})' do
        svg = described_class.new(regular_expression: '\u{640 0641}').generate
        expect(svg).to include('<svg')
        expect(svg).to include('codepoint list')
      end

      it 'returns valid SVG for UTF-8 hex escape sequence (\xE2\x82\xAC)' do
        svg = described_class.new(regular_expression: '\xE2\x82\xAC').generate
        expect(svg).to include('<svg')
        expect(svg).to include('hex')
      end

      it 'returns valid SVG for control character escape sequence (\C-C)' do
        svg = described_class.new(regular_expression: '\C-C').generate
        expect(svg).to include('<svg')
        expect(svg).to include('control character')
      end

      it 'returns valid SVG for lowercase \c form (\cD)' do
        svg = described_class.new(regular_expression: '\cD').generate
        expect(svg).to include('<svg')
        expect(svg).to include('control character')
      end

      it 'returns valid SVG for \C-@ (NUL character)' do
        svg = described_class.new(regular_expression: '\C-@').generate
        expect(svg).to include('<svg')
        expect(svg).to include('control character')
      end

      it 'returns nil for \C-あ (non-ASCII target, Ruby limitation)' do
        svg = described_class.new(regular_expression: '\C-あ').generate
        expect(svg).to be_nil
      end

      ## RegexpError: too short escaped multibyte character: /\M-c/ (UTF-8 not supported)
      # it 'returns valid SVG for meta character escape sequence' do
      #   svg = described_class.new(regular_expression: '\M-c').generate
      #   expect(svg).to include('<svg')
      #   expect(svg).to include('meta character')
      # end

      ## RegexpError: invalid multibyte escape: /\M-\C-C/
      # it 'returns valid SVG for meta character escape sequence' do
      #   svg = described_class.new(regular_expression: '\M-\C-C').generate
      #   expect(svg).to include('<svg')
      #   expect(svg).to include('meta character')
      # end

      ## RegexpError: invalid multibyte escape: /\M-\cC/
      # it 'returns valid SVG for meta control escape sequence' do
      #   svg = described_class.new(regular_expression: '\M-\cC').generate
      #   expect(svg).to include('<svg')
      #   expect(svg).to include('meta control')
      # end

      ## RegexpError: invalid multibyte escape: /\C-\M-C/
      # it 'returns valid SVG for unknown escape sequence' do
      #   svg = described_class.new(regular_expression: '\0').generate
      #   expect(svg).to include('<svg')
      #   expect(svg).to include('\C-\M-C')
      # end
    end

    context 'when regex contains consecutive or mixed control characters' do
      it 'shows each consecutive literal newline as a separate NonTerminal' do
        svg = described_class.new(regular_expression: "\n\n\n").generate
        expect(svg).to include('<svg')
        expect(svg).to include('line feed (0x0A)')
        expect(svg.scan('line feed (0x0A)').size).to eq(3)
      end

      it 'splits mixed printable + control char literal into Terminal and NonTerminal' do
        svg = described_class.new(regular_expression: "a\tb").generate
        expect(svg).to include('<svg')
        expect(svg).to include('"a"')
        expect(svg).to include('tab (0x09)')
        expect(svg).to include('"b"')
      end

      it 'does not render invisible chars in Terminal labels for literal control chars' do
        svg = described_class.new(regular_expression: "\n").generate
        expect(svg).not_to include(">\"\n\"<")
      end
    end

    context 'when EscapeSequence::Literal wraps a control character (e.g. \\<newline>)' do
      it 'shows the control char as a NonTerminal, not a Terminal with escape notation' do
        svg = described_class.new(regular_expression: "[a\\\nb]").generate
        expect(svg).to include('<svg')
        expect(svg).to include('line feed (0x0A)')
        expect(svg).not_to include('>"\\n"<')
      end
    end

    context 'when regex contains a literal backslash (\\\\ pattern)' do
      it 'preserves the backslash in the Terminal label' do
        svg = described_class.new(regular_expression: '\\\\').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"\\"')
      end

      it 'preserves backslash when merged with adjacent literals' do
        svg = described_class.new(regular_expression: 'a\\\\b').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"a\\b"')
      end
    end

    context 'when regex contains special characters and options' do
      it 'returns valid SVG for dot (.)' do
        svg = described_class.new(regular_expression: 'a.b').generate
        expect(svg).to include('<svg')
        expect(svg).to include('any character')
      end

      it 'returns SVG with options applied' do
        svg = described_class.new(regular_expression: '(?ix:a)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('options apply modifiers: i, x')
      end

      ## RegexpError: undefined group option: /(?g:a)/
      # it 'returns SVG with global flag' do
      #   svg = described_class.new(regular_expression: '(?g:a)').generate
      #   expect(svg).to include('<svg')
      #   expect(svg).to include('options: g')
      # end
    end

    context 'when regex contains assertions' do
      it 'returns valid SVG for positive lookahead' do
        svg = described_class.new(regular_expression: 'a(?=b)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('positive lookahead')
      end

      it 'returns valid SVG for negative lookahead' do
        svg = described_class.new(regular_expression: 'a(?!b)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('negative lookahead')
      end

      it 'returns valid SVG for positive lookbehind' do
        svg = described_class.new(regular_expression: '(?<=a)b').generate
        expect(svg).to include('<svg')
        expect(svg).to include('positive lookbehind')
      end

      it 'returns valid SVG for negative lookbehind' do
        svg = described_class.new(regular_expression: '(?<!a)b').generate
        expect(svg).to include('<svg')
        expect(svg).to include('negative lookbehind')
      end
    end

    context 'when regex contains complex patterns' do
      it 'returns valid SVG for complex alternation with nested groups' do
        svg = described_class.new(regular_expression: '(a|b(c|d)+)+').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"d"')
      end

      it 'returns valid SVG for deeply nested alternation' do
        svg = described_class.new(regular_expression: 'a(b(c|d(e|f)g|h)i|j)').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"j"')
      end
    end

    context 'when regex contains whitespace and comments' do
      it 'returns SVG with whitespace handling' do
        svg = described_class.new(regular_expression: 'a\s+').generate
        expect(svg).to include('<svg')
        expect(svg).to include('whitespace')
      end

      it 'returns SVG with comments' do
        svg = described_class.new(regular_expression: 'a(?#comment)b').generate
        expect(svg).to include('<svg')
        expect(svg).to include('comment')
      end

      it 'handles multiple whitespace' do
        svg = described_class.new(regular_expression: 'a\s*\sb').generate
        expect(svg).to include('<svg')
        expect(svg).to include('whitespace')
      end

      it 'handles multiple comments' do
        svg = described_class.new(regular_expression: 'a(?#first)(?#second)b').generate
        expect(svg).to include('<svg')
        expect(svg).to include('"a"')
        expect(svg).to include('"b"')
      end
    end

    # context 'when regex contains empty or invalid regex string' do
    #   it 'returns a valid SVG string or empty string for empty regex' do
    #     svg = described_class.new(regular_expression: '').generate
    #     expect(svg).to be_a(String)
    #   end

    #   it 'raises error for malformed regex' do
    #     instance = described_class.new(regular_expression: '[')
    #     expect { instance.generate }.to raise_error(RegexpError)
    #   end
    # end
  end

  describe '.sanitize_svg' do
    let(:raw_svg) { '<svg><script>alert("XSS")</script><text>Test</text></svg>' }

    it 'removes script tags and dangerous content' do
      sanitized = described_class.sanitize_svg(raw_svg)
      expect(sanitized).to include('<svg>')
      expect(sanitized).to include('<text>Test</text>')
      expect(sanitized).not_to include('<script>')
    end

    it 'returns html_safe string' do
      sanitized = described_class.sanitize_svg(raw_svg)
      expect(sanitized).to respond_to(:html_safe)
    end

    context 'when svg is empty' do
      it 'returns an empty string safely' do
        sanitized = described_class.sanitize_svg('')
        expect(sanitized).to eq('')
      end
    end

    context 'when svg contains only allowed tags' do
      let(:valid_svg) { '<svg><path d="M10 10"></path></svg>' }

      it 'returns the same SVG' do
        sanitized = described_class.sanitize_svg(valid_svg)
        expect(sanitized).to eq(valid_svg)
      end
    end
  end

  describe '#render' do
    let(:regular_expression) { 'a+b*' }
    let(:options) { { some_option: true } }
    let(:renderer) { described_class.new(regular_expression: regular_expression, options: options) }

    context 'when expression is valid' do
      before do
        allow(renderer).to receive(:generate).and_return('<svg><g></g></svg>')
      end

      it 'returns sanitized SVG' do
        sanitized_svg = renderer.generate
        expect(sanitized_svg).to include('<svg>')
        expect(sanitized_svg).to include('<g></g>')
      end
    end

    context 'when expression is invalid' do
      let(:invalid_regular_expression) { '[' } # Invalid regex to simulate error
      let(:renderer) { described_class.new(regular_expression: invalid_regular_expression, options: options) }

      it 'sets an error message and returns nil' do
        result = renderer.generate
        expect(result).to be_nil
        expect(renderer.error_message).to be_present
      end
    end

    context 'when expression is blank' do
      let(:renderer) { described_class.new(regular_expression: '', options: options) }

      it 'returns nil' do
        result = renderer.generate
        expect(result).to be_nil
      end
    end

    context 'when regex contains non-ASCII named capture groups' do
      it 'renders SVG without error for Japanese group name' do
        svg = described_class.new(regular_expression: '(?<あ>x)').generate
        expect(svg).to include('<svg')
        expect(svg).not_to be_nil
      end

      it 'renders SVG without error for Japanese group name with backreference' do
        svg = described_class.new(regular_expression: '(?<あ>x)\k<あ>').generate
        expect(svg).to include('<svg')
        expect(svg).not_to be_nil
      end
    end
  end

  describe 'RegularExpression::RailroadDiagramBuilder.sanitize_group_name' do
    subject(:sanitize) { RegularExpression::RailroadDiagramBuilder.send(:sanitize_group_name, name) }

    context 'with ASCII word-style names' do
      let(:name) { 'foo_Bar1' }

      it { is_expected.to eq('foo_Bar1') }
    end

    context 'with non-ASCII (Japanese) names' do
      let(:name) { 'あ' }

      it { is_expected.to eq('あ') }
    end

    context 'with mixed ASCII and Japanese names' do
      let(:name) { '名前abc' }

      it { is_expected.to eq('名前abc') }
    end

    context 'with nil' do
      let(:name) { nil }

      it { is_expected.to be_nil }
    end

    context 'with a name starting with a digit' do
      let(:name) { '1foo' }

      it { is_expected.to be_nil }
    end

    context 'with a name containing spaces' do
      let(:name) { 'foo bar' }

      it { is_expected.to be_nil }
    end

    context 'with an empty string' do
      let(:name) { '' }

      it { is_expected.to be_nil }
    end
  end

  describe 'where each box sits in the pattern' do
    def spans(pattern)
      svg = described_class.new(regular_expression: pattern).generate
      svg.scan(/data-te="(\d+)" data-ts="(\d+)"|data-ts="(\d+)" data-te="(\d+)"/).map do |a, b, c, d|
        [(b || c).to_i, (a || d).to_i]
      end
    end

    it 'marks a box with the offsets of the part of the pattern it draws' do
      expect(spans('(a|bc)d')).to include([0, 7], [0, 6], [1, 2], [3, 5], [6, 7])
    end

    it 'covers a quantifier with the box that repeats' do
      expect(spans('ab+c')).to include([1, 3])
    end

    it 'gives a run of merged literals the span of the whole run' do
      expect(spans('abc\\d')).to include([0, 3])
    end
  end
end
