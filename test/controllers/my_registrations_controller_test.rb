# frozen_string_literal: true

require 'test_helper'

class MyRegistrationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @event = events(:published_upcoming)
    @event.update!(registration_enabled: true)
  end

  test 'members see their own registrations, with the materials' do
    mine = @event.registrations.create!(name: 'Me', email: users(:member).email, user: users(:member), consent: true,
                                        status: 'registered', confirmed_at: Time.current)
    other = @event.registrations.create!(name: 'Other', email: 'other@example.com', consent: true, status: 'registered',
                                         confirmed_at: Time.current)
    sign_in users(:member)

    get my_registrations_url
    assert_select "##{dom_id(mine)}", text: /#{@event.title}/
    assert_select "##{dom_id(other)}", count: 0
    assert_select 'a[href=?]', event_materials_path(@event), count: 0

    @event.materials.create!(title: 'Slides', url: 'https://example.com')
    get my_registrations_url
    assert_select "##{dom_id(mine)} a[href=?]", event_materials_path(@event)

    mine.cancel!
    get my_registrations_url
    assert_select '#no-registrations'
  end

  test 'signing in is required' do
    get my_registrations_url
    assert_redirected_to new_user_session_url
  end
end
