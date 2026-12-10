# frozen_string_literal: true

class EventRegistrationMailer < ApplicationMailer
  helper :event_times

  # Sent on registering (and again if they register with the same email),
  # with a calendar file and a link to view or cancel
  def confirmation
    @registration = params[:registration]
    @event = @registration.event
    @manage_url = attendee_registration_url(@registration.generate_token_for(:manage))
    @event_url = event_url(@event)

    calendar = EventCalendar.new(@event, url: @event_url)
    attachments[calendar.filename] = { mime_type: 'text/calendar', content: calendar.to_ics }

    mail(to: @registration.email, subject: t('event_registration_mailer.confirmation.subject', event: @event.title))
  end
end
