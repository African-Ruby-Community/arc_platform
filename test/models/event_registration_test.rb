# frozen_string_literal: true

require 'test_helper'

class EventRegistrationTest < ActiveSupport::TestCase
  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true)
  end

  def attributes(**overrides)
    { name: 'Amina Wanjiru', email: 'amina@example.com', consent: true }.merge(overrides)
  end

  test 'registering needs a name, a valid email and consent' do
    registration, outcome = EventRegistration.register(@event, attributes(name: ' ', email: 'not-an-email', consent: false))

    assert_equal :invalid, outcome
    assert registration.errors.of_kind?(:name, :blank)
    assert registration.errors.of_kind?(:email, :invalid)
    assert registration.errors.of_kind?(:consent, :accepted)
    assert_equal 0, EventRegistration.where(event: @event).count
  end

  test 'a registration records consent, the opt-in and a tidy name and email' do
    registration, outcome = EventRegistration.register(@event, attributes(name: '  Amina   Wanjiru ', email: ' Amina@Example.COM ',
                                                                          future_events_opt_in: true))
    assert_equal :created, outcome
    assert_equal 'Amina Wanjiru', registration.name
    assert_equal 'amina@example.com', registration.email
    assert_not_nil registration.consented_at
    assert registration.future_events_opt_in?
    assert registration.registered?
  end

  test 'the same email twice gives one registration, unchanged' do
    first, = EventRegistration.register(@event, attributes)
    again, outcome = EventRegistration.register(@event, attributes(name: 'Someone Else', email: 'AMINA@example.com'))

    assert_equal :already_registered, outcome
    assert_equal first, again
    assert_equal 'Amina Wanjiru', first.reload.name, "typing someone's email doesn't change their details"
    assert_equal 1, @event.registrations.count
  end

  test 'registering again after cancelling re-activates the registration' do
    registration, = EventRegistration.register(@event, attributes)
    registration.cancel!
    assert registration.cancelled?
    assert_not_nil registration.cancelled_at

    again, outcome = EventRegistration.register(@event, attributes(name: 'Amina W.'))
    assert_equal :reactivated, outcome
    assert_equal registration, again
    assert again.registered?
    assert_nil again.cancelled_at
    assert_equal 'Amina W.', again.name
  end

  test 'a full event takes no more registrations; cancelling frees a spot' do
    @event.update!(registration_capacity: 1)
    first, = EventRegistration.register(@event, attributes)
    assert @event.registration_full?
    assert_equal 0, @event.spots_left

    second, outcome = EventRegistration.register(@event, attributes(email: 'second@example.com'))
    assert_equal :invalid, outcome
    assert second.errors.of_kind?(:base, :event_full)

    first.cancel!
    assert_equal 1, @event.spots_left
    _, outcome = EventRegistration.register(@event, attributes(email: 'second@example.com'))
    assert_equal :created, outcome
  end

  test 'registration is open only when on, published, inside its window and before the event ends' do
    assert_equal :open, @event.registration_state

    @event.registration_enabled = false
    assert_equal :off, @event.registration_state
    @event.registration_enabled = true

    @event.status = 'draft'
    assert_equal :off, @event.registration_state
    @event.status = 'published'

    @event.registration_opens_at = 1.day.from_now
    assert_equal :not_yet_open, @event.registration_state
    @event.registration_opens_at = 1.day.ago

    @event.registration_closes_at = 1.hour.ago
    assert_equal :closed, @event.registration_state
    @event.registration_closes_at = nil

    assert_equal :closed, @event.registration_state(@event.end_datetime + 1.minute)
    _, outcome = EventRegistration.register(@event.tap { |event| event.update!(registration_enabled: false) }, attributes)
    assert_equal :invalid, outcome
  end

  test 'the registration window must make sense' do
    @event.assign_attributes(registration_opens_at: 2.days.from_now, registration_closes_at: 1.day.from_now)
    assert_not @event.valid?
    assert @event.errors.of_kind?(:registration_closes_at, :registration_after_opens)

    @event.assign_attributes(registration_opens_at: nil, registration_closes_at: @event.end_datetime + 1.day)
    assert_not @event.valid?
    assert @event.errors.of_kind?(:registration_closes_at, :registration_before_event_ends)

    @event.assign_attributes(registration_closes_at: nil, registration_capacity: 0)
    assert_not @event.valid?
    assert @event.errors.of_kind?(:registration_capacity, :greater_than)
  end

  test 'the manage token finds the registration' do
    registration, = EventRegistration.register(@event, attributes)
    token = registration.generate_token_for(:manage)

    assert_equal registration, EventRegistration.find_by_token_for(:manage, token)
    assert_nil EventRegistration.find_by_token_for(:manage, 'forged')
  end

  test 'deleting an account deletes its registrations; guests stay' do
    user = create_test_user(email: 'member-attendee@example.com')
    EventRegistration.register(@event, attributes(email: user.email), user: user)
    EventRegistration.register(@event, attributes(email: 'guest@example.com'))

    user.destroy!
    assert_equal ['guest@example.com'], @event.registrations.pluck(:email)
  end
end
