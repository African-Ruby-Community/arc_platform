# frozen_string_literal: true

# A talk submitted by a signed-in user to an event's call for proposals.
# Anyone with an account can submit; no chapter membership is needed.
class TalkProposal < ApplicationRecord
  FORMATS = %w[lightning talk workshop].freeze
  LEVELS = %w[beginner intermediate advanced].freeze
  DELIVERIES = %w[in_person online].freeze
  STATUSES = %w[submitted under_review accepted rejected withdrawn].freeze
  # What reviewers can set
  DECISIONS = %w[under_review accepted rejected].freeze

  TITLE_MAX = 150
  ABSTRACT_MAX = 2_000
  DETAILS_MAX = 5_000
  BIO_MAX = 1_000
  NOTE_MAX = 2_000
  EMAIL_MAX = 254
  # International format: + then 8 to 15 digits, no leading zero
  WHATSAPP_FORMAT = /\A\+[1-9]\d{7,14}\z/
  PHOTO_CONTENT_TYPES = %w[image/jpeg image/png image/webp].freeze
  PHOTO_MAX_SIZE = 10.megabytes

  # Associations
  belongs_to :event
  belongs_to :user
  # The event speaker created when the proposal is accepted
  has_one :speaker, dependent: :nullify
  # High-resolution photo, asked for once the talk is accepted. Uploaded straight
  # to storage; the site shows the :display variant, made once in the background.
  has_one_attached :speaker_photo do |attachable|
    attachable.variant :display, resize_to_limit: [600, 600], format: :webp, preprocessed: true
  end

  # Validations
  validates :title, presence: true, length: { maximum: TITLE_MAX }
  validates :abstract, presence: true, length: { maximum: ABSTRACT_MAX }
  validates :details, length: { maximum: DETAILS_MAX }
  validates :speaker_bio, presence: true, length: { maximum: BIO_MAX }
  validates :format, inclusion: { in: FORMATS }
  validates :level, inclusion: { in: LEVELS }
  validates :delivery, inclusion: { in: DELIVERIES }
  validates :status, inclusion: { in: STATUSES }
  validates :decision_note, length: { maximum: NOTE_MAX }
  validates :contact_email, presence: true, length: { maximum: EMAIL_MAX },
                            format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :whatsapp_number, format: { with: WHATSAPP_FORMAT, allow_blank: true }
  validates :speaker_photo, content_type: PHOTO_CONTENT_TYPES, size: { less_than_or_equal_to: PHOTO_MAX_SIZE }
  validate :cfp_must_be_open, on: :create

  # Callbacks
  before_create -> { self.submitted_at ||= Time.current }

  normalizes :contact_email, with: ->(email) { email.strip.downcase }
  # Keep + and digits only: "+254 712-345 (678)" -> "+254712345678"
  normalizes :whatsapp_number, with: ->(number) { number.gsub(/[^\d+]/, '').presence }

  # Scopes
  scope :recent_first, -> { order(created_at: :desc) }
  scope :active, -> { where.not(status: 'withdrawn') }

  STATUSES.each do |value|
    define_method(:"#{value}?") { status == value }
  end

  # The speaker can still change or withdraw it
  # Speakers edit while the proposal is submitted and the CFP is open
  def editable?
    submitted? && event.cfp_open?
  end

  # Speakers can pull out (also once accepted or under review) until the event starts
  WITHDRAWABLE_STATUSES = %w[submitted under_review accepted].freeze
  def withdrawable?
    WITHDRAWABLE_STATUSES.include?(status) && event.start_datetime > Time.current
  end

  def withdraw!
    transaction do
      update!(status: 'withdrawn')
      speaker&.destroy!
    end
    speaker_photo.purge_later if speaker_photo.attached?
  end

  # Accepted speakers add or replace their photo until the event ends
  def photo_editable?
    accepted? && event.end_datetime > Time.current
  end

  # Still to do after acceptance
  def photo_missing?
    accepted? && !speaker_photo.attached?
  end

  # Reviewers can decide on anything the speaker hasn't withdrawn
  def reviewable?
    !withdrawn?
  end

  # Records a reviewer decision (under review, accepted, rejected) and keeps the
  # event's speakers in step: accepting creates the Speaker, any other decision
  # removes it. Decisions can be changed; each one notifies the speaker.
  def decide!(decision, note: nil)
    raise ArgumentError, "unknown decision #{decision.inspect}" unless DECISIONS.include?(decision)
    # Same decision again (double click, resubmitted form): no second email
    return if status == decision && decision_note == note.presence

    transaction do
      update!(status: decision, decision_note: note.presence, decided_at: Time.current)
      decision == 'accepted' ? sync_speaker! : speaker&.destroy!
    end
    # Photos are only kept for speakers who are on the programme
    speaker_photo.purge_later if decision == 'rejected' && speaker_photo.attached?

    TalkProposalMailer.deliver_safely(TalkProposalMailer.with(proposal: self).status_changed)
  end

  # Bio from the speaker's most recent proposal, to prefill the next one
  def self.last_bio_for(user)
    where(user: user).recent_first.pick(:speaker_bio)
  end

  # Contact details for a new proposal: from the speaker's last proposal, else
  # from the account (the profile phone number is asked "with country code",
  # often without the +)
  def self.contact_defaults_for(user)
    email, whatsapp = where(user: user).recent_first.pick(:contact_email, :whatsapp_number)
    phone = user.phone_number.to_s.gsub(/[^\d+]/, '')
    phone = "+#{phone}" unless phone.start_with?('+')
    { contact_email: email || user.email, whatsapp_number: whatsapp || phone[WHATSAPP_FORMAT] }
  end

  # wa.me link for organizers (digits only)
  def whatsapp_url
    "https://wa.me/#{whatsapp_number.delete('+')}" if whatsapp_number.present?
  end

  private

  def sync_speaker!
    record = speaker || build_speaker(event: event)
    record.update!(name: user.name, bio: speaker_bio, user: user)
    self.speaker = record
  end

  def cfp_must_be_open
    return if event.nil? || event.cfp_open?

    errors.add(:base, :cfp_closed)
  end
end
