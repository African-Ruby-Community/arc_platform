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
  # How many tickets were added, and the orders left out because their tickets
  # here aren't the file's: someone has to compare them with the ticketing site
  attr_reader :added, :changed_orders

  validate :event_accepts_tickets
  validate :file_is_readable

  # A file with mistakes imports nothing. Returns whether it worked.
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

  # An order's rows that aren't here yet. If it also has a ticket here that
  # isn't in the file, that may be the same ticket with another holder or kind
  # since: adding the row would bring the old one back, so the order is left out.
  def missing_rows
    known = known_tickets
    @changed_orders = []
    rows.group_by(&:order_id).flat_map do |order_id, order_rows|
      missing, unmatched = compare(order_rows, known.fetch(order_id, []))
      next missing if missing.empty? || unmatched.empty?

      @changed_orders << order_id
      []
    end
  end

  # By order: [order, email, tier] of each ticket. A refunded ticket counts
  # too, so an old file doesn't bring it back.
  def known_tickets
    event.tickets.left_joins(:registration).pluck(:ticketing_order_id, 'event_registrations.email', :tier)
         .map { |order_id, email, tier| [order_id, email, tier.to_s] }.group_by(&:first)
  end

  # Two tickets of the same kind in one order for one person are two rows.
  # Returns the rows that aren't known, and the known tickets without a row.
  def compare(order_rows, known)
    unmatched = known.dup
    missing = order_rows.reject { |row| (index = unmatched.index(row.key)) && unmatched.delete_at(index) }
    [missing, unmatched]
  end

  def add(row)
    ticket = event.tickets.new(ticketing_order_id: row.order_id, tier: row.tier)
    ticket.assign_to!(name: row.name, email: row.email)
  end
end
