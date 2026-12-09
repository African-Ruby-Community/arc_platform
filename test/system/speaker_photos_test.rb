# frozen_string_literal: true

require 'application_system_test_case'

# An accepted speaker uploads their photo: the browser checks it, uploads it
# straight to storage (direct upload), and the form attaches it.
class SpeakerPhotosTest < ApplicationSystemTestCase
  setup do
    @speaker = create_test_user(email: 'system-photo@example.com')
    @proposal = create_proposal(event: open_cfp_event, user: @speaker)
    @proposal.decide!('accepted')
    sign_in @speaker
  end

  test 'uploading a speaker photo' do
    visit talk_proposal_path(@proposal)
    click_on I18n.t('speaker_photos.show.add')

    assert_button I18n.t('speaker_photos.edit.submit'), disabled: true
    attach_file 'talk_proposal[speaker_photo]', file_fixture('speaker.jpg')
    click_on I18n.t('speaker_photos.edit.submit')

    assert_text I18n.t('speaker_photos.flash.saved')
    assert_text I18n.t('speaker_photos.show.added')
    assert @proposal.reload.speaker_photo.attached?
  end

  test 'files that are not images are refused before uploading' do
    visit edit_talk_proposal_speaker_photo_path(@proposal)

    attach_file 'talk_proposal[speaker_photo]', file_fixture('not_an_image.txt')

    assert_text I18n.t('speaker_photos.errors.type')
    assert_button I18n.t('speaker_photos.edit.submit'), disabled: true
  end
end
