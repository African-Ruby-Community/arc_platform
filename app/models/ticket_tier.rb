# frozen_string_literal: true

# A ticket price level for an event (e.g. Student, Early bird, Regular, Corporate).
# Payment happens on the external ticketing platform (Event#ticket_url).
class TicketTier < ApplicationRecord
  belongs_to :event

  validates :name, presence: true, length: { maximum: 80 }
  validates :price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :currency, format: { with: /\A[A-Z]{3}\z/ }
  validates :description, length: { maximum: 300 }

  before_validation { self.currency = currency.to_s.strip.upcase.presence || 'USD' }

  # Price in major units (e.g. 5000 for KES 5,000) for forms; stored in cents
  def price
    price_cents.to_i / 100.0 if price_cents
  end

  def price=(value)
    self.price_cents = value.blank? ? 0 : (BigDecimal(value.to_s) * 100).round
  rescue ArgumentError
    self.price_cents = -1 # fails the numericality validation
  end

  def free?
    price_cents.zero?
  end
end
