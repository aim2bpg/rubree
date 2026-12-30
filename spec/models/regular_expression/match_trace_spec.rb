require 'rails_helper'

RSpec.describe RegularExpression::MatchTrace do
  def trace(pattern, string, options: nil)
    described_class.new(pattern:, string:, options:).result
  end

  def kinds(result)
    result[:steps].map { |step| step[4] }
  end

  describe 'the result' do
    it 'finds the span of the match and of each group' do
      result = trace('(a|ab)c', 'abc')

      expect(result).to include(matched: true, truncated: false, groups: [[0, 3], [0, 2]])
    end

    it 'reports no match with every start tried' do
      result = trace('zzz', 'abc')

      expect(result[:matched]).to be(false)
      expect(result[:steps].map(&:first).uniq).to eq([0, 1, 2, 3])
    end
  end

  describe 'the steps' do
    it 'records the part of the pattern each step is about' do
      steps = trace('ab+c', 'abbc')[:steps]

      expect(steps.first).to eq([0, 0, 0, 4, 'try', 'seq', 'start'])
      expect(steps).to include([0, 1, 0, 1, 'ok', 'lit', nil], [0, 2, 1, 3, 'try', 'quant', 'repeat:2'])
    end

    it 'gives a character, a set and an anchor one step each, not a try and a result' do
      steps = trace('^a[b]\\b', 'ab')[:steps]

      expect(steps.map { |step| step[4..5] }).to eq(
        [%w[try seq], %w[ok bol], %w[ok lit], %w[ok set], %w[ok wordb]]
      )
    end

    it 'puts the position after the step on a step that succeeded' do
      steps = trace('ab', 'ab')[:steps]

      expect(steps).to include([0, 1, 0, 1, 'ok', 'lit', nil], [0, 2, 1, 2, 'ok', 'lit', nil])
    end

    it 'goes back to the other branch of an alternation' do
      steps = trace('(a|ab)c', 'abc')[:steps]

      expect(steps).to include([0, 1, 1, 2, 'back', 'lit', nil], [0, 0, 3, 5, 'try', 'seq', 'branch:2'])
    end

    it 'shows greedy repeats giving characters back' do
      expect(kinds(trace('a+ab', 'aaab'))).to include('back')
    end

    it 'leaves a lazy repeat before repeating' do
      steps = trace('a+?b', 'aab')[:steps]

      expect(steps.map(&:last)).to include('leave:1', 'repeat:2')
    end

    it 'counts the characters, not the bytes' do
      steps = trace('あい', 'あい')[:steps]

      expect(steps).to include([0, 2, 1, 2, 'ok', 'lit', nil])
    end

    it 'stops at the limit and says so' do
      result = trace('(a*)*b', 'a' * 30)

      expect(result[:truncated]).to be(true)
      expect(result[:steps].size).to eq(described_class::MAX_STEPS)
    end
  end

  describe 'what it does not trace' do
    it 'declines a test string that is too long' do
      result = trace('a', 'a' * (described_class::MAX_STRING_LENGTH + 1))

      expect(result).to include(reason: 'too_long', steps: [])
    end

    {
      '(?<!a)b' => 'lookbehind',
      'a\\Kb' => '\\K',
      '\\Ga' => '\\G',
      '\\R' => '\\R',
      '\\X' => '\\X',
      '(a)\\g<1>' => 'subexpression call',
      '(a)\\k<-1>' => 'relative backreference',
      '(?<n>a)(?(<n>)b|c)' => 'conditional',
      '(?~ab)' => 'absence operator'
    }.each do |pattern, feature|
      it "names #{feature} as unsupported" do
        expect(trace(pattern, 'ab')).to include(reason: 'unsupported', feature:, steps: [])
      end
    end

    it 'reports a pattern Ruby cannot read as invalid' do
      expect(trace('(', 'a')).to include(reason: 'invalid')
    end
  end

  # The matcher is for showing steps, so what it matches has to be what Ruby matches.
  describe 'agreeing with Regexp' do
    let(:strings) { ['', 'a', 'abc', 'aab', 'abab', 'a1 b2', 'あaあ', "ab\nab", 'cccab', 'AbC', 'aaaa', "b\n"] }

    patterns = [
      'a', 'abc', '(a|ab)c', 'a*', 'a+?', 'a{2,3}', '(a+)+b', '^a', 'b$', '\\Aa', 'c\\z', 'c\\Z', '\\bab', '\\Bb',
      '[a-c]+', '[^a]', '\\d', '\\w+', '\\s', '.', '\\p{Alpha}+', '[[:upper:]]', '\\h', '(?:a|b)+', '(?<x>a)\\k<x>',
      '(a)\\1', '(a)?b', 'a(?=b)', 'a(?!c)', '(?>a+)b', 'a++b', 'a*+a', '(a|b)*c', '(?i)ab', '(?i:a)b', 'a|b|c',
      '(a*)*', '(a|)+', 'あ+', 'x*', '()', '(a)(b)?(c)'
    ]

    patterns.each do |pattern|
      [nil, 'i', 'm', 'x'].each do |options|
        it "matches /#{pattern}/#{options} the way Regexp does" do
          regexp = Regexp.new(pattern, RegularExpression.regexp_options(options))

          strings.each do |string|
            result = trace(pattern, string, options:)
            match = regexp.match(string)
            expected = match && match.size.times.map { |i| match.begin(i) && [match.begin(i), match.end(i)] }

            expect(result[:matched] ? result[:groups] : nil).to eq(expected), "on #{string.inspect}"
          end
        end
      end
    end
  end
end
