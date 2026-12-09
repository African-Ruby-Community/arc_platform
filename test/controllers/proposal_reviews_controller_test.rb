# frozen_string_literal: true

require 'test_helper'

class ProposalReviewsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @event = open_cfp_event # meetup, chapter one
    @reviewer = users(:chapter_admin) # admin of chapter one, member of chapter two
    @speaker = create_test_user(email: 'review-speaker@example.com', github_username: 'reviewee')
    @proposal = create_proposal(event: @event, user: @speaker, title: 'Rails at scale', details: 'Private outline')
  end

  # --- Access ---

  test 'chapter admins of the event chapter can list and read proposals' do
    sign_in @reviewer

    get event_reviews_path(@event)
    assert_response :success
    assert_select "##{ActionView::RecordIdentifier.dom_id(@proposal)}"

    get event_review_path(@event, @proposal)
    assert_response :success
    assert_match 'Private outline', response.body
    assert_select '#speaker a[href=?]', 'https://github.com/reviewee'
  end

  test 'organization admins can review any event' do
    sign_in users(:organization_admin)
    get event_reviews_path(@event)
    assert_response :success
  end

  test 'regular members, other speakers and admins of other chapters cannot review' do
    other_event = open_cfp_event(chapter: chapters(:two)) # chapter_admin is only a member there
    create_proposal(event: other_event, user: @speaker)

    sign_in users(:member)
    get event_reviews_path(@event)
    assert_redirected_to root_path

    sign_in create_test_user(email: 'another-speaker@example.com')
    get event_review_path(@event, @proposal)
    assert_redirected_to root_path

    sign_in @reviewer
    get event_reviews_path(other_event)
    assert_redirected_to root_path
  end

  test 'event page shows the proposals link only to reviewers' do
    get event_path(@event)
    assert_select '#review-proposals', count: 0

    sign_in users(:member)
    get event_path(@event)
    assert_select '#review-proposals', count: 0

    sign_in @reviewer
    get event_path(@event)
    assert_select '#review-proposals', text: I18n.t('proposal_reviews.event_link', count: 1)
  end

  # --- Listing ---

  test 'list shows counts per status and filters by status and format' do
    lightning = create_proposal(event: @event, user: users(:member), title: 'Quick one', format: 'lightning')
    lightning.decide!('rejected')
    sign_in @reviewer

    get event_reviews_path(@event)
    assert_select '#count-submitted', text: /\(1\)/
    assert_select '#count-rejected', text: /\(1\)/

    get event_reviews_path(@event, status: 'rejected')
    assert_select "##{ActionView::RecordIdentifier.dom_id(lightning)}"
    assert_select "##{ActionView::RecordIdentifier.dom_id(@proposal)}", count: 0

    get event_reviews_path(@event, format_filter: 'talk')
    assert_select "##{ActionView::RecordIdentifier.dom_id(@proposal)}"
    assert_select "##{ActionView::RecordIdentifier.dom_id(lightning)}", count: 0
  end

  test 'list sorts by submitted date' do
    travel 1.hour
    newer = create_proposal(event: @event, user: users(:member), title: 'Newer')
    sign_in @reviewer

    get event_reviews_path(@event, sort: 'newest')
    ids = css_select('tbody tr').pluck('id')
    assert_equal [ActionView::RecordIdentifier.dom_id(newer), ActionView::RecordIdentifier.dom_id(@proposal)], ids
  end

  # --- Decisions ---

  test 'accepting records the decision, emails the speaker and creates a Speaker' do
    sign_in @reviewer

    assert_emails 1 do
      assert_difference('@event.speakers.count', 1) do
        patch event_review_path(@event, @proposal),
              params: { review: { decision: 'accepted', decision_note: 'See you there!' } }
      end
    end

    @proposal.reload
    assert @proposal.accepted?
    assert @proposal.decided_at.present?
    assert_equal 'See you there!', @proposal.decision_note

    speaker = @proposal.speaker
    assert_equal @speaker.name, speaker.name
    assert_equal @proposal.speaker_bio, speaker.bio
    assert_equal @speaker, speaker.user

    get event_path(@event)
    assert_match @speaker.name, response.body
  end

  test 'conference proposals are reviewed by organization admins only' do
    conference = open_cfp_event(event_type: 'conference') # chapter one
    proposal = create_proposal(event: conference, user: @speaker, title: 'Keynote material')

    sign_in @reviewer # admin of the host chapter
    get event_reviews_path(conference)
    assert_redirected_to root_path
    patch event_review_path(conference, proposal), params: { review: { decision: 'accepted' } }
    assert proposal.reload.submitted?

    get event_path(conference)
    assert_select '#review-proposals', count: 0

    sign_in users(:organization_admin)
    patch event_review_path(conference, proposal), params: { review: { decision: 'accepted' } }
    assert proposal.reload.accepted?

    get conferences_path
    assert_match @speaker.name, response.body
  end

  test 'under review and reject each record the decision and email the speaker' do
    sign_in @reviewer

    %w[under_review rejected].each do |decision|
      assert_emails 1 do
        patch event_review_path(@event, @proposal), params: { review: { decision: decision } }
      end
      assert_equal decision, @proposal.reload.status
      assert @proposal.decided_at.present?
    end
    assert_nil @proposal.speaker
  end

  test 'reversing an acceptance removes the Speaker' do
    sign_in @reviewer
    patch event_review_path(@event, @proposal), params: { review: { decision: 'accepted' } }

    assert_difference('@event.speakers.count', -1) do
      patch event_review_path(@event, @proposal), params: { review: { decision: 'rejected' } }
    end
    assert @proposal.reload.rejected?
  end

  test 'accepting twice does not duplicate the Speaker' do
    sign_in @reviewer
    patch event_review_path(@event, @proposal), params: { review: { decision: 'accepted' } }

    assert_no_difference('Speaker.count') do
      patch event_review_path(@event, @proposal), params: { review: { decision: 'accepted' } }
    end
  end

  test 'invalid decisions and withdrawn proposals are refused' do
    sign_in @reviewer

    patch event_review_path(@event, @proposal), params: { review: { decision: 'withdrawn' } }
    assert @proposal.reload.submitted?

    @proposal.withdraw!
    patch event_review_path(@event, @proposal), params: { review: { decision: 'accepted' } }
    assert @proposal.reload.withdrawn?
  end

  test 'non-reviewers cannot decide' do
    sign_in users(:member)
    patch event_review_path(@event, @proposal), params: { review: { decision: 'accepted' } }

    assert @proposal.reload.submitted?
  end

  test 'speaker sees the status and decision note on My talks' do
    @proposal.decide!('rejected', note: 'Great topic, maybe next year.')
    sign_in @speaker

    get talk_proposals_path
    assert_match I18n.t('talk_proposals.statuses.rejected'), response.body
    assert_match 'Great topic, maybe next year.', response.body

    get talk_proposal_path(@proposal)
    assert_select '#decision-note', text: /Great topic/
  end

  # --- Contact details ---

  test 'reviewers can email or WhatsApp the speaker' do
    @proposal.update!(contact_email: 'reach-me@example.com', whatsapp_number: '+254711222333')
    sign_in @reviewer
    get event_review_path(@event, @proposal)

    assert_select '#speaker-contact a[href=?]', 'mailto:reach-me@example.com'
    assert_select '#speaker-contact a[href=?]', 'https://wa.me/254711222333'
  end

  test 'reviewers see when no WhatsApp number was given' do
    sign_in @reviewer
    get event_review_path(@event, @proposal)

    assert_select '#speaker-contact', text: /#{I18n.t('proposal_reviews.show.no_whatsapp')}/
    assert_select '#speaker-contact a[href^="https://wa.me"]', count: 0
  end
end
