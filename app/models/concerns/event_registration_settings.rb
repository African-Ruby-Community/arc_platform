# frozen_string_literal: true

# Attendee registration on an event: on or off, an optional window and
# capacity. The registrations themselves are EventRegistration records.
module EventRegistrationSettings
  extend ActiveSupport::Concern

  REGISTRATION_TIMES = %i[registration_opens_at registration_closes_at].freeze
  # Set by organizers on the event form
  FORM_ATTRIBUTES = (%i[registration_enabled registration_capacity registration_intro] + REGISTRATION_TIMES).freeze

  included do
    has_many :registrations, class_name: 'EventRegistration', dependent: :destroy, inverse_of: :event
    has_many :tickets, class_name: 'EventTicket', dependent: :destroy, inverse_of: :event

    validates :registration_capacity, numericality: { only_integer: true, greater_than: 0, allow_nil: true }
    validate :registration_window_is_valid
  end

  # Open now: turned on, published, inside the window, and before the event ends
  def registration_open?(at = Time.current)
    registration_state(at) == :open
  end

  # :off, :tickets_only, :not_yet_open, :closed or :open (a full event is still :open: the
  # form explains it is full)
  def registration_state(at = Time.current)
    return :off unless registration_enabled? && status == 'published'
    # Paid events: tickets sold on the ticketing site make the registrations
    return :tickets_only if payment_status == 'paid' && end_datetime > at
    return :not_yet_open if registration_opens_at && at < registration_opens_at
    return :closed if (registration_closes_at && at > registration_closes_at) || end_datetime <= at

    :open
  end

  def registered_count
    registrations.active.count
  end

  # nil when there's no capacity. The capacity is for the form on this site:
  # tickets have their own on the ticketing site.
  def spots_left
    [registration_capacity - registrations.active.without_ticket.count, 0].max if registration_capacity
  end

  def registration_full?
    spots_left&.zero? || false
  end

  private

  def registration_window_is_valid
    if registration_opens_at && registration_closes_at && registration_closes_at <= registration_opens_at
      errors.add(:registration_closes_at, :registration_after_opens)
    end
    return unless registration_closes_at && end_datetime && registration_closes_at > end_datetime

    errors.add(:registration_closes_at, :registration_before_event_ends)
  end
end
