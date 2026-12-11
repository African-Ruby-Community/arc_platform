# frozen_string_literal: true

require 'test_helper'

class EventRegistrationsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true, registration_intro: 'Bring a laptop.')
  end

  def register(**fields)
    post event_register_url(@event), params: {
      event_registration: { name: 'Amina Wanjiru', email: 'amina@example.com', consent: 'true' }.merge(fields)
    }
  end

  test 'guests see the form, without signing in' do
    get event_register_url(@event)

    assert_response :success
    assert_select '#registration-form'
    assert_select '#registration-intro', text: /Bring a laptop/
    assert_select '[data-controller=turnstile]'
  end

  test 'a guest registers and gets only an email asking them to confirm it' do
    with_turnstile(success: true) do
      assert_emails(1) { register(future_events_opt_in: 'true') }
    end

    assert_redirected_to event_url(@event)
    assert_match(/confirm/, flash[:notice])
    assert_match 'amina@example.com', flash[:notice]
    registration = @event.registrations.sole
    assert registration.pending?
    assert_nil registration.user
    assert registration.future_events_opt_in?

    mail = ActionMailer::Base.deliveries.last
    assert_equal ['amina@example.com'], mail.to
    assert_match(/Confirm your registration/, mail.subject)
    assert_empty mail.attachments, 'the calendar invite comes once confirmed'
    token_link = mail.text_part.body.to_s[%r{/registrations/[^\s]+}]
    assert_equal registration, EventRegistration.find_by_token_for(:manage, token_link.split('/').last)
  end

  test 'registering twice sends the confirmation again, without saying it is a repeat' do
    with_turnstile(success: true) do
      register
      first_notice = flash[:notice]
      assert_emails(1) { register(name: 'Someone Else') }
      assert_equal first_notice, flash[:notice]
    end

    assert_equal 1, @event.registrations.count
    assert_equal 'Amina Wanjiru', @event.registrations.sole.name
  end

  test 'a failed human check or missing consent shows the form again' do
    with_turnstile(success: false) do
      assert_no_emails { register }
    end
    assert_response :unprocessable_content
    assert_select '#registration-form'

    with_turnstile(success: true) do
      register(consent: 'false')
    end
    assert_response :unprocessable_content
    assert_select '#registration-errors', text: /tick the box/
    assert_equal 0, @event.registrations.count
  end

  test 'signed-in members register as themselves, without the human check' do
    member = users(:member)
    sign_in member

    get event_register_url(@event)
    assert_select 'input[name=?][value=?][readonly]', 'event_registration[email]', member.email
    assert_select '[data-controller=turnstile]', count: 0

    assert_emails(1) { register(email: 'someone-else@example.com') }

    registration = @event.registrations.sole
    assert_equal member.email, registration.email
    assert_equal member, registration.user
    assert registration.registered?, 'no email confirmation: the account email is confirmed'
    assert_match(/registered/, flash[:notice])
    assert_equal ["#{@event.slug}.ics"], ActionMailer::Base.deliveries.last.attachments.map(&:filename)
  end

  test 'a full, closed or switched-off event shows why instead of the form' do
    @event.update!(registration_capacity: 1)
    @event.registrations.create!(name: 'First', email: 'first@example.com', consent: true, status: 'registered')
    get event_register_url(@event)
    assert_select '#registration-form', count: 0
    assert_select '#registration-unavailable', text: /full/

    @event.update!(registration_capacity: nil, registration_closes_at: 1.minute.ago)
    get event_register_url(@event)
    assert_select '#registration-unavailable', text: /closed/

    @event.update!(registration_closes_at: nil, registration_enabled: false)
    get event_register_url(@event)
    assert_select '#registration-unavailable'
    with_turnstile(success: true) { register(email: 'late@example.com') }
    assert_response :unprocessable_content
  end

  test 'draft events are only reachable by the people who can edit them' do
    draft = events(:draft_event)
    get event_register_url(draft)
    assert_response :not_found

    sign_in users(:organization_admin)
    get event_register_url(draft)
    assert_response :success
  end
end
