# frozen_string_literal: true

# Daily (config/recurring.yml): invites guests of finished events to create an
# account, once. See GuestAccountInvite for the rules.
class InviteGuestsToCreateAccountsJob < ApplicationJob
  queue_as :default

  # One bad record doesn't stop the others: it's reported, and tried again the
  # next day
  def perform
    EventRegistration.due_for_invite.find_each do |registration|
      registration.invite_to_create_account!
    rescue StandardError => e
      Rails.logger.error("Guest registration #{registration.id} not invited: #{e.class}")
      Sentry.capture_exception(e, extra: { registration_id: registration.id }) if Sentry.initialized?
    end
  end
end
