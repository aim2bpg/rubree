require 'rails_helper'

RSpec.describe "RedosVerifications" do
  it "runs the attack string and returns the result as JSON" do
    post redos_verification_path, params: { regular_expression: '^(a|a)*$', options: '', attack_string: 'aaaa!' }, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('status' => 'completed', 'length' => 5)
    expect(response.parsed_body['elapsed_ms']).to be_a(Numeric)
  end

  it "answers with 422 when there is nothing to run" do
    post redos_verification_path, params: { regular_expression: '(', attack_string: 'a' }, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body).to include('status' => 'invalid')
  end
end
