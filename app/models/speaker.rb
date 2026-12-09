# frozen_string_literal: true

class Speaker < ApplicationRecord
  belongs_to :event
  belongs_to :talk_proposal, optional: true
  belongs_to :user, optional: true
  has_one_attached :photo

  validates :name, :bio, presence: true

  # Photo for the event page: one set by organizers wins, else the resized photo
  # the speaker uploaded with their accepted proposal (nil if neither)
  def display_photo
    return photo if photo.attached?

    proposal_photo = talk_proposal&.speaker_photo
    proposal_photo.variant(:display) if proposal_photo&.attached?
  end
end
