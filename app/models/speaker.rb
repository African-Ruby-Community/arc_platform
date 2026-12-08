# frozen_string_literal: true

class Speaker < ApplicationRecord
  belongs_to :event
  belongs_to :talk_proposal, optional: true
  belongs_to :user, optional: true
  has_one_attached :photo

  validates :name, :bio, presence: true
end
