# frozen_string_literal: true

# Emails one attendee that the materials are available, trying again if the
# email provider is down
class SendMaterialsNoticeJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: :polynomially_longer, attempts: 8
  discard_on ActiveJob::DeserializationError

  def perform(registration)
    return unless registration.registered? && registration.user_id && registration.event.materials.exists?

    I18n.with_locale(registration.locale || I18n.default_locale) do
      EventRegistrationMailer.with(registration:).materials_available.deliver_now
    end
  end
end
