# frozen_string_literal: true

module EventsHelper
  # "KES 5,000" / "USD 49.50" / "Free"
  def ticket_price(tier)
    return t('events.show.free_event') if tier.free?

    amount = tier.price
    precision = (amount % 1).zero? ? 0 : 2
    "#{tier.currency} #{number_with_delimiter(number_with_precision(amount, precision: precision))}"
  end

  # Lowest paid tier, for "From KES 2,000"
  def lowest_ticket_price(event)
    tier = event.ticket_tiers.min_by(&:price_cents)
    tier && ticket_price(tier)
  end
end
