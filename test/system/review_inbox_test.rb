# frozen_string_literal: true

require 'application_system_test_case'

# A chapter admin opens "Review talks" from the navbar and goes on to an
# event's proposals, without Motor Admin.
class ReviewInboxTest < ApplicationSystemTestCase
  test 'reviewing proposals from the inbox' do
    event = open_cfp_event(title: 'Nairuby December meetup')
    proposal = create_proposal(event: event, user: users(:member), title: 'Hotwire Native')

    sign_in users(:chapter_admin)
    visit root_path
    find('#main-navbar .dropdown-end button').click
    find('#nav-review-inbox').click

    assert_selector 'h1', text: 'Review talks'
    within("#inbox_event_#{event.id}") do
      assert_selector '.new-count', text: '1 new'
      click_on 'Nairuby December meetup'
    end

    assert_current_path event_reviews_path(event)
    assert_text proposal.title
  end
end
