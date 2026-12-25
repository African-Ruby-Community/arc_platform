# frozen_string_literal: true

require 'test_helper'

class CleanUpGuestRegistrationsJobTest < ActiveJob::TestCase
  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true)
  end

  def register(email, confirm: true, user: nil, invited: true)
    registration, = EventRegistration.register(@event, { name: 'Amina Wanjiru', email:, consent: true, future_events_opt_in: true }, user:)
    registration.confirm! if confirm && user.nil?
    registration.update!(account_invited_at: 2.weeks.ago) if invited
    registration
  end

  def event_ended(time)
    @event.update_columns(start_datetime: time - 2.hours, end_datetime: time) # rubocop:disable Rails/SkipsModelValidations -- a past event
  end

  test "guests' details are deleted 4 weeks after the event, and the counts stay" do
    guests = [register('amina@example.com'), register('second@example.com')]
    cancelled = register('cancelled@example.com')
    cancelled.cancel!
    token = guests.first.generate_token_for(:manage)
    event_ended(4.weeks.ago - 1.hour)

    CleanUpGuestRegistrationsJob.perform_now

    (guests + [cancelled]).each do |registration|
      registration.reload
      assert registration.anonymized?
      assert_nil registration.name
      assert_nil registration.email
      assert_not registration.future_events_opt_in?
    end
    assert_equal 2, @event.registered_count
    assert cancelled.cancelled?
    assert_nil EventRegistration.find_by_token_for(:manage, token), 'the email link stops working'
  end

  test 'nothing is deleted before then' do
    guest = register('amina@example.com')
    unconfirmed = register('unconfirmed@example.com', confirm: false)
    event_ended(4.weeks.ago + 1.hour)

    CleanUpGuestRegistrationsJob.perform_now

    assert_equal 'amina@example.com', guest.reload.email
    assert EventRegistration.exists?(unconfirmed.id)
  end

  test 'guests not invited to create an account yet, or only just, are kept' do
    not_invited = register('not-invited@example.com', invited: false)
    just_invited = register('just-invited@example.com')
    just_invited.update!(account_invited_at: 2.days.ago)
    event_ended(5.weeks.ago)

    CleanUpGuestRegistrationsJob.perform_now
    assert_not not_invited.reload.anonymized?
    assert_not just_invited.reload.anonymized?

    travel 1.week
    CleanUpGuestRegistrationsJob.perform_now
    assert just_invited.reload.anonymized?
  end

  test 'registrations never confirmed are deleted completely' do
    unconfirmed = register('unconfirmed@example.com', confirm: false)
    not_me = register('not-me@example.com', confirm: false)
    not_me.cancel!
    event_ended(5.weeks.ago)

    CleanUpGuestRegistrationsJob.perform_now

    assert_empty EventRegistration.where(id: [unconfirmed.id, not_me.id])
  end

  test "members' registrations stay, and guests who have since created an account are linked to it" do
    member = create_test_user(email: 'member-attendee@example.com')
    members = register(member.email, user: member)
    guest = register('amina@example.com')
    unproven = register('unproven@example.com')
    owner = create_test_user(email: 'amina@example.com')
    guest.update_columns(user_id: nil) # rubocop:disable Rails/SkipsModelValidations -- as if it wasn't linked at sign-up
    create_test_user(email: 'unproven@example.com', confirmed_at: nil)
    event_ended(5.weeks.ago)

    CleanUpGuestRegistrationsJob.perform_now

    assert_equal member.email, members.reload.email
    assert_equal owner, guest.reload.user
    assert_equal 'amina@example.com', guest.email
    assert unproven.reload.anonymized?, "an account whose email isn't confirmed proves nothing"
  end

  test "one failure doesn't stop the others" do
    failing = register('failing@example.com')
    guest = register('amina@example.com')
    event_ended(5.weeks.ago)
    EventRegistration.any_instance.stubs(:clean_up!).raises(ActiveRecord::Deadlocked).then.returns(true)
    assert_nothing_raised { CleanUpGuestRegistrationsJob.perform_now }
    EventRegistration.any_instance.unstub(:clean_up!)

    CleanUpGuestRegistrationsJob.perform_now
    assert failing.reload.anonymized?
    assert guest.reload.anonymized?
  end

  test 'failed jobs are deleted after a week, with the details they hold' do
    old, recent, waiting = Array.new(3) do
      SolidQueue::Job.create!(queue_name: 'default', class_name: 'ApplyTicketingUpdateJob', arguments: { arguments: ['amina@example.com'] })
    end
    SolidQueue::FailedExecution.create!(job: old, created_at: 8.days.ago)
    SolidQueue::FailedExecution.create!(job: recent, created_at: 6.days.ago)

    CleanUpGuestRegistrationsJob.perform_now

    assert_equal [recent, waiting].map(&:id).sort, SolidQueue::Job.where(id: [old, recent, waiting]).ids.sort
    assert_equal [recent.id], SolidQueue::FailedExecution.pluck(:job_id)
  end

  test 'it is scheduled daily in production' do
    task = ActiveSupport::ConfigurationFile.parse(Rails.root.join('config/recurring.yml')).dig('production', 'clean_up_guest_registrations')

    assert_equal 'CleanUpGuestRegistrationsJob', task['class']
    assert SolidQueue::RecurringTask.from_configuration('cleanup', **task.symbolize_keys).valid?
  end
end
