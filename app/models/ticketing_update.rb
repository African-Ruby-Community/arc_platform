# frozen_string_literal: true

# One change to a ticket on the ticketing site, as sent by its webhook
# (contract version 1, issue #234). Changes can arrive twice or in the wrong
# order: the newest one wins.
class TicketingUpdate
  include ActiveModel::Model
  include ActiveModel::Attributes

  TYPES = { 'ticket.issued' => 'issued', 'ticket.updated' => 'updated', 'ticket.cancelled' => 'cancelled' }.freeze

  %i[type ticket_id order_id tier name email].each { |name| attribute name, :string }
  attribute :occurred_at, :datetime
  attribute :event_communication, :boolean
  attribute :future_events_opt_in, :boolean, default: false

  validates :type, inclusion: { in: TYPES.values }
  validates :occurred_at, presence: true
  validates :ticket_id, presence: true, length: { maximum: 100 }
  validates :order_id, length: { maximum: 100 }
  with_options unless: :cancelled? do
    validates :name, presence: true
    validates :email, length: { maximum: EventRegistration::EMAIL_MAX }, format: { with: URI::MailTo::EMAIL_REGEXP }
    # The ticketing site's checkout says how the details are used here
    validates :event_communication, acceptance: { accept: true, allow_nil: false }
  end

  # From the webhook's JSON. Raises TypeError if it isn't shaped like the contract.
  def self.from_webhook(payload)
    ticket, attendee, consents = payload.fetch('data').fetch_values('ticket', 'attendee', 'consents')
    new(type: TYPES[payload['type']], occurred_at: time(payload['occurred_at']), **ticket_details(ticket), **attendee_details(attendee),
        event_communication: consents['event_communication'] == true, future_events_opt_in: consents['future_events_opt_in'] == true)
  rescue KeyError, NoMethodError
    raise TypeError, 'not the shape of the contract'
  end

  def self.ticket_details(ticket)
    { ticket_id: text(ticket['id']), order_id: text(ticket['order_id']), tier: text(ticket['tier'])&.truncate(100) }
  end

  def self.attendee_details(attendee)
    { name: text(attendee['name'])&.squish&.truncate(EventRegistration::NAME_MAX), email: text(attendee['email'])&.strip }
  end

  def self.time(value)
    Time.iso8601(value) if value.is_a?(String)
  rescue ArgumentError
    nil
  end

  def self.text(value)
    value.to_s.delete("\u0000") if value.is_a?(String) || value.is_a?(Integer)
  end
  private_class_method :ticket_details, :attendee_details, :time, :text

  def cancelled?
    type == 'cancelled'
  end

  # Locks the event, so two changes can't be applied at the same time
  def apply_to(event)
    event.with_lock do
      ticket = find_ticket(event)
      next if outdated?(ticket)

      cancelled? ? cancel(ticket) : assign(ticket)
    end
  end

  private

  # Known by its id, or imported from a CSV file, which has no ids
  def find_ticket(event)
    event.tickets.find_by(ticketing_ticket_id: ticket_id) || imported_ticket(event) ||
      event.tickets.new(ticketing_ticket_id: ticket_id)
  end

  # The holder may have changed since the import: an order's last ticket without
  # an id must be this one, as an import adds all of an order's tickets.
  def imported_ticket(event)
    return if order_id.blank?

    imported = event.tickets.where(ticketing_ticket_id: nil, ticketing_order_id: order_id).includes(:registration).order(:id).to_a
    same_holder = imported.select { |ticket| ticket.registration&.email == EventRegistration.normalize_value_for(:email, email.to_s) }
    same_holder.min_by { |ticket| ticket.tier == tier ? 0 : 1 } || (imported.first if imported.one?)
  end

  # On a tie, a cancellation stands. Once guests' details are due to be
  # deleted, nothing brings them back.
  def outdated?(ticket)
    return true if !cancelled? && ticket.event.end_datetime < EventRegistration::GUEST_DETAILS_KEPT_FOR.ago
    return false if ticket.occurred_at.nil?

    occurred_at < ticket.occurred_at || (occurred_at == ticket.occurred_at && ticket.cancelled_at.present?)
  end

  def cancel(ticket)
    ticket.assign_attributes(details)
    ticket.cancel!(occurred_at)
  end

  def assign(ticket)
    imported = ticket.persisted? && ticket.ticketing_ticket_id.nil?
    holder = ticket.registration unless ticket.cancelled_at
    ticket.assign_attributes(details)
    if holder&.email == EventRegistration.normalize_value_for(:email, email)
      ticket.save!
      update_holder(holder, imported)
    else
      ticket.assign_to!(name:, email:, future_events_opt_in:)
    end
  end

  # They may have cancelled or changed the opt-in here since, so those stay.
  # The CSV file has no opt-in: the first webhook after an import brings it.
  def update_holder(holder, imported)
    holder.name = name
    holder.future_events_opt_in ||= future_events_opt_in if imported && holder.registered?
    holder.save!
  end

  def details
    { ticketing_ticket_id: ticket_id, ticketing_order_id: order_id, tier:, occurred_at: }
  end
end
