# frozen_string_literal: true

# Tells an event's attendees that its materials are available: members get the
# notice, and guests their one invite to create an account, which they need to
# see the materials. Safe to run again: each person is marked when queued.
class AnnounceEventMaterialsJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(event)
    event.registrations.active.with_details.find_each do |registration|
      registration.announce_materials!
    rescue StandardError => e
      Rails.logger.error("Materials not announced to registration #{registration.id}: #{e.class}")
      Sentry.capture_exception(e, extra: { registration_id: registration.id }) if Sentry.initialized?
    end
  end
end
