# frozen_string_literal: true

require 'test_helper'

class ManageRegistrationsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true)
    @registration = @event.registrations.create!(name: 'Amina Wanjiru', email: 'amina@example.com', consent: true,
                                                 status: 'registered', confirmed_at: Time.current)
    @token = @registration.generate_token_for(:manage)
  end

  def pending_registration(email: 'guest@example.com')
    registration, = EventRegistration.register(@event, { name: 'Guest', email: email, consent: true })
    [registration, registration.generate_token_for(:manage)]
  end

  test 'opening the link does not confirm: the button does, and sends the details with a calendar invite' do
    registration, token = pending_registration

    get attendee_registration_url(token)
    assert_select '#my-registration[data-status=pending]'
    assert_select '#confirm-registration'
    assert_select '#not-me'
    assert registration.reload.pending?, 'email scanners open links: opening must not confirm'

    assert_emails(1) { patch confirm_attendee_registration_url(token) }
    assert_redirected_to attendee_registration_url(token)
    assert registration.reload.registered?
    assert_equal ["#{@event.slug}.ics"], ActionMailer::Base.deliveries.last.attachments.map(&:filename)

    assert_no_emails { patch confirm_attendee_registration_url(token) }
    assert registration.reload.registered?
  end

  test '"This wasn\'t me" cancels an unconfirmed registration, which organizers never see' do
    registration, token = pending_registration

    assert_no_emails { patch cancel_attendee_registration_url(token) }
    assert registration.reload.cancelled?
    assert_not_includes @event.registrations.visible_to_organizers, registration
  end

  test 'the confirm page shows the opt-in as it was ticked, and the owner of the address decides' do
    registration, token = pending_registration
    registration.update!(future_events_opt_in: true) # ticked by whoever typed the address

    get attendee_registration_url(token)
    assert_select '#confirm-form input[type=checkbox][name=future_events_opt_in][checked]'

    patch confirm_attendee_registration_url(token), params: { future_events_opt_in: 'false' }
    assert registration.reload.registered?
    assert_not registration.future_events_opt_in?, 'unticked on the confirm page: no news'
  end

  test 'ticking the opt-in on the confirm page opts in' do
    registration, token = pending_registration

    patch confirm_attendee_registration_url(token), params: { future_events_opt_in: 'true' }
    assert registration.reload.future_events_opt_in?
  end

  test 'confirming when the event has filled up explains why' do
    registration, token = pending_registration
    @event.update!(registration_capacity: 1) # taken by the registration from setup

    patch confirm_attendee_registration_url(token)
    follow_redirect!
    assert_match(/full/, flash[:alert])
    assert registration.reload.pending?
  end

  test 'a cancelled registration is not brought back by the confirm button' do
    @registration.cancel!

    patch confirm_attendee_registration_url(@token)
    assert @registration.reload.cancelled?
  end

  test 'links stop working 30 days after the event' do
    @event.update_columns(start_datetime: 40.days.ago, end_datetime: 40.days.ago + 2.hours) # rubocop:disable Rails/SkipsModelValidations -- a past event

    get attendee_registration_url(@token)
    assert_response :not_found
  end

  test 'the link from the email shows the registration without signing in' do
    get attendee_registration_url(@token)

    assert_response :success
    assert_select '#my-registration[data-status=registered]', text: /amina@example.com/
    assert_select 'meta[name=robots][content=?]', 'noindex, nofollow'
  end

  test 'cancelling from the link' do
    patch cancel_attendee_registration_url(@token)

    assert_redirected_to attendee_registration_url(@token)
    assert @registration.reload.cancelled?
    follow_redirect!
    assert_select '#my-registration[data-status=cancelled]'
    assert_select 'a[href=?]', event_register_path(@event), text: 'Register again'
  end

  test 'a wrong token finds nothing' do
    get attendee_registration_url('not-a-real-token')
    assert_response :not_found

    patch cancel_attendee_registration_url('not-a-real-token')
    assert_response :not_found
    assert @registration.reload.registered?
  end
end
