# frozen_string_literal: true

# A talk submitted by a signed-in user to an event's call for proposals.
# Anyone with an account can submit; no chapter membership is needed.
class TalkProposal < ApplicationRecord
  FORMATS = %w[lightning talk workshop].freeze
  LEVELS = %w[beginner intermediate advanced].freeze
  DELIVERIES = %w[in_person online].freeze
  STATUSES = %w[submitted under_review accepted rejected withdrawn].freeze

  TITLE_MAX = 150
  ABSTRACT_MAX = 2_000
  DETAILS_MAX = 5_000
  BIO_MAX = 1_000

  # Associations
  belongs_to :event
  belongs_to :user

  # Validations
  validates :title, presence: true, length: { maximum: TITLE_MAX }
  validates :abstract, presence: true, length: { maximum: ABSTRACT_MAX }
  validates :details, length: { maximum: DETAILS_MAX }
  validates :speaker_bio, presence: true, length: { maximum: BIO_MAX }
  validates :format, inclusion: { in: FORMATS }
  validates :level, inclusion: { in: LEVELS }
  validates :delivery, inclusion: { in: DELIVERIES }
  validates :status, inclusion: { in: STATUSES }
  validate :cfp_must_be_open, on: :create

  # Callbacks
  before_create -> { self.submitted_at ||= Time.current }

  # Scopes
  scope :recent_first, -> { order(created_at: :desc) }

  STATUSES.each do |value|
    define_method(:"#{value}?") { status == value }
  end

  # The speaker can still change or withdraw it
  def editable?
    submitted? && event.cfp_open?
  end

  def withdraw!
    update!(status: 'withdrawn')
  end

  # Bio from the speaker's most recent proposal, to prefill the next one
  def self.last_bio_for(user)
    where(user: user).recent_first.pick(:speaker_bio)
  end

  private

  def cfp_must_be_open
    return if event.nil? || event.cfp_open?

    errors.add(:base, :cfp_closed)
  end
end
