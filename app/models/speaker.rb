# frozen_string_literal: true

class Speaker < ApplicationRecord
  include ValidatesImage

  belongs_to :event
  belongs_to :talk_proposal, optional: true
  belongs_to :user, optional: true
  has_one_attached :photo

  validates :name, :bio, presence: true
  validates_image :photo

  # Photo for the event page: one set by organizers wins, else the resized photo
  # the speaker uploaded with their accepted proposal (nil if neither)
  def display_photo
    return photo if photo.attached?

    talk_proposal&.speaker_photo_for_display
  end
end
