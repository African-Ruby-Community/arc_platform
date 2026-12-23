# frozen_string_literal: true

# Guests get one email, after the event, inviting them to create an account.
# Their details are deleted if they don't: see GuestRegistrationCleanup.
module GuestAccountInvite
  extend ActiveSupport::Concern

  INVITED_AFTER_EVENT = 1.day

  included do
    # In the link to the sign-up form, to pre-fill it. Works until the details
    # are deleted.
    generates_token_for(:account_invite) { email }

    before_create -> { self.locale ||= I18n.locale }

    scope :guests, -> { with_details.where(user_id: nil).where.not(confirmed_at: nil) }
    # Including after another event: see #invite_to_create_account!
    scope :already_invited, -> { with_details.where(email: unscoped.with_details.where.not(account_invited_at: nil).select(:email)) }
    scope :due_for_invite, lambda {
      guests.active.where(account_invited_at: nil)
            .joins(:event).where(events: { end_datetime: ..INVITED_AFTER_EVENT.ago })
    }
  end

  class_methods do
    # Once an address is confirmed as an account's, its registrations are too
    def link_to_account(user)
      guests.where(email: user.email).update_all(user_id: user.id, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations -- nothing to validate
    end
  end

  # Never twice: marked as invited in the same transaction that queues the
  # email (the queue is in this database), and someone already invited after
  # another event isn't invited again.
  def invite_to_create_account!
    with_lock do
      next if account_invited_at || !awaiting_account?
      next if link_to_existing_account

      earlier = self.class.where(email:).maximum(:account_invited_at)
      update!(account_invited_at: earlier || Time.current)
      SendAccountInviteJob.perform_later(self) unless earlier
    end
  end

  # Still a guest who's coming, or came, to the event
  def awaiting_account?
    registered? && user_id.nil? && !anonymized?
  end

  private

  def link_to_existing_account
    owner = existing_account
    owner && update!(user: owner)
  end

  # Only once the account's email is confirmed, so it's really theirs
  def existing_account
    User.where.not(confirmed_at: nil).find_by(email:)
  end
end
