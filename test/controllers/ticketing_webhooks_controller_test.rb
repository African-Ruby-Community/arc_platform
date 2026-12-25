# frozen_string_literal: true

require 'test_helper'

# The contract is in issue #234
class TicketingWebhooksControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SECRET = 'a' * 64

  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true)
    @env = { 'ARC_TICKETING_WEBHOOK_SECRET' => SECRET, 'ARC_TICKETING_WEBHOOK_SECRET_PREVIOUS' => nil }
  end

  # rubocop:disable Metrics/ParameterLists
  def payload(type: 'ticket.issued', id: '4821', occurred_at: '2026-12-01T09:30:00Z', tier: 'Early bird', name: 'Amina Wanjiru',
              email: 'amina@example.com', slug: @event.slug, communication: true, opt_in: false)
    { contract: 1, type:, occurred_at:,
      data: { arc_event_slug: slug, ticket: { id:, order_id: 'ARC-1F3A', tier:, status: 'issued' },
              attendee: { name:, email: }, consents: { event_communication: communication, future_events_opt_in: opt_in } } }
  end
  # rubocop:enable Metrics/ParameterLists

  def deliver(body = payload, secret: SECRET, at: Time.current, delivery: SecureRandom.uuid, headers: {})
    body = body.to_json unless body.is_a?(String)
    signature = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "#{at.to_i}.#{body}")}"
    with_env(@env) do
      perform_enqueued_jobs do
        post ticketing_webhook_url, params: body, headers: {
          'CONTENT_TYPE' => 'application/json', 'X-ARC-Delivery' => delivery, 'X-ARC-Timestamp' => at.to_i.to_s, 'X-ARC-Signature' => signature
        }.merge(headers)
      end
    end
    response.status
  end

  def with_env(values)
    before = values.keys.index_with { |key| ENV.fetch(key, nil) }
    ENV.update(values)
    yield
  ensure
    ENV.update(before)
  end

  def registration(email = 'amina@example.com')
    @event.registrations.find_by(email:)
  end

  test 'a ticket sold registers its holder' do
    assert_equal 202, deliver(payload(email: ' Amina@Example.com ', opt_in: true))

    assert registration.registered?
    assert registration.confirmed_at
    assert registration.consented_at
    assert registration.future_events_opt_in?
    assert_equal ['Amina Wanjiru', 'ticketing', ['Early bird']], [registration.name, registration.source, registration.ticket_tiers]
    ticket = registration.tickets.sole
    assert_equal %w[4821 ARC-1F3A], [ticket.ticketing_ticket_id, ticket.ticketing_order_id]
  end

  test 'requests that are not signed with the secret, or old, are refused' do
    assert_equal 401, deliver(secret: 'b' * 64)
    assert_equal 401, deliver(headers: { 'X-ARC-Signature' => nil })
    assert_equal 401, deliver(headers: { 'X-ARC-Signature' => 'sha256=' })
    assert_equal 401, deliver(at: 6.minutes.ago)
    assert_equal 401, deliver(at: 6.minutes.from_now)
    assert_equal 401, deliver(headers: { 'X-ARC-Timestamp' => Time.current.to_i.succ.to_s }), 'the timestamp is signed too'
    assert_equal 202, deliver(at: 4.minutes.ago)
    assert_equal 1, @event.registrations.count
  end

  test 'without a secret, or with a short one, nothing is accepted' do
    [nil, '', 'short'].each do |secret|
      @env['ARC_TICKETING_WEBHOOK_SECRET'] = secret
      assert_equal 503, deliver(secret: secret.to_s)
    end
  end

  test 'the previous secret works while the secret is being changed' do
    @env.update('ARC_TICKETING_WEBHOOK_SECRET' => 'new' * 20, 'ARC_TICKETING_WEBHOOK_SECRET_PREVIOUS' => SECRET)
    assert_equal 202, deliver
    assert_equal 202, deliver(secret: 'new' * 20)
  end

  test 'other contracts, unknown events and incomplete tickets are refused, and nothing is queued' do
    invalid = [payload.merge(contract: 2), payload.merge(contract: '1'), payload(slug: 'unknown'), payload(slug: nil), payload(type: 'ticket.eaten'),
               payload(occurred_at: 'yesterday'), payload(id: nil), payload(email: 'nope'), payload(name: ''), payload(communication: false),
               payload.merge(data: { arc_event_slug: @event.slug }), payload.merge(data: 'x'), 'not json', '[]', '"x"']
    invalid.each { |body| assert_equal 422, deliver(body), body.inspect }
    assert_equal 422, deliver(delivery: 'not-a-uuid')
    assert_equal 422, deliver(headers: { 'CONTENT_TYPE' => 'text/plain' })
    assert_equal 413, deliver(payload(name: 'x' * 70.kilobytes))
    @event.update!(registration_enabled: false)
    assert_equal 422, deliver

    assert_equal [0, 0], [EventTicket.count, TicketingDelivery.count]
  end

  test 'rejections are logged with the delivery id, and no log has personal details' do
    logs = StringIO.new
    logger = ActiveSupport::Logger.new(logs)
    Rails.logger.broadcast_to(logger)
    id = SecureRandom.uuid
    deliver(payload(slug: 'unknown'), delivery: id)
    deliver
    assert_match "Ticketing webhook #{id} rejected: unknown event", logs.string
    assert_match 'ApplyTicketingUpdateJob', logs.string
    requests = logs.string.lines.grep(/Parameters:|ApplyTicketingUpdateJob/).join
    assert_no_match(/Amina|amina@example/, requests)
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end

  test 'the same delivery again does nothing' do
    id = SecureRandom.uuid
    assert_equal 202, deliver(delivery: id)
    registration.cancel!
    assert_equal 200, deliver(delivery: id)
    assert registration.cancelled?
  end

  test 'resending everything neither duplicates nor undoes what the attendee chose here' do
    deliver(payload(opt_in: true))
    registration.cancel!
    assert_equal 202, deliver(payload(opt_in: true))

    assert_equal [1, 1], [@event.registrations.count, @event.tickets.count]
    assert registration.cancelled?
    assert_not registration.future_events_opt_in?
  end

  test 'a refund cancels the registration, unless they have another ticket' do
    deliver
    deliver(payload(id: '4822', tier: 'Workshop'))
    deliver(payload(type: 'ticket.cancelled', occurred_at: '2026-12-02T09:30:00Z'))
    assert registration.registered?
    assert_equal ['Workshop'], registration.ticket_tiers

    deliver(payload(id: '4822', type: 'ticket.cancelled', tier: 'Workshop', occurred_at: '2026-12-02T09:30:00Z'))
    assert registration.cancelled?
    assert_equal ['Early bird', 'Workshop'], registration.ticket_tiers.sort
  end

  test 'changes that arrive in the wrong order: the newest wins' do
    deliver(payload(type: 'ticket.cancelled', occurred_at: '2026-12-03T09:30:00Z'))
    deliver
    assert_nil registration, 'cancelled before the ticket arrived'

    deliver(payload(id: '2', type: 'ticket.updated', occurred_at: '2026-12-02T09:30:00Z', tier: 'VIP'))
    deliver(payload(id: '2', tier: 'Early bird'))
    assert_equal ['VIP'], registration.ticket_tiers
  end

  test 'a new name or ticket type is changed, and a new email moves the ticket' do
    deliver
    deliver(payload(type: 'ticket.updated', occurred_at: '2026-12-02T09:30:00Z', name: 'Amina W. Otieno', tier: 'VIP'))
    assert_equal ['Amina W. Otieno', ['VIP']], [registration.name, registration.ticket_tiers]

    deliver(payload(type: 'ticket.updated', occurred_at: '2026-12-03T09:30:00Z', name: 'Brian', email: 'brian@example.com'))
    assert registration.cancelled?
    assert registration('brian@example.com').registered?
    assert_equal 1, @event.tickets.count
  end

  test 'it is attached to their account, and to the registration they already had' do
    member = users(:member)
    mine, = EventRegistration.register(@event, { name: 'My Name', email: member.email, consent: true, future_events_opt_in: true }, user: member)
    deliver(payload(email: member.email))
    mine.reload
    assert_equal ['My Name', member, true], [mine.name, mine.user, mine.future_events_opt_in]
    assert_equal 1, mine.tickets.count

    owner = create_test_user(email: 'amina@example.com')
    deliver(payload(id: '2'))
    assert_equal owner, registration.user
  end

  test 'details typed by someone else and never confirmed are not kept' do
    EventRegistration.register(@event, { name: 'Prankster', email: 'amina@example.com', consent: true, future_events_opt_in: true })
    deliver
    assert_equal ['Amina Wanjiru', 'registered', false], [registration.name, registration.status, registration.future_events_opt_in]
  end

  test 'tickets are accepted when the form is full or closed, and take no spot on it' do
    @event.update!(registration_capacity: 1)
    deliver
    assert_equal [1, 1], [@event.spots_left, @event.registered_count]

    @event.registrations.create!(name: 'Form', email: 'form@example.com', consent: true, status: 'registered', confirmed_at: Time.current)
    assert_equal 202, deliver(payload(id: '2', email: 'second@example.com'))
    @event.update!(registration_closes_at: 1.day.ago)
    assert_equal 202, deliver(payload(id: '3', email: 'third@example.com'))
    assert_equal 4, @event.registered_count
  end

  test 'paid events take tickets, and have no free form' do
    @event.update!(payment_status: 'paid', price_cents: 1000, ticket_url: 'https://ticketing.example/event')
    get event_register_url(@event)
    assert_select '#registration-form', count: 0
    assert_select '#get-tickets[href=?]', @event.ticket_url
    get event_url(@event)
    assert_select '#tickets-only'
    assert_select '#register-button', count: 0

    with_turnstile(success: true) do
      post event_register_url(@event), params: { event_registration: { name: 'Free Rider', email: 'free@example.com', consent: '1' } }
    end
    assert_response :unprocessable_content
    assert_equal 202, deliver
    assert_equal ['amina@example.com'], @event.registrations.pluck(:email)
  end

  test 'a test webhook shows on the registrations page' do
    assert_equal 200, deliver({ contract: 1, type: 'ping', occurred_at: Time.current.iso8601, data: { arc_event_slug: @event.slug } })
    assert_equal 0, @event.registrations.count

    sign_in users(:chapter_admin)
    get event_attendees_url(@event)
    assert_select '#ticketing-tested', text: /last test received/
  end

  test "guests' ticket details are deleted with theirs, and a late resend doesn't bring them back" do
    deliver
    registration.update!(account_invited_at: 2.weeks.ago)
    @event.update_columns(start_datetime: 5.weeks.ago - 2.hours, end_datetime: 5.weeks.ago) # rubocop:disable Rails/SkipsModelValidations -- a past event
    TicketingDelivery.update_all(created_at: 2.months.ago) # rubocop:disable Rails/SkipsModelValidations
    CleanUpGuestRegistrationsJob.perform_now
    assert_equal [0, 0], [EventTicket.count, TicketingDelivery.count]

    assert_equal 202, deliver
    assert_nil registration
    assert_equal 1, @event.registrations.anonymized.count
  end

  test 'if queueing fails, the next try is not taken for a repeat' do
    id = SecureRandom.uuid
    ApplyTicketingUpdateJob.stubs(:perform_later).returns(false)
    # perform_enqueued_jobs wraps the error; the ticketing site gets a 500
    assert_raises(Minitest::UnexpectedError) { deliver(delivery: id) }
    ApplyTicketingUpdateJob.unstub(:perform_later)
    assert_equal 202, deliver(delivery: id)
  end

  test 'a free registration made before the ticket is kept when the ticket is refunded or given away' do
    own, = EventRegistration.register(@event, { name: 'Amina Wanjiru', email: 'amina@example.com', consent: true })
    own.confirm!
    deliver
    deliver(payload(id: '4822', occurred_at: '2026-12-01T09:31:00Z'))
    deliver(payload(type: 'ticket.cancelled', occurred_at: '2026-12-01T10:00:00Z'))
    assert_equal 'ticketing', registration.source
    deliver(payload(type: 'ticket.updated', id: '4822', email: 'brian@example.com', occurred_at: '2026-12-01T10:00:00Z'))

    assert registration.registered?
    assert_equal ['website', []], [registration.source, registration.ticket_tiers]
    assert registration('brian@example.com').registered?
  end

  test 'a free registration that was cancelled, or never confirmed, does not outlive the ticket' do
    own, = EventRegistration.register(@event, { name: 'Amina Wanjiru', email: 'amina@example.com', consent: true })
    own.confirm!
    own.cancel!
    EventRegistration.register(@event, { name: 'Brian', email: 'brian@example.com', consent: true })
    deliver
    deliver(payload(id: '4822', email: 'brian@example.com'))
    deliver(payload(type: 'ticket.cancelled', occurred_at: '2026-12-01T10:00:00Z'))
    deliver(payload(type: 'ticket.cancelled', id: '4822', email: 'brian@example.com', occurred_at: '2026-12-01T10:00:00Z'))

    assert registration.cancelled?
    assert registration('brian@example.com').cancelled?
  end

  test 'someone who cancels here while holding a ticket stays cancelled after a refund' do
    own, = EventRegistration.register(@event, { name: 'Amina Wanjiru', email: 'amina@example.com', consent: true })
    own.confirm!
    deliver
    registration.cancel!
    deliver(payload(type: 'ticket.updated', occurred_at: '2026-12-01T09:40:00Z'))
    deliver(payload(type: 'ticket.cancelled', occurred_at: '2026-12-01T10:00:00Z'))

    assert registration.cancelled?
  end

  test 'people are told to pay with their account email, where they get tickets' do
    @event.update!(payment_status: 'paid', price_cents: 1000, ticket_url: 'https://ticketing.example/event')
    get event_url(@event)
    assert_select '#ticket-email-reminder', text: /Have an account here\?/
    get event_register_url(@event)
    assert_select '#ticket-email-reminder', text: /Have an account here\?/

    sign_in users(:member)
    { en: 'Pay with your account email', fr: 'Payez avec', sw: 'Lipa kwa barua pepe' }.each do |locale, text|
      get event_url(@event, locale:)
      assert_select '#ticket-email-reminder', text: /#{text}.*#{Regexp.escape(users(:member).email)}/
    end
  end

  test "the reminder isn't shown when the event's tickets don't reach this site" do
    @event.update!(registration_enabled: false, ticket_url: 'https://ticketing.example/event')
    get event_url(@event)
    assert_select '#get-tickets'
    assert_select '#ticket-email-reminder', count: 0
  end
end
