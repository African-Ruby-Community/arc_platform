# frozen_string_literal: true

require 'test_helper'

class SpeakerPhotosControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @speaker = create_test_user(email: 'photo-speaker@example.com')
    @event = open_cfp_event
    @proposal = create_proposal(event: @event, user: @speaker)
    @proposal.decide!('accepted')
  end

  # --- Upload page ---

  test 'accepted speakers can open the photo page and upload a photo' do
    sign_in @speaker
    get edit_talk_proposal_speaker_photo_path(@proposal)

    assert_response :success
    assert_select 'input[type=file][accept=?][data-direct-upload-url=?]',
                  TalkProposal::PHOTO_CONTENT_TYPES.join(','), talk_proposal_speaker_photo_uploads_url(@proposal)

    patch talk_proposal_speaker_photo_path(@proposal),
          params: { talk_proposal: { speaker_photo: fixture_file_upload('speaker.jpg', 'image/jpeg') } }

    assert_redirected_to talk_proposal_path(@proposal)
    assert @proposal.reload.speaker_photo.attached?
  end

  test 'a direct-uploaded blob is attached by its signed id' do
    blob = ActiveStorage::Blob.create_and_upload!(io: file_fixture('speaker.png').open, filename: 'speaker.png',
                                                  content_type: 'image/png')
    sign_in @speaker
    patch talk_proposal_speaker_photo_path(@proposal), params: { talk_proposal: { speaker_photo: blob.signed_id } }

    assert_equal blob, @proposal.reload.speaker_photo.blob
  end

  test 'files that are not images are refused' do
    sign_in @speaker
    patch talk_proposal_speaker_photo_path(@proposal),
          params: { talk_proposal: { speaker_photo: fixture_file_upload('not_an_image.txt', 'text/plain') } }

    assert_response :unprocessable_content
    assert_not @proposal.reload.speaker_photo.attached?
  end

  test 'submitting without a file asks for one' do
    sign_in @speaker
    patch talk_proposal_speaker_photo_path(@proposal), params: { talk_proposal: { speaker_photo: '' } }

    assert_redirected_to edit_talk_proposal_speaker_photo_path(@proposal)
  end

  test 'only the speaker, only once accepted, and only until the event ends' do
    sign_in users(:member)
    get edit_talk_proposal_speaker_photo_path(@proposal)
    assert_redirected_to root_path

    pending = create_proposal(event: @event, user: @speaker)
    sign_in @speaker
    get edit_talk_proposal_speaker_photo_path(pending)
    assert_redirected_to root_path

    @event.update_columns(start_datetime: 2.days.ago, end_datetime: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    get edit_talk_proposal_speaker_photo_path(@proposal)
    assert_redirected_to root_path
  end

  # --- Direct upload endpoint ---

  def blob_params(byte_size: 200_000, content_type: 'image/jpeg')
    { blob: { filename: 'me.jpg', byte_size: byte_size, checksum: Digest::MD5.base64digest('x'), content_type: content_type } }
  end

  test 'the upload endpoint gives accepted speakers a storage URL' do
    sign_in @speaker
    post talk_proposal_speaker_photo_uploads_path(@proposal), params: blob_params, as: :json

    assert_response :success
    assert response.parsed_body.dig('direct_upload', 'url').present?
    assert response.parsed_body['signed_id'].present?
  end

  test 'the upload endpoint refuses large files and non-images before anything is uploaded' do
    sign_in @speaker

    assert_no_difference 'ActiveStorage::Blob.count' do
      post talk_proposal_speaker_photo_uploads_path(@proposal),
           params: blob_params(byte_size: TalkProposal::PHOTO_MAX_SIZE + 1), as: :json
      assert_response :unprocessable_content

      post talk_proposal_speaker_photo_uploads_path(@proposal), params: blob_params(content_type: 'application/pdf'), as: :json
      assert_response :unprocessable_content
    end
  end

  test 'the upload endpoint needs a signed-in accepted speaker' do
    post talk_proposal_speaker_photo_uploads_path(@proposal), params: blob_params, as: :json
    assert_response :unauthorized

    sign_in users(:member)
    post talk_proposal_speaker_photo_uploads_path(@proposal), params: blob_params, as: :json
    assert_response :forbidden
  end

  # --- Where the photo shows up ---

  test 'the proposal page asks for the photo while it is missing' do
    sign_in @speaker
    get talk_proposal_path(@proposal)
    assert_select '#speaker-photo a[href=?]', edit_talk_proposal_speaker_photo_path(@proposal),
                  text: I18n.t('speaker_photos.show.add')

    @proposal.speaker_photo.attach(fixture_file_upload('speaker.jpg', 'image/jpeg'))
    get talk_proposal_path(@proposal)
    assert_select '#speaker-photo a', text: I18n.t('speaker_photos.show.replace')
  end

  test 'the acceptance email links to the photo page' do
    proposal = create_proposal(event: @event, user: @speaker, title: 'Second talk')
    proposal.decide!('accepted')

    mail = ActionMailer::Base.deliveries.last
    assert_includes mail.html_part.body.to_s, edit_talk_proposal_speaker_photo_url(proposal, host: 'localhost:3000')
    assert_includes mail.text_part.body.to_s, edit_talk_proposal_speaker_photo_url(proposal, host: 'localhost:3000')
  end

  test 'reviewers can download the original, and see when it is missing' do
    sign_in users(:chapter_admin) # admin of the event's chapter
    get event_review_path(@event, @proposal)
    assert_select '#speaker-photo', text: /#{I18n.t('speaker_photos.review.missing')}/

    @proposal.speaker_photo.attach(fixture_file_upload('speaker.jpg', 'image/jpeg'))
    get event_review_path(@event, @proposal)
    assert_select '#speaker-photo a#download-original[href*="disposition=attachment"]'
  end

  test 'the event page shows the resized photo, not the original' do
    @proposal.speaker_photo.attach(fixture_file_upload('speaker.jpg', 'image/jpeg'))
    get event_path(@event)

    assert_select 'img[alt=?][src*="/representations/"]', @speaker.name
  end
end
