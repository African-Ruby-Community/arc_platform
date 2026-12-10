# frozen_string_literal: true

require 'test_helper'

# Publishing, unpublishing and archiving from the event page, and the
# "Your drafts" list on the events page.
class EventStatusTest < ActionDispatch::IntegrationTest
  setup do
    @draft = events(:draft_event).tap { |event| event.update!(chapter: chapters(:one)) } # chapter_admin's chapter
    @published = events(:published_upcoming) # chapter one
  end

  test 'the event page shows status and actions only to people who can edit it' do
    get event_url(@published)
    assert_select '#event-manage-bar', count: 0

    sign_in users(:member)
    get event_url(@published)
    assert_select '#event-manage-bar', count: 0

    sign_in users(:chapter_admin)
    get event_url(@draft)
    assert_select '#event-manage-bar' do
      assert_select '#event-status[data-status=draft]', text: 'Draft'
      assert_select '#edit-event[href=?]', edit_event_path(@draft)
      assert_select '#event-status-published', text: 'Publish'
      assert_select '#event-status-archived', text: 'Archive'
      assert_select '#event-status-draft', count: 0
    end
  end

  test 'a chapter admin publishes, unpublishes and archives an event' do
    sign_in users(:chapter_admin)

    patch event_status_url(@draft, status: 'published')
    assert_redirected_to event_url(@draft)
    assert_equal 'published', @draft.reload.status
    follow_redirect!
    assert_select '#event-status[data-status=published]'

    patch event_status_url(@draft, status: 'draft')
    assert_equal 'draft', @draft.reload.status

    patch event_status_url(@draft, status: 'archived')
    assert_equal 'archived', @draft.reload.status
  end

  test 'people who cannot edit the event cannot change its status' do
    other_chapter_draft = events(:draft_event).tap { |event| event.update!(chapter: chapters(:two)) }

    patch event_status_url(other_chapter_draft, status: 'published')
    assert_redirected_to new_user_session_url

    sign_in users(:member)
    patch event_status_url(@published, status: 'archived')
    assert_redirected_to root_url
    assert_equal 'published', @published.reload.status

    sign_in users(:chapter_admin) # member, not admin, of chapter two
    patch event_status_url(other_chapter_draft, status: 'published')
    assert_equal 'draft', other_chapter_draft.reload.status
  end

  test 'an unknown status or an invalid event is refused with a message' do
    sign_in users(:chapter_admin)

    patch event_status_url(@draft, status: 'deleted')
    assert_redirected_to event_url(@draft)
    assert_equal 'Unknown status.', flash[:alert]

    @draft.update_columns(title: '') # rubocop:disable Rails/SkipsModelValidations -- saved before validation existed
    patch event_status_url(@draft, status: 'published')
    assert_equal 'draft', @draft.reload.status
    assert_match "Title can't be blank", flash[:alert]
  end

  test 'the events page lists the drafts the viewer can edit' do
    get events_url
    assert_select '#your-drafts', count: 0

    sign_in users(:member)
    get events_url
    assert_select '#your-drafts', count: 0

    sign_in users(:chapter_admin)
    get events_url
    assert_select '#your-drafts' do
      assert_select "##{dom_id(@draft, :draft)} a[href=?]", event_path(@draft)
      assert_select "##{dom_id(@draft, :draft)} a[href=?]", edit_event_path(@draft)
    end

    @draft.update!(chapter: chapters(:two)) # not their chapter any more
    get events_url
    assert_select '#your-drafts', count: 0

    sign_in users(:organization_admin)
    get events_url
    assert_select "#your-drafts ##{dom_id(@draft, :draft)}"
  end
end
