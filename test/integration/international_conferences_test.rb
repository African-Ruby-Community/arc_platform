# frozen_string_literal: true

require 'test_helper'

class InternationalConferencesTest < ActionDispatch::IntegrationTest
  def international_conference(**attrs)
    open_cfp_event(title: 'Ruby Conf Africa', event_type: 'conference', international: true, chapter: nil,
                   ticket_url: 'https://tickets.example.com/rca', **attrs)
  end

  # --- Model rules ---

  test 'international conferences need no chapter; other events still do' do
    assert international_conference.persisted?

    meetup = Event.new(title: 'No chapter', description: 'x', start_datetime: 1.week.from_now,
                       end_datetime: 1.week.from_now + 1.hour, event_type: 'meetup')
    assert_not meetup.valid?
    assert meetup.errors.key?(:chapter)
  end

  test 'only conferences can be international' do
    event = Event.new(title: 'Intl meetup', description: 'x', start_datetime: 1.week.from_now,
                      end_datetime: 1.week.from_now + 1.hour, event_type: 'meetup', international: true)
    assert_not event.valid?
    assert event.errors.key?(:international)
  end

  test 'ticket url must be http(s)' do
    event = international_conference
    event.ticket_url = 'javascript:alert(1)'
    assert_not event.valid?
  end

  test 'organizer is ARC for international conferences' do
    assert_equal 'African Ruby Community', international_conference.organizer_name
  end

  # --- Who manages them ---

  test 'chapter admins cannot manage international conferences, even hosted by their chapter' do
    hosted = international_conference(chapter: chapters(:one))
    ability = Ability.new(users(:chapter_admin))

    assert ability.cannot?(:update, hosted)
    assert ability.can?(:read, hosted) # published
    assert Ability.new(users(:organization_admin)).can?(:update, hosted)
  end

  test 'organization admins create an international conference with ticket tiers' do
    sign_in users(:organization_admin)

    assert_difference -> { TicketTier.count }, 2 do
      post events_path, params: { event: {
        title: 'Ruby Conf Africa 2027', description: 'Pan-African Ruby conference',
        start_datetime: 2.months.from_now, end_datetime: 2.months.from_now + 2.days,
        status: 'published', event_type: 'conference', international: '1', chapter_id: '',
        ticket_url: 'https://tickets.example.com/rca27',
        ticket_tiers_attributes: {
          '0' => { name: 'Student', price: '20', currency: 'USD', position: '1' },
          '1' => { name: 'Regular', price: '150', currency: 'USD', position: '2' },
          '2' => { name: '', price: '', currency: '' } # blank row ignored
        }
      } }
    end

    event = Event.find_by!(title: 'Ruby Conf Africa 2027')
    assert event.international?
    assert_nil event.chapter
    assert_equal [2000, 15_000], event.ticket_tiers.map(&:price_cents)
  end

  test 'speakers typed into the event form are saved' do
    sign_in users(:organization_admin)
    post events_path, params: { event: {
      title: 'With speakers', description: 'x', start_datetime: 1.month.from_now,
      end_datetime: 1.month.from_now + 2.hours, status: 'published', event_type: 'meetup',
      chapter_id: chapters(:one).id,
      speakers_attributes: { '0' => { name: 'Amina', bio: 'Rubyist' } }
    } }
    assert_equal ['Amina'], Event.find_by!(title: 'With speakers').speakers.map(&:name)
  end

  test 'chapter admins cannot mark their event international' do
    sign_in users(:chapter_admin)

    post events_path, params: { event: {
      title: 'Sneaky intl', description: 'x', start_datetime: 2.months.from_now,
      end_datetime: 2.months.from_now + 2.hours, status: 'published', event_type: 'conference',
      international: '1', chapter_id: chapters(:one).id
    } }

    event = Event.find_by(title: 'Sneaky intl')
    assert event, 'the event is still created, as a chapter conference'
    assert_not event.international?
  end

  test 'event form shows the international option only to organization admins' do
    sign_in users(:chapter_admin)
    get new_event_path
    assert_select 'input[name="event[international]"]', count: 0
    assert_select 'input[name="event[ticket_url]"]'

    sign_in users(:organization_admin)
    get new_event_path
    assert_select 'input[name="event[international]"]'
  end

  # --- Public pages ---

  test 'event page lists ticket tiers and links to the ticketing platform' do
    event = international_conference
    event.ticket_tiers.create!(name: 'Student', price: 5000, currency: 'KES', description: 'Valid student ID')
    event.ticket_tiers.create!(name: 'Corporate', price: 299.99, currency: 'USD')

    get event_path(event)
    assert_response :success
    assert_select '#tickets', text: /Student.*KES 5,000/m
    assert_select '#tickets', text: /USD 299.99/
    assert_select 'a#get-tickets[href=?][target=_blank]', 'https://tickets.example.com/rca'
    assert_match 'African Ruby Community', response.body
  end

  test 'conferences page features the international conference and lists chapter ones separately' do
    intl = international_conference
    intl.ticket_tiers.create!(name: 'Student', price: 20)
    second = international_conference(title: 'Ruby Conf Africa West', start_datetime: 2.months.from_now,
                                      end_datetime: 2.months.from_now + 1.day)

    get conferences_path
    assert_response :success
    assert_select 'h1', text: intl.title # featured
    assert_select '#international-conferences', text: /#{second.title}/
    assert_match events(:upcoming_conference).title, response.body # chapter conference
  end
end
