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

      expect(result).to include(matched: true, truncated: false, matches: [[[0, 3], [0, 2]]])
    end

    it 'finds every match, the way scan does' do
      result = trace('\d+', 'a1 b22 c333')

      expect(result[:matches].map(&:first)).to eq([[1, 2], [4, 6], [8, 11]])
    end

    it 'goes on one character after an empty match, the way scan does' do
      result = trace('a*', 'baac')

      expect(result[:matches].map(&:first)).to eq([[0, 0], [1, 3], [3, 3], [4, 4]])
    end

    it 'ends each match with a step of its own' do
      done = trace('\d+', 'a1 b22')[:steps].select { |step| step[4] == 'done' }

      expect(done).to eq([[1, 2, 0, 0, 'done', 'end', 'match:1'], [4, 6, 0, 0, 'done', 'end', 'match:2']])
    end

    it 'keeps the tries after the last match, as they are how the engine knows there is no other' do
      steps = trace('a', 'ab ccc')[:steps]
      after = steps.drop_while { |step| step[4] != 'done' }.drop(1)

      expect(after.map(&:first).uniq).to eq([1, 2, 3, 4, 5, 6])
      expect(after.map { |step| step[4] }.uniq).to eq(%w[try fail])
    end

    it 'keeps every failed try when nothing matched' do
      steps = trace('a', 'bcd')[:steps]

      expect(steps.map(&:first).uniq).to eq([0, 1, 2, 3])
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
      steps = trace('^a[b]\\b', 'ab')[:steps].first(6)

      expect(steps.map { |step| step[4..5] }).to eq(
        [%w[try seq], %w[ok bol], %w[ok lit], %w[ok set], %w[ok wordb], %w[done end]]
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

    # Ruby reads ß as ss under /i, which a character at a time cannot judge.
    [%w[ss ß], %w[ß ss], %w[(?i)ss ß], %w[(\w)\1 ßss]].each do |pattern, string|
      it "declines /#{pattern}/ on #{string} when case folding turns one character into several" do
        options = pattern.start_with?('(?i)') ? nil : 'i'

        expect(trace(pattern, string, options:)).to include(reason: 'unsupported', feature: 'multi-character case folding')
      end
    end

    it 'still replays ß when case is not ignored' do
      expect(trace('ß', 'ß ss')[:matches].map(&:first)).to eq([[0, 1]])
    end

    it 'reports a pattern Ruby cannot read as invalid' do
      expect(trace('(', 'a')).to include(reason: 'invalid')
    end
  end

  # The matcher is for showing steps, so what it matches has to be what Ruby matches.
  describe 'agreeing with Regexp' do
    let(:strings) { ['', 'a', 'abc', 'aab', 'abab', 'a1 b2', 'あaあ', "ab\nab", 'cccab', 'AbC', 'aaaa', "b\n", '<a><b>x</b>', "a \t b", '😀a', "e\u0301x", 'aabbcd 12px 7em'] }

    patterns = [
      'a', 'abc', '(a|ab)c', 'a*', 'a+?', 'a{2,3}', '(a+)+b', '^a', 'b$', '\\Aa', 'c\\z', 'c\\Z', '\\bab', '\\Bb',
      '[a-c]+', '[^a]', '\\d', '\\w+', '\\s', '.', '\\p{Alpha}+', '[[:upper:]]', '\\h', '(?:a|b)+', '(?<x>a)\\k<x>',
      '(a)\\1', '(a)?b', 'a(?=b)', 'a(?!c)', '(?>a+)b', 'a++b', 'a*+a', '(a|b)*c', '(?i)ab', '(?i:a)b', 'a|b|c',
      '(a*)*', '(a|)+', 'あ+', 'x*', '()', '(a)(b)?(c)',
      '<.+?>', '(\\w)\\1', '\\d+(?=px)', 'a(?!b)', '[a-c&&[^b]]+', '[[:alpha:]]+', '\\s+', '\\bab\\b', '(?:a|b)+?c',
      '\\p{Hiragana}+', '(ab)+c', '(?<y>a)(?<m>b)?', 'a{2,}', '(a|b)*+c', '.+', '^\\w+$'
    ]

    patterns.each do |pattern|
      [nil, 'i', 'm', 'x'].each do |options|
        it "matches /#{pattern}/#{options} the way Regexp does" do
          regexp = Regexp.new(pattern, RegularExpression.regexp_options(options))

          strings.each do |string|
            result = trace(pattern, string, options:)
            expected = string.to_enum(:scan, regexp).map do
              match = Regexp.last_match
              match.size.times.map { |i| match.begin(i) && [match.begin(i), match.end(i)] }
            end

            expect(result[:matches]).to eq(expected), "on #{string.inspect}"
          end
        end
      end
    end
  end
end
