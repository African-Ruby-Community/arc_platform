# frozen_string_literal: true

require 'test_helper'

class ReviewInboxControllerTest < ActionDispatch::IntegrationTest
  setup do
    @chapter_admin = users(:chapter_admin) # admin of chapter one
    @org_admin = users(:organization_admin)
    @speaker = users(:member)

    # Chapter one meetup with an open call: 2 new, 1 accepted
    @busy_meetup = open_cfp_event(title: 'Busy meetup')
    2.times { |i| create_proposal(event: @busy_meetup, user: @speaker, title: "New talk #{i}") }
    create_proposal(event: @busy_meetup, user: @speaker, title: 'Accepted talk').decide!('accepted')

    # Chapter one meetup with an open call and nothing new
    @quiet_meetup = open_cfp_event(title: 'Quiet meetup')
    create_proposal(event: @quiet_meetup, user: @speaker).decide!('rejected')

    # Chapter one conference: org admins only
    @conference = open_cfp_event(title: 'Big conference', event_type: 'conference')
    create_proposal(event: @conference, user: @speaker)
  end

  test 'guests are sent to sign in' do
    get review_inbox_path
    assert_redirected_to new_user_session_path
  end

  test 'members who review nothing are turned away and see no nav link' do
    sign_in @speaker
    get review_inbox_path
    assert_redirected_to root_path

    get root_path
    assert_select '#nav-review-inbox', count: 0
  end

  test 'chapter admins see their chapter meetups, new proposals first, but not conferences' do
    sign_in @chapter_admin
    get review_inbox_path

    assert_response :success
    ids = css_select('#review-inbox > li').pluck('id')
    assert_equal "inbox_event_#{@busy_meetup.id}", ids.first
    assert_includes ids, "inbox_event_#{@quiet_meetup.id}"
    assert_not_includes ids, "inbox_event_#{@conference.id}"

    assert_select "#inbox_event_#{@busy_meetup.id}" do
      assert_select 'a[href=?]', event_reviews_path(@busy_meetup), text: 'Busy meetup'
      assert_select '.new-count', text: '2 new'
      assert_select 'a[data-status=submitted]', text: /\(2\)/
      assert_select 'a[data-status=accepted]', text: /\(1\)/
    end
    assert_select "#inbox_event_#{@quiet_meetup.id} .new-count", count: 0
  end

  test 'organization admins see conferences too' do
    sign_in @org_admin
    get review_inbox_path

    assert_select "#inbox_event_#{@conference.id}"
    assert_select "#inbox_event_#{@busy_meetup.id}"
  end

  test 'the navbar shows reviewers how many proposals are new' do
    sign_in @chapter_admin
    get root_path
    assert_select '#nav-review-inbox[href=?]', review_inbox_path do
      assert_select '.badge', text: '2' # the two submitted proposals; accepted and rejected ones aren't new
    end
  end

  test 'filters by event type and call status, and hides past events by default' do
    # Proposals can only be made while the call is open, so move the event into the past afterwards
    past = open_cfp_event(title: 'Past meetup')
    create_proposal(event: past, user: @speaker)
    past.update_columns(start_datetime: 2.months.ago, end_datetime: 2.months.ago + 2.hours, # rubocop:disable Rails/SkipsModelValidations
                        cfp_opens_at: 3.months.ago, cfp_closes_at: 10.weeks.ago)

    sign_in @org_admin
    get review_inbox_path
    assert_select "#inbox_event_#{past.id}", count: 0

    get review_inbox_path(include_past: '1')
    assert_select "#inbox_event_#{past.id}"

    get review_inbox_path(include_past: '1', cfp: 'closed')
    assert_select "#inbox_event_#{past.id}"
    assert_select "#inbox_event_#{@busy_meetup.id}", count: 0

    get review_inbox_path(event_type: 'conference')
    assert_select '#review-inbox > li', count: 1
    assert_select "#inbox_event_#{@conference.id}"
  end

  test 'empty state' do
    TalkProposal.delete_all
    Event.update_all(cfp_opens_at: nil, cfp_closes_at: nil) # rubocop:disable Rails/SkipsModelValidations

    sign_in @chapter_admin
    get review_inbox_path
    assert_select '#review-inbox-empty', text: I18n.t('review_inbox.empty')
  end

  test 'the inbox uses the same number of queries however many events it lists' do
    sign_in @org_admin
    get review_inbox_path # warm up: the first request after sign in loads the session differently
    few = count_queries { get review_inbox_path }

    3.times do |i|
      event = open_cfp_event(title: "Extra #{i}", chapter: chapters(:two))
      create_proposal(event: event, user: @speaker)
    end
    many = count_queries { get review_inbox_path }

    assert_select '#review-inbox > li', count: 6
    assert_equal few, many
  end

  private

  def count_queries(&)
    ActiveRecord::Base.connection.clear_query_cache
    count = 0
    counter = lambda do |*, payload|
      count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:cached]
    end
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
    count
  end
end
