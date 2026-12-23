# frozen_string_literal: true

require 'test_helper'

class EventMessagesControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @event = events(:published_upcoming) # chapter one
    @event.update!(registration_enabled: true)
    @guest = register('guest@example.com')
  end

  def register(email, status: 'registered', confirmed_at: Time.current, **attributes)
    @event.registrations.create!(name: 'Amina', email:, consent: true, status:, confirmed_at:, **attributes)
  end

  def send_message(subject: 'New venue', body: "Second floor & <b>bring ID</b>\n\nIt's at 5:30")
    post event_messages_url(@event), params: { event_message: { subject:, body: } }
  end

  test 'an organization admin emails everyone registered, guests and members' do
    register(users(:member).email, user: users(:member))
    register('cancelled@example.com', status: 'cancelled')
    register('unconfirmed@example.com', status: 'pending', confirmed_at: nil)
    sign_in users(:organization_admin)

    assert_emails(2) { perform_enqueued_jobs { send_message } }
    assert_redirected_to event_messages_url(@event)

    mails = ActionMailer::Base.deliveries.last(2)
    assert_equal ['guest@example.com', users(:member).email].sort, mails.flat_map(&:to).sort
    mail = mails.first
    assert_equal "#{@event.title}: New venue", mail.subject
    assert_includes mail.html_part.body.decoded, '&lt;b&gt;bring ID&lt;/b&gt;', 'HTML is escaped'
    assert_includes mail.text_part.body.decoded, 'Second floor & <b>bring ID</b>'
    assert_match(%r{/registrations/}, mail.text_part.body.decoded, 'they can cancel from it')

    message = @event.messages.sole
    assert_equal [2, users(:organization_admin)], [message.recipients_count, message.sender]
    get event_messages_url(@event)
    assert_select "##{dom_id(message)}", text: /New venue.*2 attendees/m
  end

  test 'members are emailed at the address their account has now' do
    @guest.update!(user: users(:member))
    sign_in users(:organization_admin)

    perform_enqueued_jobs { send_message }
    assert_equal [users(:member).email], ActionMailer::Base.deliveries.last.to
  end

  test 'chapter admins, attendees and visitors cannot' do
    [users(:chapter_admin), users(:member)].each do |user|
      sign_in user
      get event_messages_url(@event)
      assert_redirected_to root_url
      send_message
      assert_redirected_to root_url
    end
    sign_in users(:chapter_admin)
    get event_attendees_url(@event)
    assert_select '#message-attendees', count: 0
    assert_equal 0, EventMessage.count

    sign_in users(:organization_admin)
    get event_attendees_url(@event)
    assert_select '#message-attendees'
  end

  test 'a message needs a subject and a text' do
    sign_in users(:organization_admin)
    assert_no_enqueued_jobs { send_message(subject: ' ', body: '') }

    assert_response :unprocessable_content
    assert_select '#message-errors li', count: 2
  end

  test 'there is a limit per event' do
    sign_in users(:organization_admin)
    EventMessage::MAX_PER_EVENT.times { send_message }
    assert_no_enqueued_jobs { send_message }

    assert_response :unprocessable_content
    assert_equal EventMessage::MAX_PER_EVENT, @event.messages.count
    assert_select '#message-blocked'
    assert_select '#message-form', count: 0
  end

  test 'not for drafts, finished events or without attendees' do
    assert_nil EventMessage.blocked_reason(@event)
    @event.status = 'draft'
    assert_equal :not_published, EventMessage.blocked_reason(@event)
    @event.status = 'published'
    @event.end_datetime = 1.minute.ago
    assert_equal :event_over, EventMessage.blocked_reason(@event)
    @event.reload
    @guest.cancel!
    assert_equal :nobody_registered, EventMessage.blocked_reason(@event)
  end

  test 'delivering twice emails nobody twice, and people who cancelled since get nothing' do
    message = @event.messages.create!(subject: 'New venue', body: 'Second floor')
    late = register('late@example.com')
    message.queue_emails!
    assert_no_enqueued_jobs { DeliverEventMessageJob.perform_now(message) }

    late.cancel!
    assert_no_emails { SendEventMessageJob.perform_now(message, late) }
    travel_to(@event.end_datetime + 1.hour) { assert_no_emails { SendEventMessageJob.perform_now(message, @guest) } }
  end

  test 'the frame of the email is in the language they registered in' do
    @guest.update!(locale: 'fr')
    message = @event.messages.create!(subject: 'New venue', body: 'Second floor')
    SendEventMessageJob.perform_now(message, @guest)

    assert_match 'ont un message pour vous', ActionMailer::Base.deliveries.last.text_part.body.decoded
  end

  test "deleting the sender's account keeps the message" do
    sender = create_test_user(email: 'sender@example.com')
    message = @event.messages.create!(subject: 'New venue', body: 'Second floor', sender:)
    sender.destroy!
    assert_nil message.reload.sender
  end

  test 'the page works in every language' do
    sign_in users(:organization_admin)
    @event.messages.create!(subject: 'New venue', body: 'Second floor')
    { fr: 'Écrire aux participants', sw: 'Watumie ujumbe wahudhuriaji' }.each do |locale, heading|
      get event_messages_url(@event, locale:)
      assert_select 'h1', heading
      assert_no_match(/translation.missing/i, css_select('main').to_html)
    end
  end
end
