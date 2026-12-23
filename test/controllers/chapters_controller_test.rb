# frozen_string_literal: true

require 'test_helper'

class ChaptersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @chapter = chapters(:one)
    @country = countries(:one)
  end

  test 'should get index' do
    get chapters_url
    assert_response :success
  end

  test 'should show chapter' do
    get chapter_url(@chapter)
    assert_response :success
  end

  test 'chapter page lists organizers, not admins or other members' do
    platform_only_admin = User.create!(name: 'Platform Admin', email: 'platform-admin@example.com', password: 'password-1234')
    platform_only_admin.users_chapters.create!(chapter: @chapter, role: :admin) # not an organizer
    ground_organizer = User.create!(name: 'Ground Organizer', email: 'ground@example.com', password: 'password-1234')
    ground_organizer.users_chapters.create!(chapter: @chapter, organizer: true) # not an admin

    get chapter_url(@chapter)

    assert_select '#chapter-organizers' do
      assert_select 'p', text: users(:chapter_admin).name # admin and organizer
      assert_select 'p', text: ground_organizer.name
      assert_select 'p', text: platform_only_admin.name, count: 0
      assert_select 'p', text: users(:member).name, count: 0
    end
  end

  test 'chapter page says organizers are coming when the chapter has none' do
    users_chapters(:chapter_two_member_admin).update!(role: :admin) # an admin, but not an organizer
    get chapter_url(chapters(:two))

    assert_select '#chapter-organizers', count: 0
    assert_includes response.body, I18n.t('chapters.show.no_organizers')
  end

  test 'chapter pages never show member emails or phone numbers to guests' do
    assert_no_member_contact_details
  end

  test 'chapter pages never show member emails or phone numbers to signed in users' do
    sign_in users(:member)
    assert_no_member_contact_details(viewer: users(:member))
  end

  test 'chapter cards link to the chapter page and show real details' do
    @chapter.update!(country: @country, location: 'Nairobi')
    get chapters_url(country: @country.id)

    assert_select "a#card_chapter_#{@chapter.id}[href=?]", chapter_path(@chapter) do
      assert_select 'h3', text: @chapter.name
      assert_select 'span', text: 'Nairobi, Kenya'
      assert_select 'span', text: I18n.t('chapters.index.card.members', count: @chapter.users.count)
      assert_select 'span', text: /#{Regexp.escape(events(:published_upcoming).title)}/
    end
    assert_no_match 'Find your local Ruby community and connect with developers in your city.', response.body
  end

  test 'chapter cards without upcoming events say so' do
    chapters(:two).update!(country: @country)
    get chapters_url(country: @country.id)

    assert_select "a#card_chapter_#{chapters(:two).id}" do
      assert_select 'span', text: I18n.t('chapters.index.card.no_upcoming_events')
    end
  end

  test 'chapter cards mark the chapters a signed in user belongs to' do
    [@chapter, chapters(:two)].each { |chapter| chapter.update!(country: @country) }
    sign_in users(:chapter_admin)
    get chapters_url(country: @country.id)

    your_chapter = I18n.t('chapters.index.card.your_chapter')
    assert_select "a#card_chapter_#{@chapter.id} span", text: your_chapter
    # chapter_admin is also a member of chapter two
    assert_select "a#card_chapter_#{chapters(:two).id} span", text: your_chapter

    sign_in users(:organization_admin)
    get chapters_url(country: @country.id)
    assert_select 'span', text: your_chapter, count: 0
  end

  test 'the chapters grid uses the same number of queries however many chapters it shows' do
    @chapter.update!(country: @country)
    queries_for_one = count_queries { get chapters_url(country: @country.id) }

    3.times do |i|
      chapter = Chapter.create!(name: "Extra #{i}", location: 'Mombasa', description: 'Extra', country: @country)
      chapter.events.create!(title: "Extra event #{i}", description: 'Meetup', status: 'published',
                             event_type: 'meetup', payment_status: 'free',
                             start_datetime: 3.days.from_now, end_datetime: 3.days.from_now + 2.hours)
      UsersChapter.create!(chapter: chapter, user: users(:organization_admin))
    end
    queries_for_four = count_queries { get chapters_url(country: @country.id) }

    assert_select 'a[id^=card_chapter_]', count: 4
    assert_equal queries_for_one, queries_for_four
  end

  test 'chapter page shows its location, country and description' do
    @chapter.update!(country: @country, location: 'Nairobi', description: "Monthly meetups.\n\nAll welcome.")
    get chapter_url(@chapter)

    assert_select '#chapter-location', text: 'Nairobi, Kenya'
    assert_select '#chapter-description p', text: 'Monthly meetups.'
    assert_select '#chapter-description p', text: 'All welcome.'
  end

  private

  def count_queries(&)
    ActiveRecord::Base.connection.clear_query_cache
    count = 0
    counter = lambda do |*, payload|
      count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:cached]
    end
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
    count
  end

  # The navbar shows signed-in users their own email, so only other members count
  def assert_no_member_contact_details(viewer: nil)
    [chapters_url, chapters_url(country: @chapter.country_id), chapter_url(@chapter), chapter_url(chapters(:two))]
      .each do |url|
      get url
      assert_response :success

      User.where.not(id: viewer&.id).find_each do |user|
        assert_not_includes response.body, user.email, "#{url} exposes #{user.email}"
        assert_not_includes response.body, Digest::MD5.hexdigest(user.email.downcase), "#{url} exposes an email hash"
        assert_not_includes response.body, user.phone_number, "#{url} exposes a phone number" if user.phone_number
      end
    end
  end

  test 'organizers show their GitHub photo and a GitHub link, or their initial' do
    organizer = users(:chapter_admin) # github_username: user2
    organizer.update_columns(github_username: '@user2') # rubocop:disable Rails/SkipsModelValidations -- saved before cleaning
    second = User.create!(name: 'Zed Organizer', email: 'zed-organizer@example.com', password: 'password-1234')
    second.users_chapters.create!(chapter: @chapter, organizer: true)

    get chapter_url(@chapter)

    assert_select '#chapter-organizers' do
      assert_select 'img[src=?]', 'https://github.com/user2.png?size=200'
      assert_select 'a[href=?][target=_blank]', 'https://github.com/user2', text: /@user2/ do
        assert_select 'i.fa-brands.fa-github'
      end
      assert_select 'span', text: 'Z' # no GitHub: initial instead of a photo
      assert_select 'a[href^="https://github.com/@"]', count: 0
    end
  end
end
