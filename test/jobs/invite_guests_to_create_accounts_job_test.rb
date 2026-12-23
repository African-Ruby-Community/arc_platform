# frozen_string_literal: true

require 'test_helper'

class InviteGuestsToCreateAccountsJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true)
  end

  def register(email, event: @event, confirm: true)
    registration, = EventRegistration.register(event, { name: 'Amina Wanjiru', email:, consent: true })
    registration.confirm! if confirm
    registration
  end

  def event_ended(time, event: @event)
    event.update_columns(start_datetime: time - 2.hours, end_datetime: time) # rubocop:disable Rails/SkipsModelValidations -- a past event
  end

  def run_invites
    perform_enqueued_jobs { InviteGuestsToCreateAccountsJob.perform_now }
  end

  test 'a guest gets one invite after the event, with a sign-up link' do
    guest = register('amina@example.com')
    event_ended(2.days.ago)

    assert_emails(1) { run_invites }
    mail = ActionMailer::Base.deliveries.last
    assert_equal ['amina@example.com'], mail.to
    assert_includes mail.subject, @event.title
    assert_match(/invite_token=/, mail.text_part.body.to_s)
    assert_match(/4 weeks after the event/, mail.text_part.body.to_s)
    assert_not_nil guest.reload.account_invited_at

    assert_no_emails { run_invites }
  end

  test 'nobody is invited before the event is over' do
    register('amina@example.com')
    event_ended(1.hour.ago)

    assert_no_emails { run_invites }
  end

  test 'cancelled and unconfirmed registrations get no invite' do
    register('cancelled@example.com').cancel!
    register('unconfirmed@example.com', confirm: false)
    event_ended(2.days.ago)

    assert_no_emails { run_invites }
  end

  test 'people with an account are linked to it instead' do
    guest = register('amina@example.com')
    owner = create_test_user(email: 'amina@example.com')
    guest.update_columns(user_id: nil) # rubocop:disable Rails/SkipsModelValidations -- as if it wasn't linked at sign-up
    event_ended(2.days.ago)

    assert_no_emails { run_invites }
    assert_equal owner, guest.reload.user
  end

  test 'someone who went to two events is invited once' do
    other = @event.dup.tap { |event| event.update!(title: 'Another event', slug: 'another-event') }
    guests = [register('amina@example.com'), register('amina@example.com', event: other)]
    event_ended(2.days.ago)
    event_ended(2.days.ago, event: other)

    assert_emails(1) { run_invites }
    assert(guests.all? { |guest| guest.reload.account_invited_at })
  end

  test 'the invite is in the language they registered in' do
    I18n.with_locale(:fr) { register('amina@example.com') }
    event_ended(2.days.ago)
    run_invites

    mail = ActionMailer::Base.deliveries.last
    assert_match(/Conservez votre inscription/, mail.subject)
    assert_match(/locale=fr/, mail.text_part.body.to_s)
  end

  test 'a provider failure is tried again later' do
    guest = register('amina@example.com')
    ActionMailer::MessageDelivery.any_instance.stubs(:deliver_now).raises(Net::SMTPServerBusy, 'provider down')

    assert_enqueued_with(job: SendAccountInviteJob) { SendAccountInviteJob.perform_now(guest) }
  end

  test 'no email if they signed up or cancelled in the meantime' do
    guest = register('amina@example.com')
    guest.cancel!

    assert_no_emails { SendAccountInviteJob.perform_now(guest) }
  end

  test 'it is scheduled daily in production' do
    task = ActiveSupport::ConfigurationFile.parse(Rails.root.join('config/recurring.yml')).dig('production', 'invite_guests_to_create_accounts')

    assert_equal 'InviteGuestsToCreateAccountsJob', task['class']
    assert SolidQueue::RecurringTask.from_configuration('invite', **task.symbolize_keys).valid?
  end
end
