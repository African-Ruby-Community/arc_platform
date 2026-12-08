# frozen_string_literal: true

require 'test_helper'

class TicketTierTest < ActiveSupport::TestCase
  setup do
    @event = open_cfp_event(event_type: 'conference')
  end

  test 'price is entered in major units and stored in cents' do
    tier = @event.ticket_tiers.create!(name: 'Early bird', price: '49.50', currency: 'usd')
    assert_equal 4950, tier.price_cents
    assert_in_delta 49.5, tier.price
    assert_equal 'USD', tier.currency
  end

  test 'blank price is free and currency defaults to USD' do
    tier = @event.ticket_tiers.create!(name: 'Student', price: '', currency: '')
    assert tier.free?
    assert_equal 'USD', tier.currency
  end

  test 'rejects negative or non-numeric prices and bad currencies' do
    assert_not @event.ticket_tiers.build(name: 'X', price: '-5').valid?
    assert_not @event.ticket_tiers.build(name: 'X', price: 'abc').valid?
    assert_not @event.ticket_tiers.build(name: 'X', price: '10', currency: 'SHILLINGS').valid?
    assert_not @event.ticket_tiers.build(name: '', price: '10').valid?
  end

  test 'tiers are ordered by position then price' do
    @event.ticket_tiers.create!(name: 'Corporate', price: 300, position: 2)
    @event.ticket_tiers.create!(name: 'Regular', price: 150, position: 1)
    @event.ticket_tiers.create!(name: 'Student', price: 20, position: 1)
    assert_equal %w[Student Regular Corporate], @event.reload.ticket_tiers.map(&:name)
  end
end
