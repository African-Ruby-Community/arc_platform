# frozen_string_literal: true

# == Schema Information
#
# Table name: users
#
#  id                     :bigint           not null, primary key
#  confirmation_sent_at   :datetime
#  confirmation_token     :string
#  confirmed_at           :datetime
#  current_sign_in_at     :datetime
#  current_sign_in_ip     :string
#  email                  :string           default(""), not null
#  encrypted_password     :string           default(""), not null
#  failed_attempts        :integer          default(0), not null
#  github_username        :string
#  last_sign_in_at        :datetime
#  last_sign_in_ip        :string
#  locked_at              :datetime
#  name                   :string
#  phone_number           :string
#  remember_created_at    :datetime
#  reset_password_sent_at :datetime
#  reset_password_token   :string
#  role                   :integer
#  sign_in_count          :integer          default(0), not null
#  unconfirmed_email      :string
#  unlock_token           :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#
# Indexes
#
#  index_users_on_confirmation_token    (confirmation_token) UNIQUE
#  index_users_on_email                 (email) UNIQUE
#  index_users_on_github_username       (github_username) UNIQUE
#  index_users_on_reset_password_token  (reset_password_token) UNIQUE
#  index_users_on_unlock_token          (unlock_token) UNIQUE
#
class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :confirmable, :lockable, :timeoutable,
         :omniauthable, omniauth_providers: [:github]
  include GithubSignIn

  # Associations
  has_many :users_chapters, dependent: :destroy
  has_many :chapters, through: :users_chapters
  has_many :admin_memberships, -> { role_admin }, class_name: 'UsersChapter', inverse_of: :user, dependent: nil
  has_many :administered_chapters, through: :admin_memberships, source: :chapter
  has_one :main_membership, -> { main }, class_name: 'UsersChapter', inverse_of: :user, dependent: nil
  has_one :main_chapter, through: :main_membership, source: :chapter
  has_many :project_contributors, dependent: :destroy
  has_many :talk_proposals, dependent: :destroy
  has_many :speakers, dependent: :nullify
  has_many :contributed_projects, through: :project_contributors, source: :project

  # Callbacks
  before_validation :generate_profile_slug, if: -> { profile_slug.blank? }
  before_save :generate_profile_slug, if: -> { profile_slug.blank? } # also when saved without validation
  before_save :clear_generated_password_flag
  before_create :set_defaults # Set model defaults before create
  # Speaker slots on events still to come go with the account; past ones stay
  # (as a name, no longer linked to the user). Prepended: runs before the
  # associations above nullify them.
  before_destroy -> { speakers.joins(:event).merge(Event.upcoming).destroy_all }, prepend: true

  BIO_MAX_LENGTH = 500

  # Enums
  enum :role, { member: 0, chapter_admin: 1, organization_admin: 2 }

  # Virtual attributes / flags
  attr_accessor :skip_github_verification

  # Validations
  validates :email, :name, presence: true
  normalizes :github_username, with: ->(value) { clean_github_username(value) }
  validates :github_username, :phone_number, uniqueness: true, allow_blank: true
  validates :bio, length: { maximum: BIO_MAX_LENGTH }
  validates :profile_slug, presence: true, uniqueness: true

  # Validate that the GitHub account exists
  validate :github_account_exists,
           if: lambda {
             github_username.present? &&
               github_username_changed? &&
               !skip_github_verification
           }

  # Joins a chapter as a regular member. The first chapter joined becomes the main one.
  # Never grants admin rights: those are given by organization admins.
  def join_chapter(chapter)
    users_chapters.create(chapter: chapter, role: :member, main_chapter: users_chapters.main.none?)
  rescue ActiveRecord::RecordNotUnique
    # Two joins at the same moment: one main chapter (and one membership) per user
    users_chapters.find_by(chapter: chapter) || users_chapters.create(chapter: chapter, role: :member)
  end

  # GitHub usernames: letters, digits and single hyphens, at most 39 characters
  GITHUB_HANDLE = /\A[a-z\d](?:[a-z\d]|-(?=[a-z\d])){0,38}\z/i

  # "@name", "github.com/name" or a pasted profile URL -> "name"
  def self.clean_github_username(value)
    handle = value.to_s.strip.sub(%r{\A(?:https?://)?(?:www\.)?github\.com/}i, '').sub(/\A@/, '')
    handle.split(%r{[/?#]}).first.to_s.presence
  end

  # The GitHub username to link and show, or nil if there isn't a usable one.
  # Cleans values saved before usernames were normalized.
  def github_handle
    handle = self.class.clean_github_username(github_username)
    handle if handle&.match?(GITHUB_HANDLE)
  end

  def github_url
    "https://github.com/#{github_handle}" if github_handle
  end

  # GitHub avatar for profiles (nil without a usable GitHub username)
  def avatar_url(size: 200)
    "https://github.com/#{github_handle}.png?size=#{size}" if github_handle
  end

  # Talks accepted for published events, newest event first
  def accepted_talks
    talk_proposals.where(status: 'accepted').joins(:event).merge(Event.published)
                  .includes(:event).order('events.start_datetime DESC')
  end

  # Gives the account a random password the user never sees (GitHub sign up).
  def assign_generated_password
    self.password = self.password_confirmation = Devise.friendly_token[0, 20]
    self.generated_password = true
  end

  # Only ask for the current password when changing email or password, and
  # only if the user actually knows their password.
  def requires_current_password_for?(params)
    return false if generated_password?

    email_changing = params[:email].present? && params[:email] != email
    email_changing || params[:password].present?
  end

  # Send Devise emails (confirmation, reset password...) without letting a mail
  # provider outage turn sign up into an error page. Failures are logged and
  # reported to Sentry; the user can request the email again from the sign-in page.
  def send_devise_notification(notification, *)
    devise_mailer.send(notification, self, *).deliver_now
  rescue StandardError => e
    Rails.logger.error("Devise #{notification} email to user #{id} failed: #{e.class}: #{e.message}")
    Sentry.capture_exception(e, extra: { notification: notification, user_id: id }) if Sentry.initialized?
  end

  private

  ##
  # A method to set model defaults if they are not set. e.g. if role is not set the default will be
  # :member.
  def set_defaults
    self.role ||= :member
  end

  # Stable profile URL from the name: set once, so links keep working after a rename
  def generate_profile_slug
    base = name.to_s.parameterize.presence || 'member'
    candidate = base
    counter = 1
    while User.where(profile_slug: candidate).where.not(id: id).exists?
      candidate = "#{base}-#{counter}"
      counter += 1
    end
    self.profile_slug = candidate
  end

  # Once the user sets a password of their own (reset or profile), they know it.
  def clear_generated_password_flag
    return unless generated_password? && will_save_change_to_encrypted_password?
    return if will_save_change_to_generated_password?

    self.generated_password = false
  end

  ##
  # Validates that the GitHub account exists using the GithubAccountVerifier service
  def github_account_exists
    return if GithubAccountVerifier.exists?(github_username)

    errors.add(:github_username, 'must be a valid GitHub account')
  end
end
