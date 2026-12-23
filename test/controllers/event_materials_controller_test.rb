# frozen_string_literal: true

require 'test_helper'

class EventMaterialsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @event = events(:published_upcoming) # chapter one
    @event.update!(registration_enabled: true)
    @material = @event.materials.create!(title: 'Slides', url: 'https://example.com/slides', notes: '<script>alert(1)</script>Install Ruby')
  end

  def register(user: nil, email: user&.email, status: 'registered')
    @event.registrations.create!(name: 'Amina', email:, user:, consent: true, status:, confirmed_at: Time.current)
  end

  test 'attendees with an account see the materials, without the organizer tools' do
    register(user: users(:member))
    sign_in users(:member)

    get event_materials_url(@event)
    assert_response :success
    assert_select "##{dom_id(@material)} a[href=?]", 'https://example.com/slides', text: 'Slides'
    assert_select '#materials script', count: 0
    assert_select '#material-form, #announce', count: 0

    get event_url(@event)
    assert_select '#event-materials-link'
  end

  test 'nobody else sees them' do
    get event_materials_url(@event)
    assert_redirected_to new_user_session_url

    sign_in users(:member)
    get event_materials_url(@event)
    assert_redirected_to root_url
    get event_url(@event)
    assert_select '#event-materials-link', count: 0
    assert_select '#event-materials-hint'
    assert_no_match 'example.com/slides', response.body

    register(user: users(:member)).cancel!
    get event_materials_url(@event)
    assert_redirected_to root_url, 'cancelling removes access'
  end

  test 'organizers add, edit and remove materials' do
    sign_in users(:chapter_admin)

    post event_materials_url(@event), params: { event_material: { title: 'Repo', url: 'https://example.com/repo' } }
    assert_redirected_to event_materials_url(@event)
    repo = @event.materials.find_by!(title: 'Repo')

    patch event_material_url(@event, repo), params: { event_material: { title: 'Workshop repo' } }
    assert_equal 'Workshop repo', repo.reload.title

    delete event_material_url(@event, repo)
    assert_not EventMaterial.exists?(repo.id)
  end

  test 'a material needs a title, and a web link or notes' do
    sign_in users(:chapter_admin)

    [{ title: '', url: 'https://example.com' }, { title: 'Empty' }, { title: 'Bad', url: 'javascript:alert(1)' }].each do |attributes|
      assert_no_difference('EventMaterial.count') { post event_materials_url(@event), params: { event_material: attributes } }
      assert_response :unprocessable_content
      assert_select '#material-errors'
    end
  end

  test 'attendees and other chapters\' admins cannot change or announce them' do
    register(user: users(:member))
    sign_in users(:member)

    post event_materials_url(@event), params: { event_material: { title: 'Spam', notes: 'x' } }
    assert_redirected_to root_url
    delete event_material_url(@event, @material)
    post announce_event_materials_url(@event)
    assert EventMaterial.exists?(@material.id)
    assert_equal 1, @event.materials.count
    assert_nil @event.reload.materials_announced_at

    @event.update!(chapter: chapters(:two))
    sign_in users(:chapter_admin) # of chapter one
    get event_materials_url(@event)
    assert_redirected_to root_url
  end

  test 'announcing emails members once, and invites guests to create an account' do
    register(user: users(:member))
    guest = register(email: 'guest@example.com')
    register(email: 'cancelled@example.com', status: 'cancelled')
    sign_in users(:chapter_admin)

    assert_emails(2) { perform_enqueued_jobs { post announce_event_materials_url(@event) } }
    notice, invite = ActionMailer::Base.deliveries.last(2).sort_by { |mail| mail.to == [users(:member).email] ? 0 : 1 }
    assert_match(/Materials for .* are available/, notice.subject)
    assert_match event_materials_path(@event), notice.text_part.body.to_s
    assert_equal ['guest@example.com'], invite.to
    assert_match(/shared materials/, invite.text_part.body.to_s)
    assert_not_nil guest.reload.account_invited_at

    assert_no_emails do
      perform_enqueued_jobs do
        post announce_event_materials_url(@event)
        AnnounceEventMaterialsJob.perform_later(@event)
      end
    end
    get event_materials_url(@event)
    assert_select '#announced'
    assert_select '#announce-materials', count: 0
  end

  test 'someone who registered signed out sees them once they confirm and sign in' do
    registration, = EventRegistration.register(@event, { name: 'Member', email: users(:member).email, consent: true })
    patch confirm_attendee_registration_url(registration.generate_token_for(:manage))
    sign_in users(:member)

    get event_materials_url(@event)
    assert_response :success
    get my_registrations_url
    assert_select "##{dom_id(registration)}"
  end

  test 'the organizer is told who will not be emailed: guests who already had their invite' do
    other_event = @event.dup.tap { |event| event.update!(title: 'Earlier event', slug: 'earlier-event') }
    register(user: users(:member))
    register(email: 'new@example.com')
    register(email: 'invited@example.com').update!(account_invited_at: 1.day.ago)
    register(email: 'earlier@example.com')
    other_event.registrations.create!(name: 'Amina', email: 'earlier@example.com', consent: true, status: 'registered',
                                      confirmed_at: Time.current, account_invited_at: 1.month.ago)
    sign_in users(:chapter_admin)

    get event_materials_url(@event)
    assert_select '#not-told', text: /\A2 attendees/
    assert_select 'form[data-turbo-confirm*="Email the 2 registered attendees"]'
    assert_emails(2) { perform_enqueued_jobs { post announce_event_materials_url(@event) } }
  end

  test 'members are emailed at the address their account has now' do
    register(user: users(:member), email: 'old@example.com')

    perform_enqueued_jobs { @event.announce_materials! }
    assert_equal [users(:member).email], ActionMailer::Base.deliveries.last.to
  end

  test 'nothing is announced for a draft or without materials' do
    @event.update!(status: 'draft')
    assert_not @event.announce_materials!
    @event.update!(status: 'published')
    @event.materials.destroy_all
    assert_not @event.announce_materials!
    assert_nil @event.reload.materials_announced_at
  end

  test 'the page works in every language' do
    @event.update!(materials_announced_at: Time.current) # shows the date too
    sign_in users(:chapter_admin)
    { fr: "Supports de l'événement", sw: 'Nyenzo za tukio' }.each do |locale, heading|
      get event_materials_url(@event, locale:)
      assert_select 'h1', heading
      assert_no_match(/translation.missing/i, css_select('main').to_html)
    end
  end
end
