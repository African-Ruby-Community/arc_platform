# frozen_string_literal: true

require 'application_system_test_case'

class ProposalReviewsTest < ApplicationSystemTestCase
  test 'a chapter admin accepts a proposal and the speaker appears on the event' do
    event = open_cfp_event
    speaker = create_test_user(email: 'system-reviewee@example.com', name: 'Zawadi Speaker')
    proposal = create_proposal(event: event, user: speaker, title: 'Turbo Native in Kenya')
    sign_in users(:chapter_admin)

    visit event_path(event)
    click_on I18n.t('proposal_reviews.event_link', count: 1)
    click_on proposal.title

    fill_in I18n.t('proposal_reviews.show.note'), with: 'Welcome aboard!'
    click_on I18n.t('proposal_reviews.show.accept')

    assert_text I18n.t('proposal_reviews.flash.decided', status: I18n.t('talk_proposals.statuses.accepted'))

    visit event_path(event)
    assert_text 'Zawadi Speaker'
  end
end
