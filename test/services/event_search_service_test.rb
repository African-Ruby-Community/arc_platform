# frozen_string_literal: true

require 'test_helper'

class EventSearchServiceTest < ActiveSupport::TestCase
  def setup
    @chapter = chapters(:one)
  end

  # **Feature: events-conferences-chapters, Property 5: Event search filtering consistency**
  # **Validates: Requirements 2.5**
  # Property: For any search query with filters applied, all returned events should match the specified filter criteria
  test 'property: search results match all specified filter criteria' do
    # Test with 50 random filter combinations to verify the property holds
    50.times do |i|
      # Create a diverse set of test events with random attributes
      events_data = []
      5.times do |j|
        event_type = %w[meetup conference workshop].sample
        location = ["Tech Hub #{rand(1..10)}", "Community Center #{rand(1..10)}", 'Online'].sample
        days_offset = rand(-30..30)
        start_time = Time.current + days_offset.days
        end_time = start_time + rand(1..8).hours

        event = Event.create!(
          title: "#{event_type.capitalize} Event #{i}-#{j}",
          description: "Description for #{event_type} event",
          start_datetime: start_time,
          end_datetime: end_time,
          status: 'published',
          event_type: event_type,
          location_name: location,
          chapter: @chapter
        )
        events_data << event
      end

      # Test case 1: Filter by event_type
      test_event_type = %w[meetup conference workshop].sample
      results = EventSearchService.new(event_type: test_event_type).call

      results.each do |event|
        assert_equal test_event_type, event.event_type,
                     "Event #{event.id} with type '#{event.event_type}' should not appear in results filtered by '#{test_event_type}'"
      end

      # Test case 2: Filter by location
      test_location = 'Tech Hub'
      results = EventSearchService.new(location: test_location).call

      results.each do |event|
        location_match = event.location_name&.include?(test_location) ||
                         event.chapter.location&.include?(test_location)
        assert location_match,
               "Event #{event.id} with location '#{event.location_name}' and chapter location '#{event.chapter.location}' should match filter '#{test_location}'"
      end

      # Test case 3: Filter by query (title or description)
      test_query = 'meetup'
      results = EventSearchService.new(query: test_query).call

      results.each do |event|
        query_match = event.title.downcase.include?(test_query.downcase) ||
                      event.description.downcase.include?(test_query.downcase)
        assert query_match,
               "Event #{event.id} with title '#{event.title}' and description '#{event.description}' should match query '#{test_query}'"
      end

      # Test case 4: Filter by date (upcoming)
      results = EventSearchService.new(date: 'upcoming').call

      results.each do |event|
        assert event.end_datetime > Time.current,
               "Event #{event.id} with end_datetime '#{event.end_datetime}' should not have ended for 'upcoming' filter"
      end

      # Test case 5: Filter by date (past)
      results = EventSearchService.new(date: 'past').call

      results.each do |event|
        assert event.end_datetime <= Time.current,
               "Event #{event.id} with end_datetime '#{event.end_datetime}' should have ended for 'past' filter"
      end

      # Test case 6: Multiple filters combined
      combined_type = 'conference'
      combined_date = 'upcoming'
      results = EventSearchService.new(event_type: combined_type, date: combined_date).call

      results.each do |event|
        assert_equal combined_type, event.event_type,
                     "Event #{event.id} should match event_type filter '#{combined_type}'"
        assert event.end_datetime > Time.current,
               "Event #{event.id} should match date filter '#{combined_date}'"
      end

      # Clean up
      events_data.each(&:destroy)
    end
  end

  # Additional unit tests for specific filter behaviors
  test 'filters by query in title' do
    event = Event.create!(
      title: 'Ruby Meetup',
      description: 'A great event',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    results = EventSearchService.new(query: 'Ruby').call
    assert_includes results, event

    event.destroy
  end

  test 'filters by query in description' do
    event = Event.create!(
      title: 'Tech Event',
      description: 'Learn about Ruby programming',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    results = EventSearchService.new(query: 'Ruby').call
    assert_includes results, event

    event.destroy
  end

  test 'filters by event_type' do
    conference = Event.create!(
      title: 'Tech Conference',
      description: 'Annual conference',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'conference',
      chapter: @chapter
    )

    meetup = Event.create!(
      title: 'Tech Meetup',
      description: 'Monthly meetup',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    results = EventSearchService.new(event_type: 'conference').call
    assert_includes results, conference
    assert_not_includes results, meetup

    conference.destroy
    meetup.destroy
  end

  test 'filters by location in event location_name' do
    event = Event.create!(
      title: 'Tech Event',
      description: 'Great event',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      location_name: 'Tech Hub Downtown',
      chapter: @chapter
    )

    results = EventSearchService.new(location: 'Tech Hub').call
    assert_includes results, event

    event.destroy
  end

  test 'filters by date - upcoming' do
    upcoming_event = Event.create!(
      title: 'Future Event',
      description: 'Happening soon',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    past_event = Event.create!(
      title: 'Past Event',
      description: 'Already happened',
      start_datetime: 1.day.ago,
      end_datetime: 1.day.ago + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    results = EventSearchService.new(date: 'upcoming').call
    assert_includes results, upcoming_event
    assert_not_includes results, past_event

    upcoming_event.destroy
    past_event.destroy
  end

  test 'filters by date - past' do
    upcoming_event = Event.create!(
      title: 'Future Event',
      description: 'Happening soon',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    past_event = Event.create!(
      title: 'Past Event',
      description: 'Already happened',
      start_datetime: 1.day.ago,
      end_datetime: 1.day.ago + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    results = EventSearchService.new(date: 'past').call
    assert_not_includes results, upcoming_event
    assert_includes results, past_event

    upcoming_event.destroy
    past_event.destroy
  end

  test 'returns only published events' do
    published_event = Event.create!(
      title: 'Published Event',
      description: 'Visible event',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    draft_event = Event.create!(
      title: 'Draft Event',
      description: 'Hidden event',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'draft',
      event_type: 'meetup',
      chapter: @chapter
    )

    results = EventSearchService.new({}).call
    assert_includes results, published_event
    assert_not_includes results, draft_event

    published_event.destroy
    draft_event.destroy
  end

  test 'orders events by start_datetime' do
    event1 = Event.create!(
      title: 'Event 1',
      description: 'First event',
      start_datetime: 3.days.from_now,
      end_datetime: 3.days.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    event2 = Event.create!(
      title: 'Event 2',
      description: 'Second event',
      start_datetime: 1.day.from_now,
      end_datetime: 1.day.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    event3 = Event.create!(
      title: 'Event 3',
      description: 'Third event',
      start_datetime: 2.days.from_now,
      end_datetime: 2.days.from_now + 2.hours,
      status: 'published',
      event_type: 'meetup',
      chapter: @chapter
    )

    results = EventSearchService.new({}).call
    event_ids = results.pluck(:id)

    assert_equal [event2.id, event3.id, event1.id], event_ids & [event1.id, event2.id, event3.id]

    event1.destroy
    event2.destroy
    event3.destroy
  end

  # --- Issue #200 ---

  def create_event(title:, start:, **attrs)
    Event.create!(
      { title: title, description: "#{title} description", start_datetime: start, end_datetime: start + 2.hours,
        status: 'published', event_type: 'meetup', chapter: @chapter }.merge(attrs)
    )
  end

  def search(**params)
    EventSearchService.new(params).call.to_a
  end

  test 'percent and underscore in the query match literally' do
    discount = create_event(title: '100% Ruby', start: 1.day.from_now)
    other = create_event(title: '1000 Rubies', start: 1.day.from_now)
    snake = create_event(title: 'snake_case talk', start: 1.day.from_now)
    camel = create_event(title: 'snakeXcase talk', start: 1.day.from_now)

    assert_equal [discount], search(query: '100%') & [discount, other]
    assert_equal [snake], search(query: 'snake_case') & [snake, camel]
  end

  test 'percent in location matches literally' do
    venue = create_event(title: 'A', start: 1.day.from_now, location_name: '50% Hub')
    other = create_event(title: 'B', start: 1.day.from_now, location_name: '500 Hub')

    assert_equal [venue], search(location: '50%') & [venue, other]
  end

  test 'event_type filter applies' do
    workshop = create_event(title: 'W', start: 1.day.from_now, event_type: 'workshop')
    meetup = create_event(title: 'M', start: 1.day.from_now)

    results = search(event_type: 'workshop')
    assert_includes results, workshop
    assert_not_includes results, meetup
  end

  test 'this_week includes an event at 23:00 local time on the last day of the week' do
    Time.use_zone('Africa/Nairobi') do
      travel_to Time.zone.local(2026, 12, 9, 10) do # Wednesday
        sunday_night = create_event(title: 'Sunday night', start: Time.zone.local(2026, 12, 13, 23))
        next_monday = create_event(title: 'Next Monday', start: Time.zone.local(2026, 12, 14, 0, 30))

        results = search(date: 'this_week')
        assert_includes results, sunday_night
        assert_not_includes results, next_monday
      end
    end
  end

  test 'this_month includes an event at 23:00 local time on the last day of the month' do
    Time.use_zone('Africa/Nairobi') do
      travel_to Time.zone.local(2026, 12, 9, 10) do
        new_years_eve = create_event(title: 'NYE', start: Time.zone.local(2026, 12, 31, 23))
        new_year = create_event(title: 'New Year', start: Time.zone.local(2027, 1, 1, 0, 30))

        results = search(date: 'this_month')
        assert_includes results, new_years_eve
        assert_not_includes results, new_year
      end
    end
  end

  test 'today respects the app time zone' do
    Time.use_zone('Africa/Nairobi') do
      travel_to Time.zone.local(2026, 12, 9, 0, 15) do
        # 01:00 EAT on the 9th is 22:00 UTC on the 8th
        early_today = create_event(title: 'Early', start: Time.zone.local(2026, 12, 9, 1))
        late_yesterday = create_event(title: 'Late', start: Time.zone.local(2026, 12, 8, 21),
                                      end_datetime: Time.zone.local(2026, 12, 8, 23, 30))
        past_midnight = create_event(title: 'Past midnight', start: Time.zone.local(2026, 12, 8, 23),
                                     end_datetime: Time.zone.local(2026, 12, 9, 1))

        results = search(date: 'today')
        assert_includes results, early_today
        assert_not_includes results, late_yesterday
        assert_includes results, past_midnight, 'still running after midnight'
      end
    end
  end

  test 'country filter matches the chosen country only' do
    kenya = countries(:one)
    rwanda = countries(:two)
    @chapter.update!(country: kenya)
    chapters(:two).update!(country: rwanda)
    nairobi = create_event(title: 'Nairobi', start: 1.day.from_now)
    kigali = create_event(title: 'Kigali', start: 1.day.from_now, chapter: chapters(:two))

    results = search(country: kenya.id.to_s)
    assert_includes results, nairobi
    assert_not_includes results, kigali
  end

  test 'country and location filters combine' do
    @chapter.update!(country: countries(:one))
    hub = create_event(title: 'Hub', start: 1.day.from_now, location_name: 'iHub')
    elsewhere = create_event(title: 'Else', start: 1.day.from_now, location_name: 'Somewhere')

    results = search(country: countries(:one).id.to_s, location: 'ihub')
    assert_includes results, hub
    assert_not_includes results, elsewhere
  end

  test 'no date filter lists only upcoming events, soonest first' do
    later = create_event(title: 'Later', start: 3.days.from_now)
    sooner = create_event(title: 'Sooner', start: 1.day.from_now)
    past = create_event(title: 'Past', start: 1.day.ago)

    results = search
    assert_not_includes results, past
    assert_equal [sooner, later], results & [sooner, later]
    assert(results.each_cons(2).all? { |a, b| a.start_datetime <= b.start_datetime })
  end

  test 'past events are listed newest first' do
    older = create_event(title: 'Older', start: 5.days.ago)
    newer = create_event(title: 'Newer', start: 1.day.ago)

    results = search(date: 'past')
    assert_equal [newer, older], results & [newer, older]
    assert(results.each_cons(2).all? { |a, b| a.start_datetime >= b.start_datetime })
  end

  test 'all lists past and upcoming events in ascending order' do
    past = create_event(title: 'Past', start: 1.day.ago)
    future = create_event(title: 'Future', start: 1.day.from_now)

    assert_equal [past, future], search(date: 'all') & [past, future]
  end

  test 'an event in progress stays upcoming until it ends' do
    travel_to Time.zone.local(2026, 12, 9, 12) do
      conference = create_event(title: 'Two day conf', start: Time.zone.local(2026, 12, 8, 9),
                                end_datetime: Time.zone.local(2026, 12, 9, 17))
      finished = create_event(title: 'Morning meetup', start: Time.zone.local(2026, 12, 9, 8),
                              end_datetime: Time.zone.local(2026, 12, 9, 11))

      assert_includes search, conference
      assert_not_includes search(date: 'past'), conference
      assert_includes search(date: 'today'), conference
      assert_includes search(date: 'past'), finished
      assert_not_includes search, finished
    end
  end

  test 'unknown date filter falls back to upcoming' do
    past = create_event(title: 'Past', start: 1.day.ago)
    assert_not_includes search(date: 'whenever'), past
  end
end
