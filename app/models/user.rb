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

  # Associations
  has_many :users_chapters, dependent: :destroy
  has_many :chapters, through: :users_chapters
  has_many :admin_memberships, -> { role_admin }, class_name: 'UsersChapter', inverse_of: :user, dependent: nil
  has_many :administered_chapters, through: :admin_memberships, source: :chapter
  has_many :project_contributors, dependent: :destroy
  has_many :contributed_projects, through: :project_contributors, source: :project

  # Callbacks
  before_save :clear_generated_password_flag
  before_create :set_defaults # Set model defaults before create

  # Enums
  enum :role, { member: 0, chapter_admin: 1, organization_admin: 2 }

  # Virtual attributes / flags
  attr_accessor :skip_github_verification

  # Validations
  validates :email, :name, presence: true
  validates :github_username, :phone_number, uniqueness: true, allow_blank: true

  # Validate that the GitHub account exists
  validate :github_account_exists,
           if: lambda {
             github_username.present? &&
               github_username_changed? &&
               !skip_github_verification
           }

  # OAuth methods
  # Returns an unsaved user when GitHub didn't share an email address (private
  # email and no verified primary), so the caller can ask for one.
  # GitHub sign in. Finds the user by their GitHub account first (works even
  # when GitHub doesn't share an email), then by email. Returns an unsaved user
  # when there is no account yet and GitHub gave no email: they finish signing
  # up with an email of their own.
  def self.from_omniauth(auth)
    email = auth.info.email.presence
    user = user_for_github_identity(auth) || (email && find_or_initialize_by(email: email))
    return new(name: auth.info.name.presence || auth.info.nickname) unless user

    user.skip_github_verification = true
    link_github_identity(user, auth)
    update_user_from_auth(user, auth)
    ensure_user_credentials(user)
    confirm_github_email(user, email)

    user.save
    user
  end

  def self.user_for_github_identity(auth)
    find_by(provider: auth.provider, uid: auth.uid.to_s) if auth.uid.present?
  end

  # Only GitHub-verified emails skip confirmation; an email the user typed
  # themselves still needs its confirmation link
  def self.confirm_github_email(user, email)
    user.confirmed_at ||= Time.current if email && user.email.casecmp?(email)
  end

  def self.link_github_identity(user, auth)
    return if auth.uid.blank? || user.uid.present?

    user.provider = auth.provider
    user.uid = auth.uid.to_s
  end

  def self.update_user_from_auth(user, auth)
    nickname = auth.info.nickname.presence
    display_name = auth.info.name.presence || nickname || auth.info.email.to_s.split('@').first

    user.name = display_name if user.name.blank? || user.name != display_name
    assign_github_username(user, nickname) if nickname.present?
  end

  def self.assign_github_username(user, nickname)
    return unless user.github_username.blank? || user.github_username == nickname
    return if User.where.not(id: user.id).exists?(github_username: nickname)

    user.github_username = nickname
  end

  def self.ensure_user_credentials(user)
    user.assign_generated_password if user.encrypted_password.blank?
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
