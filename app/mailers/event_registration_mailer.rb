# frozen_string_literal: true

class EventRegistrationMailer < ApplicationMailer
  helper :event_times

  # Guests: confirm that the address is theirs. Nothing else is sent to an
  # unconfirmed address.
  def confirm_email
    set_registration
    mail(to: @registration.email, subject: t('event_registration_mailer.confirm_email.subject', event: @event.title))
  end

  # Sent once registered (and again if they register with the same email),
  # with a calendar file and a link to view or cancel
  def confirmation
    set_registration

    calendar = EventCalendar.new(@event, url: @event_url)
    attachments[calendar.filename] = { mime_type: 'text/calendar', content: calendar.to_ics }

    mail(to: @registration.email, subject: t('event_registration_mailer.confirmation.subject', event: @event.title))
  end

  # Practical information from the organizers, to everyone registered
  def organizer_message
    set_registration
    @message = params[:message]
    mail(to: @registration.contact_email, subject: t('event_registration_mailer.organizer_message.subject', event: @event.title, subject: @message.subject))
  end

  # Sent once per event, to registered attendees with an account
  def materials_available
    set_registration
    @materials_url = event_materials_url(@event)
    mail(to: @registration.contact_email, subject: t('event_registration_mailer.materials_available.subject', event: @event.title))
  end

  # Sent once, to people without an account: after the event, or when its
  # materials are shared
  def account_invite
    set_registration
    @materials = @event.materials.exists?
    @sign_up_url = new_user_registration_url(invite_token: @registration.generate_token_for(:account_invite), locale: I18n.locale)
    @weeks = EventRegistration::GUEST_DETAILS_KEPT_FOR.in_weeks.to_i
    mail(to: @registration.email, subject: t('event_registration_mailer.account_invite.subject', event: @event.title))
  end

  private

  def set_registration
    @registration = params[:registration]
    @event = @registration.event
    @manage_url = attendee_registration_url(@registration.generate_token_for(:manage))
    @event_url = event_url(@event)
  end
end
