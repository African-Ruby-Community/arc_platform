# frozen_string_literal: true

# View or cancel a registration from the link in the confirmation email, no
# sign-in needed: /registrations/:token
class ManageRegistrationsController < ApplicationController
  skip_before_action :authenticate_user!
  before_action :set_registration

  # GET /registrations/:token
  def show
    @event = @registration.event
  end

  # PATCH /registrations/:token/cancel
  def cancel
    @registration.cancel! if @registration.registered?
    redirect_to attendee_registration_path(params[:token]), notice: t('event_registrations.manage.cancelled_notice')
  end

  private

  def set_registration
    @registration = EventRegistration.find_by_token_for(:manage, params[:token])
    raise ActiveRecord::RecordNotFound unless @registration
  end
end
