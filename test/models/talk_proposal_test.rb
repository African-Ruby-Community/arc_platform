# frozen_string_literal: true

require 'test_helper'

class TalkProposalTest < ActiveSupport::TestCase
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
end
