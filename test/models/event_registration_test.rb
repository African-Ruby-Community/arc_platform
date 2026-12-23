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

  test 'a guest registration records consent, the opt-in and a tidy name and email, and waits for confirmation' do
    registration, outcome = EventRegistration.register(@event, attributes(name: '  Amina   Wanjiru ', email: ' Amina@Example.COM ',
                                                                          future_events_opt_in: true))
    assert_equal :pending, outcome
    assert_equal 'Amina Wanjiru', registration.name
    assert_equal 'amina@example.com', registration.email
    assert_not_nil registration.consented_at
    assert registration.future_events_opt_in?
    assert registration.pending?
    assert_nil registration.confirmed_at
    assert_equal 0, @event.registered_count, 'an unconfirmed registration takes no spot'
  end

  test 'confirming from the email registers the guest' do
    registration, = EventRegistration.register(@event, attributes)

    assert registration.confirm!
    assert registration.reload.registered?
    assert_not_nil registration.confirmed_at
    assert_equal 1, @event.registered_count
  end

  test "confirming links the registration to the account with the same email, if that account's email is confirmed" do
    member = create_test_user(email: 'amina@example.com')
    registration, = EventRegistration.register(@event, attributes)
    assert_nil registration.user, 'not before the address is confirmed'
    assert registration.confirm!
    assert_equal member, registration.reload.user

    create_test_user(email: 'unconfirmed@example.com', phone_number: nil, confirmed_at: nil)
    registration, = EventRegistration.register(@event, attributes(email: 'unconfirmed@example.com'))
    assert registration.confirm!
    assert_nil registration.reload.user
  end

  test "a signed-in member is registered at once: their account's email is already confirmed" do
    user = create_test_user(email: 'member-attendee@example.com')
    registration, outcome = EventRegistration.register(@event, attributes(email: user.email), user: user)

    assert_equal :created, outcome
    assert registration.registered?
    assert_not_nil registration.confirmed_at
    assert_equal user, registration.user
  end

  test "the same email twice gives one registration, and a guest can't change it" do
    first, = EventRegistration.register(@event, attributes)
    again, outcome = EventRegistration.register(@event, attributes(name: 'Someone Else', email: 'AMINA@example.com',
                                                                   future_events_opt_in: true))
    assert_equal :pending, outcome
    assert_equal first, again

    first.confirm!
    _, outcome = EventRegistration.register(@event, attributes(name: 'Someone Else'))
    assert_equal :already_registered, outcome

    first.reload
    assert_equal 'Amina Wanjiru', first.name, "typing someone's email doesn't change their details"
    assert_not first.future_events_opt_in?, "typing someone's email doesn't opt them in"
    assert_equal 1, @event.registrations.count
  end

  test 'cancelling stops the news asked for with the registration' do
    registration, = EventRegistration.register(@event, attributes(future_events_opt_in: true))
    registration.confirm!
    assert registration.future_events_opt_in?

    registration.cancel!
    assert_not registration.reload.future_events_opt_in?
  end

  test 'registering again after cancelling waits for confirmation again, with the details kept' do
    registration, = EventRegistration.register(@event, attributes)
    registration.confirm!
    registration.cancel!
    assert registration.cancelled?
    assert_not_nil registration.cancelled_at

    again, outcome = EventRegistration.register(@event, attributes(name: 'Someone Else', future_events_opt_in: true))
    assert_equal :pending, outcome
    assert_equal registration, again
    assert again.reload.pending?
    assert_nil again.cancelled_at
    assert_equal 'Amina Wanjiru', again.name
    assert_not again.future_events_opt_in?
  end

  test 'a member who registers claims an earlier guest registration of their address' do
    user = create_test_user(email: 'amina@example.com')
    guest, = EventRegistration.register(@event, attributes(name: 'Typed By Someone'))

    claimed, outcome = EventRegistration.register(@event, attributes(email: user.email, name: 'Amina Wanjiru'), user: user)
    assert_equal :reactivated, outcome
    assert_equal guest, claimed
    assert claimed.reload.registered?
    assert_equal user, claimed.user
    assert_equal 'Amina Wanjiru', claimed.name, 'the owner of the address can correct the details'
  end

  test 'a full event takes no more registrations; unconfirmed ones hold no spot; cancelling frees one' do
    @event.update!(registration_capacity: 1)
    unconfirmed, = EventRegistration.register(@event, attributes(email: 'unconfirmed@example.com'))
    first, = EventRegistration.register(@event, attributes)
    assert first.confirm!, 'unconfirmed registrations do not fill the event'
    assert @event.registration_full?
    assert_equal 0, @event.spots_left

    second, outcome = EventRegistration.register(@event, attributes(email: 'second@example.com'))
    assert_equal :invalid, outcome
    assert second.errors.of_kind?(:base, :event_full)
    assert_not unconfirmed.confirm!, 'confirming needs a free spot'
    assert unconfirmed.errors.of_kind?(:base, :event_full)

    first.cancel!
    assert_equal 1, @event.spots_left
    assert unconfirmed.confirm!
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
    assert_equal :invalid, outcome, 'even unconfirmed registrations need open registration'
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

  test 'the manage token finds the registration, for its email address, until a while after the event' do
    registration, = EventRegistration.register(@event, attributes)
    token = registration.generate_token_for(:manage)

    assert_equal registration, EventRegistration.find_by_token_for(:manage, token)
    assert_nil EventRegistration.find_by_token_for(:manage, 'forged')
    assert registration.link_valid?

    registration.update_column(:email, 'changed@example.com') # rubocop:disable Rails/SkipsModelValidations -- simulate a changed address
    assert_nil EventRegistration.find_by_token_for(:manage, token), 'a link stops working if the address changes'

    @event.update_columns(start_datetime: 40.days.ago, end_datetime: 40.days.ago + 2.hours) # rubocop:disable Rails/SkipsModelValidations -- a past event
    assert_not registration.reload.link_valid?
  end

  test 'deleting an account deletes its registrations; guests stay' do
    user = create_test_user(email: 'member-attendee@example.com')
    EventRegistration.register(@event, attributes(email: user.email), user: user)
    EventRegistration.register(@event, attributes(email: 'guest@example.com'))

    user.destroy!
    assert_equal ['guest@example.com'], @event.registrations.pluck(:email)
  end
end
