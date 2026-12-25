# frozen_string_literal: true

require 'test_helper'

class TicketImportsControllerTest < ActionDispatch::IntegrationTest
  HEADERS = 'First Name,Last Name,Email,Ticket Type,Order No'

  setup do
    @event = events(:published_upcoming) # chapter one
    @event.update!(registration_enabled: true)
  end

  def import(*lines, headers: HEADERS)
    file = Tempfile.new(['attendees', '.csv'])
    file.write([headers, *lines].join("\n"))
    file.close
    post event_ticket_import_url(@event), params: { ticket_import: { file: Rack::Test::UploadedFile.new(file.path, 'text/csv') } }
  end

  def update(id, email: 'amina@example.com', type: 'updated', opt_in: false, tier: 'Early bird')
    TicketingUpdate.new(type:, ticket_id: id, order_id: 'ARC-1', tier:, name: 'Amina Wanjiru', email:,
                        occurred_at: Time.current, event_communication: true, future_events_opt_in: opt_in).apply_to(@event)
  end

  test "organization admins import the ticketing site's file, more than once" do
    sign_in users(:organization_admin)
    get event_attendees_url(@event)
    assert_select '#import-tickets'
    lines = ['Amina,Wanjiru,Amina@example.com,Early bird,#ARC-1', 'Amina,Wanjiru,amina@example.com,Early bird,#ARC-1', 'Brian,"O\'Neil, Jr",brian@example.com,VIP,#ARC-2']
    import(*lines)

    assert_redirected_to event_attendees_url(@event)
    follow_redirect!
    assert_select '#attendees .ticket-source', text: 'Ticket: VIP'
    assert_match '3 tickets added', response.body
    assert_equal [2, 3], [@event.registered_count, @event.tickets.count]
    assert_equal ['ARC-1'], @event.registrations.find_by(email: 'amina@example.com').tickets.pluck(:ticketing_order_id).uniq

    assert_no_difference('EventTicket.count') { import(*lines) }
  end

  test 'the webhook recognizes imported tickets, and a refunded one stays cancelled' do
    sign_in users(:organization_admin)
    import('Amina,Wanjiru,amina@example.com,Early bird,#ARC-1')
    update('4821', opt_in: true)
    ticket = @event.tickets.sole
    assert_equal '4821', ticket.ticketing_ticket_id
    assert ticket.registration.future_events_opt_in?

    update('4821', type: 'cancelled')
    import('Amina,Wanjiru,amina@example.com,Early bird,#ARC-1')
    assert ticket.registration.reload.cancelled?
    assert_equal 1, @event.tickets.count
  end

  test "an old file doesn't bring back a ticket's previous holder or kind" do
    sign_in users(:organization_admin)
    file = ['Amina,Wanjiru,amina@example.com,Early bird,#ARC-1', 'Brian,O,brian@example.com,VIP,#ARC-2']
    import(*file)
    update('4821')
    update('4821', email: 'chidi@example.com')

    assert_no_difference('EventTicket.count') { import(*file) }
    assert_equal %w[brian@example.com chidi@example.com], @event.registrations.active.pluck(:email).sort
    follow_redirect!
    assert_match 'ARC-1', css_select('.alert').text
    assert_no_match 'ARC-2', css_select('.alert').text

    update('4821', email: 'chidi@example.com', tier: 'VIP')
    assert_no_difference('EventTicket.count') { import('Chidi,O,chidi@example.com,Early bird,#ARC-1') }
  end

  test "an order's missing tickets are added when its other tickets haven't changed" do
    sign_in users(:organization_admin)
    update('4821')

    assert_difference('EventTicket.count', 1) do
      import('Amina,Wanjiru,amina@example.com,Early bird,#ARC-1', 'Brian,O,brian@example.com,Early bird,#ARC-1')
    end
  end

  test 'the webhook recognizes an imported ticket whose holder changed before it was connected' do
    sign_in users(:organization_admin)
    import('Amina,Wanjiru,amina@example.com,Early bird,#ARC-1')
    update('4821', email: 'chidi@example.com')

    assert_equal ['chidi@example.com'], @event.registrations.active.pluck(:email)
    assert_equal 1, @event.tickets.count
  end

  test 'a file with mistakes imports nothing' do
    sign_in users(:organization_admin)
    import('Amina,Wanjiru,amina@example.com,Early bird,#ARC-1', 'Brian,O,not-an-email,VIP,#ARC-2')
    assert_response :unprocessable_content
    assert_select '#ticket-import-errors li', text: /order number: 3\./

    import('a,b', headers: 'Name,Email')
    assert_select '#ticket-import-errors li', text: /needs the columns First Name/
    import("\xFF\xFE\x00")
    assert_select '#ticket-import-errors li'
    import
    assert_select '#ticket-import-errors li', text: 'The file has no tickets.'
    post event_ticket_import_url(@event)
    assert_select '#ticket-import-errors li', text: 'Choose a file.'
    assert_equal 0, EventTicket.count
  end

  test 'chapter admins and members cannot' do
    [users(:chapter_admin), users(:member)].each do |user|
      sign_in user
      get new_event_ticket_import_url(@event)
      assert_redirected_to root_url
      import('Amina,Wanjiru,amina@example.com,Early bird,#ARC-1')
      assert_redirected_to root_url
    end
    assert_equal 0, EventTicket.count
  end

  test 'the pages work in every language' do
    sign_in users(:organization_admin)
    update('4821')
    @event.update!(ticketing_tested_at: Time.current)
    { fr: ['Importer des billets', 'Billet: Early bird'], sw: ['Ingiza tiketi', 'Tiketi: Early bird'] }.each do |locale, (heading, source)|
      get new_event_ticket_import_url(@event, locale:)
      assert_select 'h1', heading
      assert_no_match(/translation.missing/i, css_select('main').to_html)
      get event_attendees_url(@event, locale:)
      assert_select '.ticket-source', text: source
      assert_no_match(/translation.missing/i, css_select('main').to_html)
    end
  end

  test 'the CSV of attendees says where they came from' do
    sign_in users(:organization_admin)
    update('4821')
    get event_attendees_url(@event, format: :csv)
    assert_equal ['ticketing', 'Early bird'], CSV.parse(response.body, headers: true).first.values_at('source', 'ticket')
  end
end
