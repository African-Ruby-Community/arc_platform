# frozen_string_literal: true

require 'csv'

# Tickets from the attendees CSV file of the ticketing site, for when its
# webhook can't be used. The file has no ticket ids or cancellations, so an
# import only adds what's missing: it never changes or cancels anything, and
# the webhook recognizes imported tickets later.
class TicketImport
  include ActiveModel::Model

  COLUMNS = ['First Name', 'Last Name', 'Email', 'Ticket Type', 'Order No'].freeze
  MAX_BYTES = 1.megabyte
  MAX_ROWS = 2000

  Row = Struct.new(:line, :name, :email, :tier, :order_id) do
    def key
      [order_id, email, tier]
    end

    def valid?
      name.present? && order_id.present? && email.match?(URI::MailTo::EMAIL_REGEXP) && email.length <= EventRegistration::EMAIL_MAX
    end
  end

  attr_accessor :event, :file
  attr_reader :added

  validate :event_accepts_tickets
  validate :file_is_readable

  # All of it or nothing. Returns whether it worked; #added says how many.
  def save # rubocop:disable Naming/PredicateMethod -- like a record's
    return false unless valid?

    event.with_lock { @added = missing_rows.each { |row| add(row) }.size }
    true
  end

  private

  def event_accepts_tickets
    errors.add(:base, :registration_off) unless event.registration_enabled?
    errors.add(:base, :too_late) if event.end_datetime < EventRegistration::GUEST_DETAILS_KEPT_FOR.ago
  end

  def file_is_readable
    return errors.add(:base, :no_file) unless file.respond_to?(:read)
    return errors.add(:base, :too_large) if file.size > MAX_BYTES || rows.size > MAX_ROWS
    return errors.add(:base, :empty) if rows.empty?

    rows_are_complete
  rescue CSV::MalformedCSVError, EncodingError, ArgumentError, KeyError
    errors.add(:base, :wrong_columns, columns: COLUMNS.join(', '))
  end

  def rows_are_complete
    lines = rows.reject(&:valid?).map(&:line)
    errors.add(:base, :invalid_rows, lines: lines.first(10).join(', ')) if lines.any?
  end

  def rows
    @rows ||= begin
      text = file.read.force_encoding(Encoding::UTF_8).delete_prefix("\uFEFF")
      CSV.parse(text, headers: true).each_with_index.map { |row, index| build_row(row, index + 2) }
    end
  end

  # The first line is the headers. Order numbers start with "#" in the file.
  def build_row(row, line)
    first_name, last_name, email, tier, order_id = COLUMNS.map { |column| row.to_h.fetch(column).to_s.delete("\u0000").squish }
    Row.new(line, "#{first_name} #{last_name}".squish.truncate(EventRegistration::NAME_MAX),
            EventRegistration.normalize_value_for(:email, email), tier.truncate(100), order_id.delete_prefix('#').first(100))
  end

  # Two tickets of the same kind in one order for one person are two rows. A
  # refunded ticket counts as known, so an old file doesn't bring it back.
  def missing_rows
    known = event.tickets.left_joins(:registration).pluck(:ticketing_order_id, 'event_registrations.email', :tier).tally
    rows.group_by(&:key).flat_map { |key, same| same.drop(known.fetch(key, 0)) }
  end

  def add(row)
    ticket = event.tickets.new(ticketing_order_id: row.order_id, tier: row.tier)
    ticket.assign_to!(name: row.name, email: row.email)
  end
end
