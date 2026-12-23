# frozen_string_literal: true

# The second step of signing in: /two_factor_challenge
class TwoFactorChallengesController < ApplicationController
  skip_before_action :require_two_factor
  before_action -> { redirect_to new_two_factor_path }, unless: -> { current_user.two_factor_enabled? }
  before_action -> { redirect_to two_factor_return_path }, if: -> { two_factor_session.passed? }
  before_action :no_store

  def show; end

  def create
    credential = current_user.two_factor_credential
    if credential.verify(params[:code])
      two_factor_session.pass!
      redirect_to two_factor_return_path, notice: t('two_factor.challenge.done', count: credential.backup_codes.size)
    else
      flash.now[:alert] = two_factor_error(credential)
      render :show, status: :unprocessable_content
    end
  end
end
