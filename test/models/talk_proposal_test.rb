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

  test 'deleting an accepted proposal removes its speaker from upcoming events only' do
    upcoming = create_proposal(event: @event, user: @user)
    upcoming.decide!('accepted')
    past_event = open_cfp_event
    past = create_proposal(event: past_event, user: @user)
    past.decide!('accepted')
    past_event.update_columns(start_datetime: 2.months.ago, end_datetime: 2.months.ago + 3.hours) # rubocop:disable Rails/SkipsModelValidations

    upcoming.destroy!
    past.reload.destroy!

    assert_empty @event.speakers.reload, 'upcoming event no longer lists the speaker'
    past_speaker = Speaker.find_by!(event_id: past_event.id)
    assert_nil past_speaker.talk_proposal_id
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

  # --- Contact details ---

  test 'contact email is required and must be valid' do
    proposal = open_cfp_event.talk_proposals.new(proposal_attributes(contact_email: '').merge(user: users(:member)))
    assert_not proposal.valid?
    assert proposal.errors.of_kind?(:contact_email, :blank)

    proposal.contact_email = 'not-an-email'
    assert_not proposal.valid?
    assert proposal.errors.of_kind?(:contact_email, :invalid)

    proposal.contact_email = '  Speaker@Example.COM '
    assert proposal.valid?
    assert_equal 'speaker@example.com', proposal.contact_email
  end

  test 'WhatsApp is optional, normalized, and needs the country code' do
    proposal = open_cfp_event.talk_proposals.new(proposal_attributes.merge(user: users(:member)))
    assert proposal.valid?
    assert_nil proposal.whatsapp_number

    proposal.whatsapp_number = '+254 712-345 (678)'
    assert proposal.valid?
    assert_equal '+254712345678', proposal.whatsapp_number
    assert_equal 'https://wa.me/254712345678', proposal.whatsapp_url

    proposal.whatsapp_number = '0712 345 678' # no country code
    assert_not proposal.valid?
    assert proposal.errors.of_kind?(:whatsapp_number, :invalid)

    proposal.whatsapp_number = '   '
    assert proposal.valid?
    assert_nil proposal.whatsapp_number
  end

  test 'contact defaults come from the account, then from the last proposal' do
    user = users(:member) # phone_number 2547111111111 (no +)
    assert_equal({ contact_email: user.email, whatsapp_number: '+2547111111111' }, TalkProposal.contact_defaults_for(user))

    user.update_columns(phone_number: '0711 111 111') # rubocop:disable Rails/SkipsModelValidations
    assert_nil TalkProposal.contact_defaults_for(user)[:whatsapp_number], 'no guessing of country codes'

    create_proposal(event: open_cfp_event, user: user, contact_email: 'talks@example.com', whatsapp_number: '+255700000000')
    assert_equal({ contact_email: 'talks@example.com', whatsapp_number: '+255700000000' },
                 TalkProposal.contact_defaults_for(user))
  end

  # --- Speaker photo ---

  def accepted_proposal
    create_proposal(event: open_cfp_event, user: users(:member)).tap { |proposal| proposal.decide!('accepted') }
  end

  def photo_upload(name = 'speaker.jpg', type = 'image/jpeg')
    { io: file_fixture(name).open, filename: name, content_type: type }
  end

  test 'speaker photos must be JPEG, PNG or WebP up to 10 MB' do
    proposal = accepted_proposal

    proposal.speaker_photo.attach(photo_upload)
    assert proposal.valid?

    proposal.speaker_photo.attach(photo_upload('not_an_image.txt', 'text/plain'))
    assert_not proposal.valid?
    assert proposal.errors[:speaker_photo].any?

    too_big = ActiveStorage::Blob.create_and_upload!(**photo_upload)
    too_big.update_columns(byte_size: TalkProposal::PHOTO_MAX_SIZE + 1) # rubocop:disable Rails/SkipsModelValidations
    proposal.speaker_photo.attach(too_big)
    assert_not proposal.valid?
    assert proposal.errors[:speaker_photo].any?
  end

  test 'photos can be added while accepted and until the event ends' do
    proposal = create_proposal(event: open_cfp_event, user: users(:member))
    assert_not proposal.photo_editable?

    proposal.decide!('accepted')
    assert proposal.photo_editable?
    assert proposal.photo_missing?

    proposal.event.update_columns(start_datetime: 2.days.ago, end_datetime: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    assert_not proposal.reload.photo_editable?
  end

  test 'the photo is removed when the proposal is withdrawn or rejected' do
    [->(p) { p.withdraw! }, ->(p) { p.decide!('rejected') }].each do |remove|
      proposal = accepted_proposal
      proposal.speaker_photo.attach(photo_upload)
      proposal.save!

      perform_enqueued_jobs { remove.call(proposal) }

      assert_not proposal.reload.speaker_photo.attached?
    end
  end

  test 'event speakers show the proposal photo unless organizers set one' do
    proposal = accepted_proposal
    speaker = proposal.speaker
    assert_nil speaker.display_photo

    proposal.speaker_photo.attach(photo_upload)
    proposal.save!
    assert_kind_of ActiveStorage::VariantWithRecord, speaker.reload.display_photo

    speaker.photo.attach(photo_upload('speaker.png', 'image/png'))
    assert_equal speaker.photo, speaker.display_photo
  end

  test 'without an image library the original photo is shown instead of a broken variant' do
    proposal = accepted_proposal
    assert_nil proposal.speaker_photo_for_display

    proposal.speaker_photo.attach(photo_upload)
    proposal.save!
    assert_kind_of ActiveStorage::VariantWithRecord, proposal.speaker_photo_for_display

    ActiveStorage.stubs(:variant_transformer).returns(nil)
    assert_equal proposal.speaker_photo, proposal.speaker_photo_for_display
  end
end
