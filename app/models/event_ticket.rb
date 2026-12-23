# frozen_string_literal: true

# A ticket sold on ticketing.rubycommunity.africa, attached to its holder's
# registration. Created and changed by TicketingUpdate and TicketImport only.
class EventTicket < ApplicationRecord
  belongs_to :event
  belongs_to :registration, class_name: 'EventRegistration', foreign_key: :event_registration_id, optional: true, inverse_of: :tickets

  scope :active, -> { where(cancelled_at: nil) }

  # Give it to whoever has this email: their registration for the event, made
  # if needed. The previous holder's is cancelled if this was their only ticket.
  def assign_to!(name:, email:, future_events_opt_in: false)
    previous = registration
    holder = event.registrations.find_or_initialize_by(email: EventRegistration.normalize_value_for(:email, email))
    holder.register_with_ticket!(name:, future_events_opt_in:)
    update!(registration: holder, cancelled_at: nil)
    previous.cancel_without_tickets! if previous && previous != holder
  end

  def cancel!(time)
    update!(cancelled_at: time)
    registration&.cancel_without_tickets!
  end
end
