# frozen_string_literal: true

# View, confirm or cancel a registration from the link in our emails, no
# sign-in needed: /registrations/:token. Confirming is a button, not the link
# itself, so email scanners that open links don't confirm for the person.
class ManageRegistrationsController < ApplicationController
  skip_before_action :authenticate_user!
  before_action :set_registration

  # GET /registrations/:token
  def show
    @event = @registration.event
  end

  # PATCH /registrations/:token/confirm
  # Only pending registrations: a cancelled one is registered again from the
  # form. The opt-in is the one on this page, unticked if not sent.
  def confirm
    path = attendee_registration_path(params[:token])
    return redirect_to(path) unless @registration.pending?

    opt_in = ActiveModel::Type::Boolean.new.cast(params[:future_events_opt_in]) || false
    return redirect_to(path, alert: @registration.errors.full_messages.to_sentence) unless @registration.confirm!(future_events_opt_in: opt_in)

    EventRegistrationMailer.deliver_safely(EventRegistrationMailer.with(registration: @registration).confirmation)
    redirect_to path, notice: t('event_registrations.manage.confirmed_notice')
  end

  # PATCH /registrations/:token/cancel (also "this wasn't me" on a pending one)
  def cancel
    @registration.cancel! unless @registration.cancelled?
    redirect_to attendee_registration_path(params[:token]), notice: t('event_registrations.manage.cancelled_notice')
  end

  private

  def set_registration
    @registration = EventRegistration.find_by_token_for(:manage, params[:token])
    raise ActiveRecord::RecordNotFound unless @registration&.link_valid?
  end
end
