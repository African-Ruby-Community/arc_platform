# frozen_string_literal: true

require 'test_helper'

class TalkProposalsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @event = open_cfp_event
    @speaker = create_test_user(email: 'talker@example.com') # no chapter
  end

  # --- Event page ---

  test 'event page shows submit button while the CFP is open' do
    sign_in @speaker
    get event_path(@event)

    assert_select '#cfp a[href=?]', new_event_talk_proposal_path(@event), text: /#{I18n.t('talk_proposals.cfp.submit')}/
    assert_select '#submit-sign-in-hint', count: 0
  end

  test 'guests see the submit button with a sign in or sign up note' do
    get event_path(@event)

    assert_select '#cfp a[href=?]', new_event_talk_proposal_path(@event), text: /#{I18n.t('talk_proposals.cfp.submit')}/
    assert_select '#cfp #submit-sign-in-hint', text: I18n.t('cfps.sign_in_hint')
  end

  test 'no CFP box when the CFP is closed or not set' do
    get event_path(events(:published_upcoming))
    assert_select '#cfp', count: 0

    travel_to(@event.cfp_closes_at + 1.minute) do
      get event_path(@event)
      assert_select '#cfp', count: 0
    end
  end

  test 'conferences page shows an open CFP' do
    conference = open_cfp_event(event_type: 'conference')
    get conferences_path

    assert_match I18n.t('talk_proposals.cfp.open_until', date: conference.cfp_closes_at.strftime('%Y-%m-%d %H:%M %Z')),
                 response.body
  end

  # --- Submitting ---

  test 'guests are sent to sign in and brought back to the form' do
    get new_event_talk_proposal_path(@event)
    assert_redirected_to new_user_session_path

    with_turnstile(success: true) do
      post user_session_path, params: { user: { email: @speaker.email, password: TEST_PASSWORD },
                                        'cf-turnstile-response': 'token' }
    end
    assert_redirected_to new_event_talk_proposal_path(@event)
  end

  test 'a signed-in user without a chapter can submit and gets a confirmation email' do
    sign_in @speaker

    get new_event_talk_proposal_path(@event)
    assert_response :success

    assert_emails 1 do
      assert_difference('TalkProposal.count', 1) do
        post event_talk_proposals_path(@event), params: { talk_proposal: proposal_attributes }
      end
    end

    proposal = TalkProposal.last
    assert_redirected_to talk_proposal_path(proposal)
    assert_equal @speaker, proposal.user
    assert proposal.submitted?
  end

  test 'status cannot be set by the speaker' do
    sign_in @speaker
    post event_talk_proposals_path(@event), params: { talk_proposal: proposal_attributes.merge(status: 'accepted') }

    assert TalkProposal.last.submitted?
  end

  test 'form is prefilled with the last bio' do
    create_proposal(event: open_cfp_event, user: @speaker, speaker_bio: 'Prefilled bio')
    sign_in @speaker

    get new_event_talk_proposal_path(@event)
    assert_select 'textarea[name=?]', 'talk_proposal[speaker_bio]', text: 'Prefilled bio'
  end

  test 'invalid proposal re-renders the form' do
    sign_in @speaker
    assert_no_difference('TalkProposal.count') do
      post event_talk_proposals_path(@event), params: { talk_proposal: proposal_attributes(title: '') }
    end
    assert_response :unprocessable_content
  end

  test 'submissions after the CFP closes are rejected' do
    sign_in @speaker

    travel_to(@event.cfp_closes_at + 1.minute) do
      assert_no_difference('TalkProposal.count') do
        post event_talk_proposals_path(@event), params: { talk_proposal: proposal_attributes }
      end
      assert_redirected_to event_path(@event)
      assert_equal I18n.t('talk_proposals.flash.cfp_closed'), flash[:alert]
    end
  end

  test 'cannot submit to a draft event' do
    draft = open_cfp_event(status: 'draft')
    sign_in @speaker

    post event_talk_proposals_path(draft), params: { talk_proposal: proposal_attributes }
    assert_response :not_found
  end

  # --- My talks ---

  test 'my talks lists only my proposals' do
    mine = create_proposal(event: @event, user: @speaker, title: 'Mine')
    theirs = create_proposal(event: @event, user: users(:member), title: 'Theirs')
    sign_in @speaker

    get talk_proposals_path

    assert_select "##{ActionView::RecordIdentifier.dom_id(mine)}"
    assert_select "##{ActionView::RecordIdentifier.dom_id(theirs)}", count: 0
  end

  test "speakers can't see anyone else's proposal" do
    theirs = create_proposal(event: @event, user: users(:member))
    sign_in @speaker

    get talk_proposal_path(theirs)
    assert_redirected_to root_path

    patch talk_proposal_path(theirs), params: { talk_proposal: { title: 'Hijacked' } }
    assert_not_equal 'Hijacked', theirs.reload.title

    patch withdraw_talk_proposal_path(theirs)
    assert theirs.reload.submitted?
  end

  test 'speaker can edit and withdraw while submitted and the CFP is open' do
    proposal = create_proposal(event: @event, user: @speaker)
    sign_in @speaker

    get edit_talk_proposal_path(proposal)
    assert_response :success

    patch talk_proposal_path(proposal), params: { talk_proposal: { title: 'Better title' } }
    assert_redirected_to talk_proposal_path(proposal)
    assert_equal 'Better title', proposal.reload.title

    patch withdraw_talk_proposal_path(proposal)
    assert_redirected_to talk_proposals_path
    assert proposal.reload.withdrawn?
  end

  test 'speaker cannot edit after the CFP closes' do
    proposal = create_proposal(event: @event, user: @speaker)
    sign_in @speaker

    travel_to(@event.cfp_closes_at + 1.minute) do
      get talk_proposal_path(proposal)
      assert_response :success
      assert_select 'a[href=?]', edit_talk_proposal_path(proposal), count: 0

      patch talk_proposal_path(proposal), params: { talk_proposal: { title: 'Too late' } }
      assert_redirected_to root_path
      assert_not_equal 'Too late', proposal.reload.title
    end
  end

  # --- Organizers ---

  test 'organizers can set a CFP window on an event' do
    sign_in users(:organization_admin)
    opens = 1.day.from_now.change(sec: 0)
    closes = 3.days.from_now.change(sec: 0) # fixture event starts in a week

    patch event_path(events(:published_upcoming)), params: {
      event: { cfp_opens_at: opens, cfp_closes_at: closes, cfp_description: 'Ruby topics welcome' }
    }

    event = events(:published_upcoming).reload
    assert_in_delta opens, event.cfp_opens_at, 1
    assert_in_delta closes, event.cfp_closes_at, 1
    assert_equal 'Ruby topics welcome', event.cfp_description
  end

  test 'accepted speaker can withdraw and leaves the speaker list' do
    proposal = create_proposal(event: open_cfp_event, user: @speaker)
    proposal.decide!('accepted')
    sign_in @speaker

    get talk_proposal_path(proposal)
    assert_select '#withdraw-proposal'
    assert_select 'a[href=?]', edit_talk_proposal_path(proposal), count: 0

    assert_difference('Speaker.count', -1) { patch withdraw_talk_proposal_path(proposal) }
    assert proposal.reload.withdrawn?
  end

  # --- Contact details ---

  test 'the form asks for contact details, prefilled from the account' do
    @speaker.update_columns(phone_number: '254700111222') # rubocop:disable Rails/SkipsModelValidations
    sign_in @speaker
    get new_event_talk_proposal_path(@event)

    assert_select '#contact-details' do
      assert_select 'input[name=?][value=?][required]', 'talk_proposal[contact_email]', @speaker.email
      assert_select 'input[name=?][value=?]:not([required])', 'talk_proposal[whatsapp_number]', '+254700111222'
    end
  end

  test 'submitting saves contact details; the speaker sees their own' do
    sign_in @speaker
    post event_talk_proposals_path(@event), params: {
      talk_proposal: proposal_attributes(contact_email: 'me@example.com', whatsapp_number: '+254 700 111 222')
    }

    proposal = TalkProposal.last
    assert_equal 'me@example.com', proposal.contact_email
    assert_equal '+254700111222', proposal.whatsapp_number

    get talk_proposal_path(proposal)
    assert_select '#contact-details', text: /me@example.com/
    assert_select '#contact-details', text: /\+254700111222/
  end

  test 'an invalid WhatsApp number shows the form again with the error' do
    sign_in @speaker
    assert_no_difference 'TalkProposal.count' do
      post event_talk_proposals_path(@event), params: { talk_proposal: proposal_attributes(whatsapp_number: '0712345678') }
    end

    assert_response :unprocessable_content
    assert_includes response.body, I18n.t('activerecord.errors.models.talk_proposal.attributes.whatsapp_number.invalid')
  end

  test 'contact details never appear on public pages, even once the talk is accepted' do
    proposal = create_proposal(event: @event, user: @speaker, contact_email: 'private-contact@example.com',
                               whatsapp_number: '+254799888777')
    proposal.decide!('accepted')

    [event_path(@event), events_path, cfps_path, cfp_path(@event), conferences_path].each do |path|
      get path
      assert_response :success
      assert_not_includes response.body, 'private-contact@example.com', "#{path} shows the contact email"
      assert_not_includes response.body, '254799888777', "#{path} shows the WhatsApp number"
    end
  end
end
