require 'rails_helper'

RSpec.describe RegularExpression::RedosVerification do
  def verify(regular_expression, attack_string, options: nil)
    described_class.new(regular_expression:, options:, attack_string:).tap(&:run)
  end

  it 'reports the time of an attack that Ruby handles quickly' do
    result = verify('^(a|a)*$', "#{'a' * 32}!")

    expect(result.status).to eq(:completed)
    expect(result.elapsed_ms).to be < 1000
    expect(result.length).to eq(33)
  end

  it 'reports a timeout for an attack that Ruby cannot finish' do
    result = verify('^(a|a?)+\\1$', "#{'a' * 40}!")

    expect(result.status).to eq(:timed_out)
    expect(result.elapsed_ms).to be_nil
  end

  it 'applies the options' do
    # The trailing "(" is only a comment in extended mode.
    expect(verify('a # (', 'a', options: 'x').status).to eq(:completed)
    expect(verify('a # (', 'a').status).to eq(:invalid)
  end

  it 'rejects a pattern Ruby cannot compile' do
    expect(verify('(', 'a').status).to eq(:invalid)
  end

  it 'rejects a missing pattern or attack string' do
    expect(verify('', 'a').status).to eq(:invalid)
    expect(verify('a', nil).status).to eq(:invalid)
  end

  it 'rejects an attack string that is too long' do
    expect(verify('a', 'a' * (described_class::MAX_LENGTH + 1)).status).to eq(:invalid)
  end
end
