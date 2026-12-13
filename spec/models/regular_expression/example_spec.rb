require 'rails_helper'

RSpec.describe RegularExpression::Example do
  describe 'built-in examples' do
    %i[en ja].each do |locale|
      it "says what Ruby actually does (#{locale})" do
        wrong = I18n.with_locale(locale) { described_class.categories.values.flat_map { _1[:examples] } }.reject do |example|
          regex = RegularExpression.new(regular_expression: example[:pattern].to_s, test_string: example[:test].to_s, options: example[:options].to_s)
          example[:result].blank? || example[:result] == (regex.valid? && regex.match_success ? 'match' : 'no-match')
        end

        expect(wrong.map { _1[:pattern] }).to eq([])
      end
    end
  end

  describe '.categories' do
    it 'returns a hash of categories with examples' do
      cats = described_class.categories
      expect(cats).to be_a(Hash)
      expect(cats).not_to be_empty

      key, data = cats.first
      expect(data).to include(:short, :description, :examples)
      expect(data[:examples]).to be_an(Array)
      ex = data[:examples].first
      expect(ex).to be_a(Hash)
      expect(ex).to include(:pattern, :test)
    end

    it 'provides example_categories as an alias' do
      expect(described_class).to respond_to(:example_categories)
      expect(described_class.example_categories).to eq(described_class.categories)
    end
  end
end
