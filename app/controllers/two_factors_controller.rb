# frozen_string_literal: true

# Set up and manage two-step sign-in: /two_factor
class TwoFactorsController < ApplicationController
  # Setting it up is how organization admins get past the check. If it's set up
  # already, these go to the page below, which asks for the code first.
  skip_before_action :require_two_factor, only: %i[new create]
  before_action :no_store
  before_action -> { redirect_to two_factor_path }, only: %i[new create], if: -> { current_user.two_factor_enabled? }
  before_action -> { redirect_to new_two_factor_path }, except: %i[new create], unless: -> { current_user.two_factor_enabled? }
  before_action -> { @credential = TwoFactorCredential.for_setup(current_user) }

  def show; end

  def new; end

  def create
    @codes = @credential.enable!(params[:code])
    return wrong_code(:new) unless @codes

    two_factor_session.pass!
    notify(:enabled)
    @continue_path = two_factor_return_path
    render :backup_codes
  end

  # Replaces them
  def backup_codes
    return wrong_code(:show) unless @credential.verify(params[:code])

    @codes = @credential.replace_backup_codes!
    @continue_path = two_factor_path
  end

  # Turns it off. Organization admins set it up again right away, such as with
  # a new phone.
  def destroy
    return wrong_code(:show) unless @credential.verify(params[:code])

    @credential.destroy!
    notify(:disabled)
    redirect_to current_user.two_factor_mandatory? ? new_two_factor_path : edit_user_registration_path, notice: t('two_factor.turned_off')
  end

  private

  def wrong_code(page)
    flash.now[:alert] = two_factor_error(@credential)
    render page, status: :unprocessable_content
  end

  def notify(change)
    SecurityMailer.deliver_safely(SecurityMailer.with(user: current_user, change:).two_factor_changed)
  end
end
