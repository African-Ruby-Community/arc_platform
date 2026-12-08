# frozen_string_literal: true

require 'test_helper'

class TalkProposalTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @event = open_cfp_event
    @user = create_test_user(email: 'speaker@example.com')
  end

  test 'valid proposal is submitted with a timestamp' do
    proposal = create_proposal(event: @event, user: @user)

    assert proposal.submitted?
    assert proposal.submitted_at.present?
  end

  test 'requires title, abstract and bio, and validates choices' do
    proposal = TalkProposal.new(event: @event, user: @user, format: 'keynote', level: 'guru', delivery: 'carrier pigeon')

    assert_not proposal.valid?
    %i[title abstract speaker_bio format level delivery].each do |attr|
      assert proposal.errors[attr].any?, "expected an error on #{attr}"
    end
  end

  test 'enforces character limits' do
    proposal = TalkProposal.new(proposal_attributes(title: 'x' * (TalkProposal::TITLE_MAX + 1),
                                                    abstract: 'x' * (TalkProposal::ABSTRACT_MAX + 1),
                                                    speaker_bio: 'x' * (TalkProposal::BIO_MAX + 1))
                                  .merge(event: @event, user: @user))

    assert_not proposal.valid?
    assert proposal.errors[:title].any?
    assert proposal.errors[:abstract].any?
    assert proposal.errors[:speaker_bio].any?
  end

  test 'cannot be submitted after the CFP closes' do
    travel_to @event.cfp_closes_at + 1.minute do
      proposal = TalkProposal.new(proposal_attributes.merge(event: @event, user: @user))

      assert_not proposal.valid?
      assert_includes proposal.errors[:base], I18n.t('activerecord.errors.models.talk_proposal.attributes.base.cfp_closed')
    end
  end

  test 'editable only while submitted and the CFP is open' do
    proposal = create_proposal(event: @event, user: @user)
    assert proposal.editable?

    travel_to(@event.cfp_closes_at + 1.minute) { assert_not proposal.editable? }

    proposal.withdraw!
    assert_not proposal.editable?
  end

  test 'last_bio_for returns the most recent bio' do
    create_proposal(event: @event, user: @user, speaker_bio: 'Old bio')
    travel 1.minute
    create_proposal(event: open_cfp_event, user: @user, speaker_bio: 'New bio')

    assert_equal 'New bio', TalkProposal.last_bio_for(@user)
  end

  # --- Reviews ---

  test 'decide! keeps the event speaker in step with the decision' do
    proposal = create_proposal(event: @event, user: @user)

    proposal.decide!('accepted', note: 'Welcome')
    assert_equal 'Welcome', proposal.decision_note
    assert_equal [proposal.speaker], @event.speakers.to_a

    proposal.decide!('under_review')
    assert_nil proposal.reload.speaker
    assert_empty @event.speakers.reload
  end

  test 'withdrawing an accepted proposal removes its speaker' do
    proposal = create_proposal(event: @event, user: @user)
    proposal.decide!('accepted')

    assert_difference('Speaker.count', -1) { proposal.withdraw! }
  end

  test 'decide! rejects unknown decisions' do
    proposal = create_proposal(event: @event, user: @user)
    assert_raises(ArgumentError) { proposal.decide!('withdrawn') }
  end

  test 'withdrawable while submitted, under review or accepted, until the event starts' do
    proposal = create_proposal(event: @event, user: @user)
    travel_to(@event.cfp_closes_at + 1.minute) do
      assert_not proposal.editable?
      assert proposal.withdrawable?, 'CFP closed is not a reason to stay'

      %w[under_review accepted].each do |status|
        proposal.update!(status: status)
        assert proposal.withdrawable?, status
      end
      proposal.update!(status: 'rejected')
      assert_not proposal.withdrawable?
    end

    proposal.update!(status: 'accepted')
    travel_to(@event.start_datetime + 1.minute) { assert_not proposal.withdrawable? }
  end

  test 'decide! with the same decision again sends no second email' do
    proposal = create_proposal(event: @event, user: @user)

    assert_emails(1) { proposal.decide!('accepted', note: 'Welcome') }
    assert_emails(0) { proposal.decide!('accepted', note: 'Welcome') }
    assert_emails(1) { proposal.decide!('accepted', note: 'Welcome, see you there') }
  end

  test 'deleting an account removes its speaker slots on upcoming events only' do
    upcoming = create_proposal(event: @event, user: @user)
    upcoming.decide!('accepted')
    past_event = open_cfp_event
    past = create_proposal(event: past_event, user: @user)
    past.decide!('accepted')
    past_event.update_columns(start_datetime: 2.months.ago, end_datetime: 2.months.ago + 3.hours) # rubocop:disable Rails/SkipsModelValidations

    @user.destroy!

    assert_not Speaker.exists?(event_id: @event.id), 'upcoming slot removed'
    past_speaker = Speaker.find_by!(event_id: past_event.id)
    assert_nil past_speaker.user_id
  end
end
