# frozen_string_literal: true

# Webhook deliveries already accepted (X-ARC-Delivery ids). The ticketing site
# retries for less than a day; the ids are kept longer, to be safe.
class TicketingDelivery < ApplicationRecord
  KEPT_FOR = 30.days

  scope :old, -> { where(created_at: ...KEPT_FOR.ago) }

  # Runs the block the first time only. Both are saved or neither, so if
  # queueing the work fails, the next try isn't mistaken for a repeat.
  # Returns whether it was the first time.
  def self.once(delivery_id)
    transaction do
      first = insert({ delivery_id: }, unique_by: :delivery_id).any? # rubocop:disable Rails/SkipsModelValidations -- atomic
      yield if first
      first
    end
  end
end
