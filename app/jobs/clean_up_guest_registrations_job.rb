# frozen_string_literal: true

# Daily (config/recurring.yml): deletes guests' details a few weeks after
# their event. See GuestRegistrationCleanup for the rules. Failed jobs, which
# can hold people's details too, are kept only long enough to try them again.
class CleanUpGuestRegistrationsJob < ApplicationJob
  FAILED_JOBS_KEPT_FOR = 1.week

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
    SolidQueue::FailedExecution.where(created_at: ..FAILED_JOBS_KEPT_FOR.ago).discard_all_in_batches
  end
end
