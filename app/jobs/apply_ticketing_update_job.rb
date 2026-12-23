# frozen_string_literal: true

# Applies a change sent by the ticketing site's webhook
class ApplyTicketingUpdateJob < ApplicationJob
  queue_as :default
  self.log_arguments = false # they hold people's details
  retry_on StandardError, wait: :polynomially_longer, attempts: 8
  discard_on ActiveJob::DeserializationError # the event was deleted

  def perform(event, attributes)
    TicketingUpdate.new(attributes).apply_to(event)
  end
end
