# frozen_string_literal: true

# Someone coming to an event. No account needed: a name, an email and consent
# to use them for the event. Signed-in members are linked to their account.
class EventRegistration < ApplicationRecord
  STATUSES = %w[registered cancelled].freeze
  NAME_MAX = 100
  EMAIL_MAX = 254

  belongs_to :event
  belongs_to :user, optional: true

  # Ticked on the form; stored as consented_at
  attribute :consent, :boolean

  normalizes :email, with: ->(email) { email.strip.downcase }
  normalizes :name, with: ->(name) { name.squish }

  validates :name, presence: true, length: { maximum: NAME_MAX }
  validates :email, presence: true, length: { maximum: EMAIL_MAX },
                    format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :email, uniqueness: { scope: :event_id }, if: :will_save_change_to_email?
  validates :status, inclusion: { in: STATUSES }
  validates :consent, acceptance: { accept: true }, on: :create
  validate :event_accepts_registrations, if: :joining?

  before_validation -> { self.consented_at ||= Time.current if consent }, on: :create

  scope :active, -> { where(status: 'registered') }
  scope :newest_first, -> { order(created_at: :desc) }

  # Link in emails to view or cancel without signing in
  generates_token_for :manage

  # Register on the event, or say why not. The same email again doesn't make a
  # second registration: an active one is returned as it is (so nobody can
  # change someone else's details by typing their email), a cancelled one is
  # re-activated. Locks the event so two people can't take the last spot.
  # Returns [registration, :created | :already_registered | :reactivated | :invalid]
  def self.register(event, attributes, user: nil)
    event.with_lock do
      registration = event.registrations.find_or_initialize_by(email: normalize_value_for(:email, attributes[:email].to_s))
      next [registration, :already_registered] if registration.persisted? && registration.registered?

      outcome = registration.new_record? ? :created : :reactivated
      registration.assign_attributes(attributes.merge(user: user || registration.user, status: 'registered', cancelled_at: nil))
      registration.save ? [registration, outcome] : [registration, :invalid]
    end
  end

  def registered?
    status == 'registered'
  end

  def cancelled?
    status == 'cancelled'
  end

  def cancel!
    update!(status: 'cancelled', cancelled_at: Time.current)
  end

  private

  # New or re-activated registrations need open registration and a free spot
  def joining?
    registered? && (new_record? || will_save_change_to_status?)
  end

  def event_accepts_registrations
    return if event.nil?

    errors.add(:base, :registration_closed) unless event.registration_open?
    errors.add(:base, :event_full) if event.registration_open? && event.registration_full?
  end
end
