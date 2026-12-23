# frozen_string_literal: true

# Daily (config/recurring.yml): deletes guests' details a few weeks after
# their event. See GuestRegistrationCleanup for the rules.
class CleanUpGuestRegistrationsJob < ApplicationJob
  queue_as :default

  # One bad record doesn't keep the others' details: it's reported, and tried
  # again the next day
  def perform
    EventRegistration.due_for_cleanup.find_each do |registration|
      registration.clean_up!
    rescue StandardError => e
      Rails.logger.error("Guest registration #{registration.id} not cleaned up: #{e.class}")
      Sentry.capture_exception(e, extra: { registration_id: registration.id }) if Sentry.initialized?
    end
    TicketingDelivery.old.delete_all
  end
end
