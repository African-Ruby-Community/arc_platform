# frozen_string_literal: true

# Sends one guest their invite, trying again if the email provider is down
class SendAccountInviteJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: :polynomially_longer, attempts: 8
  discard_on ActiveJob::DeserializationError # the registration is gone

  def perform(registration)
    # They may have signed up, cancelled or been cleaned up since
    return unless registration.awaiting_account?

    I18n.with_locale(registration.locale || I18n.default_locale) do
      EventRegistrationMailer.with(registration:).account_invite.deliver_now
    end
  end
end
