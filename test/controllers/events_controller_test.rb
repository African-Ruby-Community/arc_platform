# frozen_string_literal: true

require 'test_helper'

class EventsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @event = events(:published_upcoming)
    @chapter = chapters(:one)
    @user = users(:member)
    @chapter_admin = users(:chapter_admin) # admin of chapter one, member of chapter two
    @admin = users(:organization_admin)
  end

  def event_attributes(overrides = {})
    {
      title: 'New Event',
      description: 'New event description',
      start_datetime: 1.week.from_now,
      end_datetime: 1.week.from_now + 2.hours,
      status: 'draft',
      event_type: 'meetup',
      location_name: 'Test Location',
      payment_status: 'free',
      price_cents: 0,
      chapter_id: @chapter.id
    }.merge(overrides)
  end

  # Index action tests
  test 'should get index without authentication' do
    get events_url
    assert_response :success
  end

  test 'index should only show published events' do
    get events_url
    assert_response :success
    # Check that published events are in the response
    assert_match @event.title, response.body
    # Check that draft events are not in the response
    assert_no_match events(:draft_event).title, response.body
  end

  test 'index should filter by event type' do
    get events_url, params: { event_type: 'conference', date: 'all' }
    assert_response :success
    assert_match events(:published_past).title, response.body
    assert_no_match events(:published_upcoming).title, response.body
  end

  test 'index defaults to upcoming events' do
    get events_url
    assert_response :success
    assert_match events(:published_upcoming).title, response.body
    assert_no_match events(:published_past).title, response.body
  end

  test 'index shows past events when asked' do
    get events_url, params: { date: 'past' }
    assert_match events(:published_past).title, response.body
    assert_no_match events(:published_upcoming).title, response.body
  end

  test 'index has an event type filter' do
    get events_url
    assert_select 'select[name=event_type] option[value=workshop]'
    assert_select 'select[name=date] option[value=all]'
  end

  test 'index should filter by location' do
    get events_url, params: { location: 'Tech Hub' }
    assert_response :success
    assert_match @event.title, response.body
  end

  test 'index should filter by query' do
    get events_url, params: { query: 'Ruby' }
    assert_response :success
    assert_match @event.title, response.body
  end

  # Show action tests
  test 'should show event without authentication' do
    get event_url(@event)
    assert_response :success
  end

  test 'should show published event details' do
    get event_url(@event)
    assert_response :success
    assert_match @event.title, response.body
    assert_match @event.description, response.body
  end

  # New action tests
  test 'should get new when organization admin' do
    sign_in @admin
    get new_event_url
    assert_response :success
  end

  test 'should not get new when regular user' do
    sign_in @user
    get new_event_url
    assert_redirected_to root_path
  end

  test 'should redirect to sign in when not authenticated for new' do
    get new_event_url
    assert_redirected_to new_user_session_url
  end

  # Create action tests
  test 'should create event when organization admin' do
    sign_in @admin
    assert_difference('Event.count') do
      post events_url, params: {
        event: {
          title: 'New Event',
          description: 'New event description',
          start_datetime: 1.week.from_now,
          end_datetime: 1.week.from_now + 2.hours,
          status: 'draft',
          event_type: 'meetup',
          location_name: 'Test Location',
          payment_status: 'free',
          price_cents: 0,
          chapter_id: @chapter.id
        }
      }
    end
    assert_redirected_to event_url(Event.last)
  end

  test 'should not create event when regular user' do
    sign_in @user
    assert_no_difference('Event.count') do
      post events_url, params: {
        event: {
          title: 'New Event',
          description: 'New event description',
          start_datetime: 1.week.from_now,
          end_datetime: 1.week.from_now + 2.hours,
          status: 'draft',
          event_type: 'meetup',
          location_name: 'Test Location',
          payment_status: 'free',
          price_cents: 0,
          chapter_id: @chapter.id
        }
      }
    end
    assert_redirected_to root_path
  end

  test 'should not create event when not authenticated' do
    assert_no_difference('Event.count') do
      post events_url, params: {
        event: {
          title: 'New Event',
          description: 'New event description',
          start_datetime: 1.week.from_now,
          end_datetime: 1.week.from_now + 2.hours,
          status: 'draft',
          event_type: 'meetup',
          chapter_id: @chapter.id
        }
      }
    end
    assert_redirected_to new_user_session_url
  end

  test 'should not create event with invalid data' do
    sign_in @admin
    assert_no_difference('Event.count') do
      post events_url, params: {
        event: {
          title: '',
          description: '',
          chapter_id: @chapter.id
        }
      }
    end
    assert_response :unprocessable_entity
  end

  # Edit action tests
  test 'should get edit when authorized' do
    sign_in @chapter_admin
    get edit_event_url(@event)
    assert_response :success
  end

  test 'should not get edit when not authenticated' do
    get edit_event_url(@event)
    assert_redirected_to new_user_session_url
  end

  test 'should not get edit when not authorized' do
    other_user = User.create!(
      email: 'other@example.com',
      name: 'Other User',
      password: 'password-1234',
      confirmed_at: Time.current
    )
    sign_in other_user
    get edit_event_url(@event)
    assert_redirected_to root_path
  end

  # Update action tests
  test 'should update event when authorized' do
    sign_in @chapter_admin
    patch event_url(@event), params: {
      event: {
        title: 'Updated Title'
      }
    }
    assert_redirected_to event_url(@event)
    @event.reload
    assert_equal 'Updated Title', @event.title
  end

  test 'should not update event when not authenticated' do
    patch event_url(@event), params: {
      event: {
        title: 'Updated Title'
      }
    }
    assert_redirected_to new_user_session_url
  end

  test 'should not update event when not authorized' do
    other_user = User.create!(
      email: 'other2@example.com',
      name: 'Other User 2',
      password: 'password-1234',
      confirmed_at: Time.current
    )
    sign_in other_user
    patch event_url(@event), params: {
      event: {
        title: 'Updated Title'
      }
    }
    assert_redirected_to root_path
  end

  test 'should not update event with invalid data' do
    sign_in @chapter_admin
    patch event_url(@event), params: {
      event: {
        title: ''
      }
    }
    assert_response :unprocessable_entity
  end

  # Destroy action tests
  test 'should destroy event when authorized' do
    sign_in @chapter_admin
    assert_difference('Event.count', -1) do
      delete event_url(@event)
    end
    assert_redirected_to events_url
  end

  test 'should not destroy event when not authenticated' do
    assert_no_difference('Event.count') do
      delete event_url(@event)
    end
    assert_redirected_to new_user_session_url
  end

  test 'should not destroy event when not authorized' do
    other_user = User.create!(
      email: 'other3@example.com',
      name: 'Other User 3',
      password: 'password-1234',
      confirmed_at: Time.current
    )
    sign_in other_user
    assert_no_difference('Event.count') do
      delete event_url(@event)
    end
    assert_redirected_to root_path
  end

  # Chapter roles
  test 'regular chapter member cannot edit events in their own chapter' do
    sign_in @user
    get edit_event_url(@event)
    assert_redirected_to root_path
    assert_not_nil flash[:alert]
  end

  test 'regular chapter member cannot update events in their own chapter' do
    sign_in @user
    patch event_url(@event), params: { event: { title: 'Hijacked' } }
    assert_redirected_to root_path
    assert_not_equal 'Hijacked', @event.reload.title
  end

  test 'regular chapter member cannot destroy events in their own chapter' do
    sign_in @user
    assert_no_difference('Event.count') do
      delete event_url(@event)
    end
    assert_redirected_to root_path
  end

  test 'chapter admin can get new' do
    sign_in @chapter_admin
    get new_event_url
    assert_response :success
  end

  test 'chapter admin can create event in a chapter they administer' do
    sign_in @chapter_admin
    assert_difference('Event.count') do
      post events_url, params: { event: event_attributes }
    end
    assert_redirected_to event_url(Event.last)
  end

  test 'chapter admin cannot create event in another chapter by changing chapter_id' do
    sign_in @chapter_admin
    assert_no_difference('Event.count') do
      post events_url, params: { event: event_attributes(chapter_id: chapters(:two).id) }
    end
    assert_redirected_to root_path
  end

  test 'chapter admin cannot move an event to another chapter' do
    sign_in @chapter_admin
    patch event_url(@event), params: { event: { chapter_id: chapters(:two).id } }
    assert_redirected_to root_path
    assert_equal chapters(:one), @event.reload.chapter
  end

  test 'chapter admin cannot edit or destroy events in chapters they only belong to' do
    sign_in @chapter_admin
    draft = events(:draft_event) # chapter two

    get edit_event_url(draft)
    assert_redirected_to root_path

    assert_no_difference('Event.count') do
      delete event_url(draft)
    end
    assert_redirected_to root_path
  end

  test 'draft events are hidden from guests and regular members' do
    draft = events(:draft_event)

    get event_url(draft)
    assert_response :redirect

    sign_in @user
    get event_url(draft)
    assert_response :redirect
  end

  # Organization admin tests
  test 'organization admin can edit any event' do
    sign_in @admin
    get edit_event_url(@event)
    assert_response :success
  end

  test 'organization admin can update any event' do
    sign_in @admin
    patch event_url(@event), params: {
      event: {
        title: 'Admin Updated Title'
      }
    }
    assert_redirected_to event_url(@event)
    @event.reload
    assert_equal 'Admin Updated Title', @event.title
  end

  test 'organization admin can destroy any event' do
    sign_in @admin
    assert_difference('Event.count', -1) do
      delete event_url(@event)
    end
    assert_redirected_to events_url
  end

  test 'the price is hidden when a paid event has no amount set' do
    @event.update!(payment_status: 'paid', price_cents: 0)

    get event_url(@event)
    assert_select '#event-price', count: 0
    assert_no_match '$0.00', response.body

    get events_url
    assert_response :success
    assert_no_match '$0.00', response.body
  end

  test 'the price is shown for free events and paid events with an amount' do
    get event_url(@event)
    assert_select '#event-price', text: /Free/

    @event.update!(payment_status: 'paid', price_cents: 5000)
    get event_url(@event)
    assert_select '#event-price', text: /\$50\.00/
    get events_url
    assert_match '$50.00', response.body
  end
end
