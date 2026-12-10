# frozen_string_literal: true

require 'test_helper'

class ManageRegistrationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true)
    @registration = @event.registrations.create!(name: 'Amina Wanjiru', email: 'amina@example.com', consent: true)
    @token = @registration.generate_token_for(:manage)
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
