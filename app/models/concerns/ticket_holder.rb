# frozen_string_literal: true

# Registrations of people who bought a ticket on the ticketing site
module TicketHolder
  extend ActiveSupport::Concern

  included do
    has_many :tickets, class_name: 'EventTicket', dependent: :destroy, inverse_of: :registration

    scope :without_ticket, -> { where.not(id: EventTicket.active.where.not(event_registration_id: nil).select(:event_registration_id)) }
  end

  # Not limited by the form's dates or capacity: they've paid. What someone
  # typed on the form but never confirmed is replaced. Otherwise their own name
  # and opt-in stay, and a ticket can only add the opt-in.
  def register_with_ticket!(name:, future_events_opt_in:)
    self.with_ticket = true
    assign_attributes(name:, future_events_opt_in: false) unless confirmed_at
    self.future_events_opt_in ||= future_events_opt_in
    self.user ||= User.where.not(confirmed_at: nil).find_by(email:)
    now = Time.current
    update!(status: 'registered', cancelled_at: nil, confirmed_at: confirmed_at || now, consented_at: consented_at || now)
  end

  # Their last ticket was refunded, or given to someone else
  def cancel_without_tickets!
    cancel! unless cancelled? || anonymized? || tickets.active.exists?
  end

  # Of the tickets they hold, or held
  def ticket_tiers
    current = tickets.reject(&:cancelled_at)
    (current.presence || tickets).filter_map(&:tier).uniq
  end

  def source
    tickets.any? ? 'ticketing' : 'website'
  end
end
