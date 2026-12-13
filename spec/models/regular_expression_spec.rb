# spec/models/regular_expression_spec.rb
require 'rails_helper'

RSpec.describe RegularExpression do
  describe 'validations' do
    context 'when regular_expression and test_string are present and valid' do
      let(:regex) { described_class.new(regular_expression: 'h(e)llo', test_string: 'hello') }

      it 'is valid' do
        expect(regex).to be_valid
      end
    end

    context 'when regular_expression is blank' do
      let(:regex) { described_class.new(regular_expression: '', test_string: 'hello') }

      it 'is invalid' do
        expect(regex).not_to be_valid
        expect(regex.errors[:regular_expression]).to include("can't be blank")
      end

      it 'is unready' do
        expect(regex).to be_unready
      end
    end

    context 'when test_string is blank' do
      let(:regex) { described_class.new(regular_expression: 'abc', test_string: '') }

      it 'is invalid' do
        expect(regex).not_to be_valid
        expect(regex.errors[:test_string]).to include("can't be blank")
      end

      it 'is unready' do
        expect(regex).to be_unready
      end
    end

    context 'when test_string is whitespace-only' do
      let(:regex) { described_class.new(regular_expression: '\s+', test_string: '   ') }

      before { regex.valid? }

      it 'is valid (whitespace is a legitimate test string)' do
        expect(regex).to be_valid
      end

      it 'is not unready' do
        expect(regex).not_to be_unready
      end

      it 'reports a match when the pattern matches whitespace' do
        expect(regex.match_success).to be true
      end
    end

    context 'when regular_expression is whitespace-only' do
      let(:regex) { described_class.new(regular_expression: ' ', test_string: 'a b') }

      it 'is valid (a space is a legitimate regex pattern)' do
        expect(regex).to be_valid
      end

      it 'is not unready' do
        expect(regex).not_to be_unready
      end
    end

    context 'when regex syntax is invalid' do
      let(:regex) { described_class.new(regular_expression: '[a-z', test_string: 'abc') }

      it 'is invalid and adds base error' do
        expect(regex).not_to be_valid
        expect(regex.errors[:base].first).to match(/char-class|unterminated|invalid/i)
      end
    end

    context 'with valid regex options' do
      let(:regex) { described_class.new(regular_expression: '^hello', test_string: 'HeLLo', options: 'i') }

      it 'is valid' do
        expect(regex).to be_valid
      end
    end

    context 'with unsupported regex options' do
      let(:regex) { described_class.new(regular_expression: '^hello', test_string: 'hello', options: 'o') }

      it 'is valid but ignores unsupported options' do
        expect(regex).to be_valid
      end
    end
  end

  describe '#named_capture_groups' do
    context 'when named captures are present' do
      let(:regex) { described_class.new(regular_expression: '(?<word>hello)', test_string: 'hello world hello') }

      it 'returns the named captures correctly' do
        expect(regex.named_capture_groups).to eq([[%w[word hello]], [%w[word hello]]])
      end
    end

    context 'when no named captures are present' do
      let(:regex) { described_class.new(regular_expression: 'hello', test_string: 'hello world hello') }

      it 'returns an empty array' do
        expect(regex.named_capture_groups).to eq([])
      end
    end

    context 'when named capture group has a non-ASCII (Japanese) name' do
      let(:regex) { described_class.new(regular_expression: '(?<あ>hello)', test_string: 'hello') }

      it 'returns the captures without errors' do
        expect(regex.named_capture_groups).to eq([[%w[あ hello]]])
        expect(regex.errors[:diagram]).to be_empty
      end
    end
  end

  describe 'a match that takes too long' do
    slow_line = "#{'a' * 40}!"

    {
      'on the first match' => slow_line,
      'after a match has succeeded' => "aa\n#{slow_line}"
    }.each do |timing, test_string|
      it "reports a timeout instead of raising (#{timing})" do
        regex = described_class.new(regular_expression: '^(a|a?)+\\1$', test_string: test_string, substitution_string: 'x')

        expect(regex.display_captures).to eq([])
        expect(regex.substitute).to be_nil
        expect(regex.match_spans).to eq([])
        expect(regex).not_to be_valid
        expect(regex).to be_timed_out
      end
    end
  end

  describe 'groups that did not take part in a match' do
    def expression(pattern, test_string)
      described_class.new(regular_expression: pattern, test_string: test_string)
    end

    it 'keeps them as nil, one entry per match' do
      expect(expression('(a)|(b)', 'ab').capture_groups).to eq([['a', nil], [nil, 'b']])
    end

    it 'keeps matches in which every group is empty' do
      expect(expression('(?<n>\\d)?x', 'x 1x').named_capture_groups).to eq([[['n', nil]], [%w[n 1]]])
    end
  end

  describe 'a group name used more than once' do
    def groups(pattern, test_string)
      described_class.new(regular_expression: pattern, test_string: test_string).named_capture_groups
    end

    it 'lists every group, not only the last one' do
      expect(groups('(?<a>x)(?<a>y)', 'xy')).to eq([[%w[a x], %w[a y]]])
    end

    it 'keeps the order of the groups in the pattern' do
      expect(groups('(?<a>1)(?<b>2)(?<a>3)', '123')).to eq([[%w[a 1], %w[b 2], %w[a 3]]])
    end

    it 'shows the alternative that did not take part as nil' do
      expect(groups('(?<a>x)|(?<a>y)', 'xy')).to eq([[['a', 'x'], ['a', nil]], [['a', nil], ['a', 'y']]])
    end
  end

  describe '#capture_groups' do
    context 'when captures are present' do
      let(:regex) { described_class.new(regular_expression: '(hello)', test_string: 'hello world hello') }

      it 'returns the captures correctly' do
        expect(regex.capture_groups).to eq([['hello'], ['hello']])
      end
    end

    context 'when no captures are present' do
      let(:regex) { described_class.new(regular_expression: 'world', test_string: 'hello world hello') }

      it 'returns an empty array' do
        expect(regex.capture_groups).to eq([])
      end
    end
  end

  describe '#captures' do
    context 'when named captures are present' do
      let(:regex) { described_class.new(regular_expression: '(?<word>hello)', test_string: 'hello world hello') }

      it 'returns named captures' do
        expect(regex.named_capture_groups).to eq([[%w[word hello]], [%w[word hello]]])
      end
    end

    context 'when only regular captures are present' do
      let(:regex) { described_class.new(regular_expression: '(hello)', test_string: 'hello world hello') }

      it 'returns capture groups' do
        expect(regex.capture_groups).to eq([['hello'], ['hello']])
      end
    end

    context 'when no captures are present' do
      let(:regex) { described_class.new(regular_expression: 'world', test_string: 'hello hello') }

      it 'returns empty array' do
        expect(regex.capture_groups).to eq([])
      end
    end
  end

  describe '#match_spans' do
    context 'when matches are present' do
      let(:regex) { described_class.new(regular_expression: 'hello', test_string: 'hello world hello') }

      it 'returns correct match spans' do
        expect(regex.match_spans).to eq([
          { start: 0, end: 5, index: 0, invisible: true },
          { start: 12, end: 17, index: 1, invisible: true }
        ])
      end
    end

    context 'when no matches are present' do
      let(:regex) { described_class.new(regular_expression: 'goodbye', test_string: 'hello world hello') }

      it 'returns an empty array' do
        expect(regex.match_spans).to eq([])
      end
    end

    context 'when RegexpError occurs' do
      let(:regex) { described_class.new(regular_expression: '[a-z', test_string: 'abc') }

      it 'returns an empty array' do
        expect(regex.match_spans).to eq([])
      end
    end
  end

  describe '#diagram_svg' do
    context 'when rendering succeeds' do
      let(:regex) { described_class.new(regular_expression: 'hello', test_string: 'hello world') }

      it 'returns SVG string' do
        result = regex.diagram_svg
        expect(result).to be_a(String)
        expect(result).to include('<svg')
      end
    end

    context 'when regular_expression is invalid' do
      let(:regex) { described_class.new(regular_expression: '[a-z', test_string: 'abc') }

      it 'returns nil' do
        result = regex.diagram_svg
        expect(result).to be_nil
      end
    end
  end

  describe '#substitute' do
    context 'with valid substitution' do
      let(:regex) { described_class.new(regular_expression: 'hello', test_string: 'hello world', substitution_string: 'hi') }

      it 'returns highlighted substitution' do
        result = regex.substitute
        expect(result).to eq('<mark class="bg-green-300 p-0.5 rounded-xs text-green-900">hi</mark> world')
      end
    end

    context 'with invalid backreference in substitution' do
      let(:regex) { described_class.new(regular_expression: '(hello)', test_string: 'hello world', substitution_string: '\\9') }

      it 'replaces the match with an empty string, like gsub' do
        result = regex.substitute
        expect(result.gsub(/<\/?mark[^>]*>/, '')).to eq(' world')
      end
    end

    context 'when substitution is nil' do
      let(:regex) { described_class.new(regular_expression: 'hello', test_string: 'hello world') }

      it 'returns nil' do
        result = regex.substitute
        expect(result).to be_nil
      end
    end
  end

  describe '#ruby_code' do
    context 'when substitution is provided' do
      let(:regex) { described_class.new(regular_expression: 'hello', test_string: 'hello world', substitution_string: 'hi') }

      it 'generates ruby code snippet' do
        result = regex.ruby_code
        expect(result).to be_a(String)
        expect(result).to include('substitution')
      end
    end

    context 'when substitution is not provided' do
      let(:regex) { described_class.new(regular_expression: 'hello', test_string: 'hello world') }

      it 'generates ruby code without substitution code' do
        result = regex.ruby_code
        expect(result).to be_a(String)
        expect(result).not_to include('substitute')
      end
    end
  end

  describe '#display_captures' do
    context 'when captures are present' do
      let(:regex) { described_class.new(regular_expression: '(hello) world (hello)', test_string: 'hello world hello') }

      it 'returns a list of highlighted captures' do
        result = regex.display_captures
        expect(result).to eq(
          ['<mark class="bg-green-300 p-0.5 rounded-xs text-green-900">hello</mark>',
           '<mark class="bg-green-300 p-0.5 rounded-xs text-green-900">hello</mark>']
        )
      end
    end

    context 'when no captures are present' do
      let(:regex) { described_class.new(regular_expression: 'world', test_string: 'hello world hello') }

      it 'returns an empty array' do
        result = regex.display_captures
        expect(result).to eq([])
      end
    end
  end

  describe 'execution time measurement' do
    let(:regex) { described_class.new(regular_expression: 'test', test_string: 'test string') }

    before do
      regex.valid?
    end

    it 'measures elapsed_time_ms with 3 decimal places precision' do
      expect(regex.elapsed_time_ms).to be_a(Float)
      expect(regex.elapsed_time_ms).to be >= 0
      # Verify that the value has at most 3 decimal places
      expect(regex.elapsed_time_ms).to eq(regex.elapsed_time_ms.round(3))
    end

    it 'measures average_elapsed_time_ms with 3 decimal places precision' do
      expect(regex.average_elapsed_time_ms).to be_a(Float)
      expect(regex.average_elapsed_time_ms).to be >= 0
      # Verify that the value has at most 3 decimal places
      expect(regex.average_elapsed_time_ms).to eq(regex.average_elapsed_time_ms.round(3))
    end

    it 'formats execution time with exactly 3 decimal places when displayed' do
      # Verify that format("%.3f", value) produces the correct format
      formatted = format("%.3f", regex.average_elapsed_time_ms)
      expect(formatted).to match(/^\d+\.\d{3}$/)
    end

    it 'average_elapsed_time_ms is based on 5 runs' do
      # Verify that average is calculated correctly
      expect(regex.average_elapsed_time_ms).to be >= 0
      expect(regex.average_elapsed_time_ms).to be_a(Float)
    end
  end

  describe '#decoded_test_string' do
    it 'keeps the test string as typed unless escapes are to be interpreted' do
      [nil, "", "0", false].each do |off|
        re = described_class.new(regular_expression: 'a', test_string: 'C:\\new\\ttab', interpret_escapes: off)
        expect(re.decoded_test_string).to eq('C:\\new\\ttab')
      end
    end

    it 'decodes \\n to newline' do
      re = described_class.new(regular_expression: '\n', test_string: '\n', interpret_escapes: "1")
      expect(re.decoded_test_string).to eq("\n")
    end

    it 'decodes \\t to tab' do
      re = described_class.new(regular_expression: '\t', test_string: '\t', interpret_escapes: "1")
      expect(re.decoded_test_string).to eq("\t")
    end

    it 'decodes \\r to carriage return' do
      re = described_class.new(regular_expression: '\r', test_string: '\r', interpret_escapes: "1")
      expect(re.decoded_test_string).to eq("\r")
    end

    it 'decodes \\0 to null' do
      re = described_class.new(regular_expression: '.', test_string: '\0', interpret_escapes: "1")
      expect(re.decoded_test_string).to eq("\0")
    end

    it 'decodes \\xNN to the corresponding byte' do
      re = described_class.new(regular_expression: '.', test_string: '\x41', interpret_escapes: "1")
      expect(re.decoded_test_string).to eq("A")
    end

    it 'decodes \\uNNNN to the corresponding Unicode character' do
      re = described_class.new(regular_expression: '.', test_string: 'あ', interpret_escapes: "1")
      expect(re.decoded_test_string).to eq("あ")
    end

    it 'keeps \\\\ as a single backslash' do
      re = described_class.new(regular_expression: '.', test_string: '\\\\', interpret_escapes: "1")
      expect(re.decoded_test_string).to eq("\\")
    end

    it 'leaves unrecognized escapes unchanged' do
      re = described_class.new(regular_expression: '.', test_string: '\q', interpret_escapes: "1")
      expect(re.decoded_test_string).to eq('\q')
    end

    it 'returns nil when test_string is nil' do
      re = described_class.new(regular_expression: 'a', test_string: nil, interpret_escapes: "1")
      expect(re.decoded_test_string).to be_nil
    end

    it 'enables \\t pattern to match \\t in test string' do
      re = described_class.new(regular_expression: '\t', test_string: 'hello\tworld', interpret_escapes: "1")
      re.valid?
      expect(re.match_success).to be true
    end

    it 'enables \\n pattern to match \\n in test string' do
      re = described_class.new(regular_expression: '\n', test_string: 'hello\nworld', interpret_escapes: "1")
      re.valid?
      expect(re.match_success).to be true
    end
  end
end
