# frozen_string_literal: true

# Someone coming to an event. No account needed: a name, an email and consent
# to use them for the event. Signed-in members are linked to their account.
#
# Anyone can type any email address, so a guest's registration stays pending
# (no spot taken, not shown to organizers, opt-in not used) until the owner of
# that address confirms it from the email. Members' account emails are
# already confirmed, so they're registered straight away.
class EventRegistration < ApplicationRecord
  include GuestRegistrationCleanup
  include GuestAccountInvite
  include TicketHolder

  STATUSES = %w[registered pending cancelled].freeze
  # Email links keep working until this long after the event ends
  LINK_VALID_AFTER_EVENT = 30.days
  NAME_MAX = 100
  EMAIL_MAX = 254

  belongs_to :event
  belongs_to :user, optional: true

  # Ticked on the form; stored as consented_at
  attribute :consent, :boolean
  # Set when a ticket makes the registration: see TicketHolder
  attr_accessor :with_ticket

  normalizes :email, with: ->(email) { email.strip.downcase }
  normalizes :name, with: ->(name) { name.squish }

  with_options unless: :anonymized? do
    validates :name, presence: true, length: { maximum: NAME_MAX }
    validates :email, presence: true, length: { maximum: EMAIL_MAX },
                      format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  end
  validates :email, uniqueness: { scope: :event_id, allow_nil: true }, if: :will_save_change_to_email?
  validates :status, inclusion: { in: STATUSES }
  validates :consent, acceptance: { accept: true }, on: :create
  validate :event_accepts_registrations, if: :joining?, unless: :with_ticket

  before_validation -> { self.consented_at ||= Time.current if consent }, on: :create

  scope :active, -> { where(status: 'registered') }
  scope :pending, -> { where(status: 'pending') }
  # Only registrations whose address was confirmed at some point: a pending
  # one, or one cancelled from "This wasn't me" without ever being confirmed,
  # may carry details someone else typed
  scope :visible_to_organizers, -> { where.not(status: 'pending').where.not(confirmed_at: nil) }
  scope :newest_first, -> { order(created_at: :desc) }

  # Link in emails to view, confirm or cancel without signing in. Tied to the
  # email address, and checked against the event's end in #link_valid?
  generates_token_for(:manage) { email }

  # Register on the event, or say why not. The same email again never makes a
  # second registration. Guests can't change stored details (so nobody can
  # change someone else's by typing their email); the signed-in member who
  # owns the address can. A pending or cancelled registration goes back to
  # pending (guests) or registered (the member). Locks the event so two
  # people can't take the last spot.
  # Returns [registration, :created | :already_registered | :pending | :reactivated | :invalid]
  def self.register(event, attributes, user: nil)
    event.with_lock do
      registration = event.registrations.find_or_initialize_by(email: normalize_value_for(:email, attributes[:email].to_s))
      registration.assign_attributes(attributes) if registration.new_record? || user
      registration.user ||= user
      registration.join(confirmed: user.present?)
    end
  end

  # Signed-in members (confirmed: true) are registered at once; guests wait
  # for the email to be confirmed.
  def join(confirmed:)
    if persisted? && registered?
      save if changed? # only the member who owns the address gets here with changes
      return [self, :already_registered]
    end

    outcome = new_record? ? :created : :reactivated
    assign_attributes(cancelled_at: nil, **(confirmed ? confirmed_attributes : { status: 'pending' }))
    return [self, :invalid] unless save

    [self, confirmed ? outcome : :pending]
  end

  # From the email link: the owner of the address confirms. They see the
  # future-events opt-in there and choose it themselves, as someone else may
  # have ticked it. If the address is an account's, the registration becomes
  # theirs. Locks the event, as this is when a spot is taken. False if
  # registration closed or filled up.
  def confirm!(future_events_opt_in: self.future_events_opt_in)
    event.with_lock { update(**confirmed_attributes, future_events_opt_in:, user: user || existing_account) }
  end

  def registered?
    status == 'registered'
  end

  def pending?
    status == 'pending'
  end

  def cancelled?
    status == 'cancelled'
  end

  # Also stops the news about future events asked for with it
  def cancel!
    update!(status: 'cancelled', cancelled_at: Time.current, future_events_opt_in: false, free_registration: false)
  end

  # Members get event emails at their account's address, even if it has changed
  # since they registered
  def contact_email
    user&.email || email
  end

  # Queues this attendee's one email about the event's materials
  def announce_materials!
    invite_to_create_account! if user_id.nil? # or links them to the account they have
    with_lock do
      next if user_id.nil? || !registered? || materials_announced_at

      update!(materials_announced_at: Time.current)
      SendMaterialsNoticeJob.perform_later(self)
    end
  end

  # Email links stop working a while after the event
  def link_valid?
    event.end_datetime > LINK_VALID_AFTER_EVENT.ago
  end

  private

  def confirmed_attributes
    { status: 'registered', confirmed_at: confirmed_at || Time.current }
  end

  # Registering, confirming or re-registering needs open registration and a
  # free spot (only confirmed registrations take one)
  def joining?
    !cancelled? && (new_record? || will_save_change_to_status?)
  end

  def event_accepts_registrations
    return if event.nil?

    errors.add(:base, :registration_closed) unless event.registration_open?
    errors.add(:base, :event_full) if event.registration_open? && event.registration_full?
  end
end
