# frozen_string_literal: true

# A short practical message (venue change, what to bring) to everyone
# registered for an event, sent before it ends. Organization admins only
# (Ability: :message_attendees). Kept few on purpose: see MAX_PER_EVENT.
class EventMessage < ApplicationRecord
  MAX_PER_EVENT = 2

  belongs_to :event
  belongs_to :sender, class_name: 'User', optional: true # nil once their account is deleted

  normalizes :subject, with: ->(subject) { subject.squish }

  validates :subject, presence: true, length: { maximum: 120 }
  validates :body, presence: true, length: { maximum: 2000 }
  validate :event_can_be_messaged, on: :create

  # Why no (more) messages can be sent for the event, or nil
  def self.blocked_reason(event)
    return :not_published unless event.status == 'published'
    return :event_over if event.end_datetime <= Time.current
    return :limit_reached if where(event:).count >= MAX_PER_EVENT

    :nobody_registered if event.registered_count.zero?
  end

  # Saves the message and queues its delivery together. Locks the event, so
  # two admins sending at once can't go over the limit. Falsy if invalid.
  def deliver_to_attendees!
    event.with_lock { save && DeliverEventMessageJob.perform_later(self) }
  end

  # One email per attendee, queued in one transaction with the mark that it was done
  def queue_emails!
    with_lock do
      next if queued_at

      jobs = event.registrations.active.with_details.map { |registration| SendEventMessageJob.new(self, registration) }
      ActiveJob.perform_all_later(jobs)
      update!(queued_at: Time.current, recipients_count: jobs.size)
    end
  end

  private

  def event_can_be_messaged
    reason = event && self.class.blocked_reason(event)
    errors.add(:base, reason) if reason
  end
end
