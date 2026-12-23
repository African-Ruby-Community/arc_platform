# frozen_string_literal: true

class Event < ApplicationRecord
  include EventRegistrationSettings
  include EventMaterialsSharing

  EVENT_TYPES = %w[meetup conference workshop].freeze
  # draft: only its organizers see it; published: public; archived: hidden
  STATUSES = %w[draft published archived].freeze

  # Associations
  # Times are stored in UTC; the event's time zone (IANA name) is used to read
  # form input and to display them (see EventTimesHelper)
  DEFAULT_TIME_ZONE = 'Africa/Nairobi'
  TIME_ATTRIBUTES = (%i[start_datetime end_datetime cfp_opens_at cfp_closes_at] +
                     EventRegistrationSettings::REGISTRATION_TIMES).freeze

  # Zone for an IANA name ("Africa/Lagos"), falling back to Nairobi
  def self.time_zone_for(name)
    ActiveSupport::TimeZone[name.to_s.presence || DEFAULT_TIME_ZONE] || ActiveSupport::TimeZone[DEFAULT_TIME_ZONE]
  end

  # International (African) conferences are run by ARC itself, not a chapter
  belongs_to :chapter, optional: true
  has_many :speakers, dependent: :destroy
  has_many :ticket_tiers, -> { order(:position, :price_cents) }, dependent: :destroy, inverse_of: :event
  has_many :talk_proposals, dependent: :destroy
  has_many :messages, -> { order(created_at: :desc) }, class_name: 'EventMessage', dependent: :destroy, inverse_of: :event
  has_one_attached :image

  accepts_nested_attributes_for :speakers, allow_destroy: true, reject_if: :all_blank
  accepts_nested_attributes_for :ticket_tiers, allow_destroy: true,
                                               reject_if: ->(attrs) { attrs['name'].blank? && attrs['id'].blank? }

  # Geocoding - automatically gets lat/lng from location_name
  geocoded_by :location_name
  # Callbacks
  before_validation :generate_slug, on: :create
  after_validation :geocode, if: ->(obj) { obj.location_name.present? && obj.location_name_changed? }

  # Validations
  validates :title, :description, :start_datetime, :end_datetime, :status, :event_type, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :event_type, inclusion: { in: EVENT_TYPES }
  validates :payment_status, inclusion: { in: %w[free paid] }
  validates :slug, presence: true, uniqueness: true
  validates :chapter, presence: { message: :required }, unless: :international? # "must exist", as belongs_to
  validates :ticket_url, format: { with: %r{\Ahttps?://\S+\z}, allow_blank: true }
  include ValidatesImage

  validates_image :image
  validate :international_only_for_conferences
  validate :time_zone_is_known
  validate :end_datetime_after_start_datetime
  validate :cfp_window_is_valid

  # Scopes
  scope :published, -> { where(status: 'published') }
  scope :conferences, -> { where(event_type: 'conference') }
  # An event stays upcoming until it ends, so events in progress (day 2 of a
  # conference) are still listed with the upcoming ones
  scope :upcoming, -> { where('end_datetime > ?', Time.current) }
  scope :past, -> { where(end_datetime: ..Time.current) }
  # Events taking place at some point in the range (multi-day events included)
  scope :during, ->(range) { where(start_datetime: ..range.end).where(end_datetime: range.begin..) }
  scope :international, -> { where(international: true) }
  scope :chapter_level, -> { where(international: false) }
  # Calls for proposals: open now, and announced but not open yet
  scope :cfp_open, -> { published.where(cfp_opens_at: ..Time.current, cfp_closes_at: Time.current..) }
  scope :cfp_opening_soon, -> { published.where(cfp_opens_at: Time.current..) }

  # Override to_param to use slug in URLs
  # Drafts this ability may edit (chapter admins: their chapters; organization
  # admins: all), soonest first
  def self.drafts_editable_by(ability)
    accessible_by(ability, :update).where(status: 'draft').includes(:chapter).order(:start_datetime)
  end

  def to_param
    slug
  end

  # The call for proposals is open: published, both dates set, and now within the window
  def cfp_open?(at = Time.current)
    status == 'published' && cfp_opens_at.present? && cfp_closes_at.present? &&
      at.between?(cfp_opens_at, cfp_closes_at)
  end

  def time_zone
    self.class.time_zone_for(timezone)
  end

  # Who runs it: the chapter, or ARC for international conferences
  def organizer_name
    chapter&.name || I18n.t('events.organizer.arc')
  end

  # Check if event has coordinates for map display
  # A price to show: "Free", or a paid event's set amount. A paid event with
  # no amount yet shows no price at all rather than "$0.00".
  def price_known?
    payment_status == 'free' || price_cents.to_i.positive?
  end

  def mappable?
    latitude.present? && longitude.present?
  end

  private

  def generate_slug
    return if slug.present? || title.blank?

    base_slug = title.parameterize
    candidate_slug = base_slug
    counter = 1

    while Event.exists?(slug: candidate_slug)
      candidate_slug = "#{base_slug}-#{counter}"
      counter += 1
    end

    self.slug = candidate_slug
  end

  def time_zone_is_known
    errors.add(:timezone, :inclusion) unless ActiveSupport::TimeZone[timezone.to_s]
  end

  def international_only_for_conferences
    return unless international? && event_type != 'conference'

    errors.add(:international, :only_conferences)
  end

  def cfp_window_is_valid
    return if cfp_opens_at.blank? && cfp_closes_at.blank?

    if cfp_opens_at.blank? || cfp_closes_at.blank?
      errors.add(:cfp_closes_at, :cfp_both_dates)
      return
    end

    errors.add(:cfp_closes_at, :cfp_after_opens) if cfp_closes_at <= cfp_opens_at
    errors.add(:cfp_closes_at, :cfp_before_event) if start_datetime.present? && cfp_closes_at > start_datetime
  end

  def end_datetime_after_start_datetime
    return if end_datetime.blank? || start_datetime.blank?

    return unless end_datetime < start_datetime

    errors.add(:end_datetime, 'must be after start datetime')
  end
end
