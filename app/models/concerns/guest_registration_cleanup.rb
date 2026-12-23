# frozen_string_literal: true

# Guests' details are kept only for a while after the event, and never deleted
# before they were invited to create an account (GuestAccountInvite). Registrations
# linked to an account are never touched: they're the member's history.
module GuestRegistrationCleanup
  extend ActiveSupport::Concern

  # Stated in the privacy notice, which reads it from here
  GUEST_DETAILS_KEPT_FOR = 4.weeks
  # Time to create an account after the invite, if it went out late
  KEPT_AFTER_INVITE = 1.week

  included do
    scope :with_details, -> { where(anonymized_at: nil) }
    scope :anonymized, -> { where.not(anonymized_at: nil) }
    scope :due_for_cleanup, lambda {
      with_details.where(user_id: nil).joins(:event).where(events: { end_datetime: ..GUEST_DETAILS_KEPT_FOR.ago })
                  .and(where.not(status: 'registered').or(where(account_invited_at: ..KEPT_AFTER_INVITE.ago)))
    }
  end

  # - Never confirmed: deleted, as the details may be someone else's
  # - The address now has a (confirmed) account: linked to it
  # - Otherwise: anonymized, so only the counts stay
  def clean_up!
    with_lock do
      next if user_id || anonymized?
      next destroy! unless confirmed_at

      link_to_existing_account || anonymize!
    end
  end

  def anonymized?
    anonymized_at.present?
  end

  private

  def anonymize!
    tickets.destroy_all # the ticketing site can tell whose they were
    update!(name: nil, email: nil, locale: nil, future_events_opt_in: false, anonymized_at: Time.current)
  end
end
