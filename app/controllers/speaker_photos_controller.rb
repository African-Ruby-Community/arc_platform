# frozen_string_literal: true

# Accepted speakers add or replace their photo for the event page and the
# organizers. The file itself is uploaded by the browser straight to storage
# (SpeakerPhotoUploadsController); this form only attaches the uploaded blob.
class SpeakerPhotosController < ApplicationController
  before_action :set_proposal

  # GET /talk_proposals/:talk_proposal_id/speaker_photo/edit
  def edit; end

  # PATCH /talk_proposals/:talk_proposal_id/speaker_photo
  def update
    photo = params.dig(:talk_proposal, :speaker_photo)
    return redirect_to(edit_talk_proposal_speaker_photo_path(@proposal), alert: t('speaker_photos.flash.missing')) if photo.blank?

    @proposal.speaker_photo.attach(photo)
    if @proposal.save
      redirect_to talk_proposal_path(@proposal), notice: t('speaker_photos.flash.saved')
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def set_proposal
    @proposal = TalkProposal.find(params[:talk_proposal_id])
    authorize! :update_photo, @proposal
  end
end
