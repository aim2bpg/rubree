class RedosVerificationsController < ApplicationController
  def create
    verification = RegularExpression::RedosVerification.new(params.permit(:regular_expression, :options, :attack_string))
    verification.run

    render json: { status: verification.status, elapsed_ms: verification.elapsed_ms, length: verification.length },
           status: verification.status == :invalid ? :unprocessable_content : :ok
  end
end
