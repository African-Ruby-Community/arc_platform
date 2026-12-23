# frozen_string_literal: true

# Emails a message to one attendee, trying again if the email provider is down
class SendEventMessageJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: :polynomially_longer, attempts: 8
  discard_on ActiveJob::DeserializationError

  # Not if they cancelled in the meantime, or it's too late to be useful
  def perform(message, registration)
    return if !registration.registered? || registration.anonymized? || message.event.end_datetime <= Time.current

    I18n.with_locale(registration.locale || I18n.default_locale) do
      EventRegistrationMailer.with(registration:, message:).organizer_message.deliver_now
    end
  end
end
