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
  # and opt-in stay, and a ticket can only add the opt-in. If they were already
  # registered here without one, that's remembered for #cancel_without_tickets!
  def register_with_ticket!(name:, future_events_opt_in:)
    self.with_ticket = true
    self.free_registration = true if registered? && tickets.active.none?
    assign_attributes(name:, future_events_opt_in: false) unless confirmed_at
    self.future_events_opt_in ||= future_events_opt_in
    self.user ||= User.where.not(confirmed_at: nil).find_by(email:)
    now = Time.current
    update!(status: 'registered', cancelled_at: nil, confirmed_at: confirmed_at || now, consented_at: consented_at || now)
  end

  # Their last ticket was refunded, or given to someone else. A free
  # registration they had made here themselves stays.
  def cancel_without_tickets!
    cancel! unless free_registration? || cancelled? || anonymized? || tickets.active.exists?
  end

  # Of the tickets they hold, or held
  def ticket_tiers
    shown_tickets.filter_map(&:tier).uniq
  end

  def source
    shown_tickets.any? ? 'ticketing' : 'website'
  end

  private

  # Once refunded, tickets say nothing about a free registration that stayed
  def shown_tickets
    current = tickets.reject(&:cancelled_at)
    current.any? || (registered? && free_registration?) ? current : tickets
  end
end
