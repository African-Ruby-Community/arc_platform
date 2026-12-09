# frozen_string_literal: true

# Direct upload endpoint for speaker photos: the browser asks here for a signed
# storage URL, then sends the file straight to storage (not through this
# server). Unlike Rails' default endpoint, it requires a signed-in accepted
# speaker and refuses files that are too big or not images before anything is
# uploaded.
class SpeakerPhotoUploadsController < ActiveStorage::DirectUploadsController
  before_action :authenticate_user!
  before_action :authorize_speaker
  before_action :check_file

  private

  def authorize_speaker
    proposal = TalkProposal.find(params[:talk_proposal_id])
    head :forbidden unless Ability.new(current_user).can?(:update_photo, proposal)
  end

  def check_file
    blob = params.require(:blob)
    return if TalkProposal::PHOTO_CONTENT_TYPES.include?(blob[:content_type]) &&
              blob[:byte_size].to_i.between?(1, TalkProposal::PHOTO_MAX_SIZE)

    render json: { error: I18n.t('speaker_photos.errors.invalid_file', max: TalkProposal::PHOTO_MAX_SIZE / 1.megabyte) },
           status: :unprocessable_content
  end
end
