# frozen_string_literal: true

class ApplicationMailer < ActionMailer::Base
  default from: 'no-reply@rubycommunity.africa'
  layout 'mailer'

  # Sends an email right away and never raises. There is no job queue in
  # production (the default :async adapter loses queued mail on restart), so
  # mail is sent inline. A provider failure is logged and reported to Sentry
  # instead of failing the request. Returns true when the email went out.
  def self.deliver_safely(delivery)
    delivery.deliver_now
    true
  rescue StandardError => e
    Rails.logger.error("#{name} email failed: #{e.class}: #{e.message}")
    Sentry.capture_exception(e, extra: { mailer: name }) if Sentry.initialized?
    false
  end
end
