# frozen_string_literal: true

# Queues a message's emails, one job per attendee
class DeliverEventMessageJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(message)
    message.queue_emails!
  end
end
