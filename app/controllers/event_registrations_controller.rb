# frozen_string_literal: true

# The public registration form for an event: /events/:event_id/register.
# No account needed. Signed-in members are pre-filled and linked.
class EventRegistrationsController < ApplicationController
  skip_before_action :authenticate_user!
  before_action :set_event
  before_action :verify_turnstile, only: :create, unless: :user_signed_in?
  rate_limit to: 10, within: 10.minutes, only: :create

  # GET /events/:event_id/register
  def new
    @registration = @event.registrations.new(name: current_user&.name, email: current_user&.email)
  end

  # POST /events/:event_id/register
  def create
    @registration, outcome = EventRegistration.register(@event, registration_params, user: current_user)
    return render(:new, status: :unprocessable_content) if outcome == :invalid

    email = outcome == :pending ? :confirm_email : :confirmation
    EventRegistrationMailer.deliver_safely(EventRegistrationMailer.with(registration: @registration).public_send(email))
    # Guests get the same message whatever happened, so the form doesn't
    # reveal who has registered
    notice = user_signed_in? ? :registered : :check_email
    redirect_to event_path(@event), notice: t("event_registrations.flash.#{notice}", email: @registration.email)
  end

  private

  # Drafts only for the people who can edit them
  def set_event
    @event = Event.find_by!(slug: params[:event_id])
    raise ActiveRecord::RecordNotFound unless @event.status == 'published' || can?(:update, @event)
  end

  def registration_params
    permitted = params.expect(event_registration: %i[name email consent future_events_opt_in])
    permitted[:email] = current_user.email if user_signed_in? # members register as themselves
    permitted
  end

  def verify_turnstile
    return if TurnstileVerifier.new(params['cf-turnstile-response'], request.remote_ip).verify

    @registration = @event.registrations.new(registration_params)
    flash.now[:alert] = t('event_registrations.flash.turnstile_failed')
    render :new, status: :unprocessable_content
  end
end
