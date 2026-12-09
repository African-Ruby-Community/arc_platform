# frozen_string_literal: true

require 'test_helper'

class PromotionTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @cfp_event = open_cfp_event(title: 'Nairobi Ruby Night', cfp_description: 'Talks about Hotwire and Ractors')
  end

  # --- Public call for proposals ---

  test '/cfp lists open and upcoming calls without signing in' do
    soon = open_cfp_event(title: 'Lagos Ruby Day', cfp_opens_at: 1.week.from_now, cfp_closes_at: 3.weeks.from_now)
    closed = open_cfp_event(title: 'Closed CFP', cfp_opens_at: 1.month.ago, cfp_closes_at: 1.day.ago)
    draft = open_cfp_event(title: 'Draft CFP', status: 'draft')

    get cfps_path
    assert_response :success
    assert_select '#open-cfps', text: /Nairobi Ruby Night/
    assert_select '#upcoming-cfps', text: /Lagos Ruby Day/
    assert_no_match closed.title, response.body
    assert_no_match draft.title, response.body
    assert_select '#open-cfps a[href=?]', cfp_path(@cfp_event)
    assert_not_nil soon
  end

  test 'the CFP page is public, shareable and has link previews' do
    get cfp_path(@cfp_event)
    assert_response :success

    assert_select 'h1', text: 'Nairobi Ruby Night'
    assert_match 'Talks about Hotwire and Ractors', response.body
    assert_select 'a#submit-talk[href=?]', new_event_talk_proposal_path(@cfp_event)

    url = cfp_url(@cfp_event)
    assert_select 'link[rel=canonical][href=?]', url
    assert_select 'meta[property="og:url"][content=?]', url
    assert_select 'meta[property="og:title"][content*="Call for proposals: Nairobi Ruby Night"]'
    assert_select 'meta[name="twitter:card"][content="summary_large_image"]'
    assert_select '#share a[data-network=linkedin][href=?]',
                  "https://www.linkedin.com/sharing/share-offsite/?#{{ url: url }.to_query}"
    assert_select '#share a[data-network=whatsapp][href*=?]', ERB::Util.url_encode(url)
    assert_select '#share input[value=?]', url
  end

  test 'a closed CFP page still works and says it is closed' do
    @cfp_event.update!(cfp_opens_at: 1.month.ago, cfp_closes_at: 1.day.ago)

    get cfp_path(@cfp_event)
    assert_response :success
    assert_select '#cfp-status', text: /closed/i
    assert_select 'a#submit-talk', count: 0
  end

  test 'drafts and events without a CFP have no CFP page' do
    get cfp_path(open_cfp_event(status: 'draft'))
    assert_response :not_found

    get cfp_path(events(:published_upcoming))
    assert_response :not_found
  end

  test 'event page links to the CFP page and lets people share the event' do
    get event_path(@cfp_event)
    assert_select '#cfp a#cfp-page-link[href=?]', cfp_path(@cfp_event)
    assert_select '#share-event input[value=?]', event_url(@cfp_event)
    assert_select '#share-event', count: 1 # one share box, not one per section
  end

  test 'navbar links to the calls for speakers' do
    get root_path
    assert_select 'nav a[href=?]', cfps_path
  end

  # --- Homepage ---

  test 'homepage promotes the next African conference, open CFPs and upcoming events' do
    conference = open_cfp_event(title: 'Ruby Conf Africa', event_type: 'conference', international: true,
                                chapter: nil, ticket_url: 'https://tickets.example.com/rca')

    get root_path
    assert_response :success
    assert_select '#spotlight-conference', text: /Ruby Conf Africa/
    assert_select '#spotlight-conference a[href=?]', 'https://tickets.example.com/rca'
    assert_select '#spotlight-conference a[href=?]', cfp_path(conference)
    assert_select '#home-cfps', text: /Nairobi Ruby Night/
    assert_select '#home-events', text: /Nairobi Ruby Night/
  end

  test 'CFP page and cards show every day of a multi-day conference' do
    @cfp_event.update!(start_datetime: Time.zone.local(2027, 5, 21, 9), end_datetime: Time.zone.local(2027, 5, 22, 17))

    get cfp_path(@cfp_event)
    assert_select 'li', text: 'Friday, May 21 – Saturday, May 22, 2027'

    get cfps_path
    assert_select '.arc-date-badge .day', text: '21–22'
  end

  # --- SEO ---

  test 'event page has its own title, description and schema.org data with ticket offers' do
    @cfp_event.update!(description: 'An evening of Ruby talks in Nairobi.', location_name: 'iHub',
                       ticket_url: 'https://tickets.example.com/nrn')
    @cfp_event.ticket_tiers.create!(name: 'Student', price: 500, currency: 'KES')

    get event_path(@cfp_event)
    assert_select 'title', text: 'Nairobi Ruby Night | African Ruby Community'
    assert_select 'meta[name=description][content=?]', 'An evening of Ruby talks in Nairobi.'
    assert_select 'meta[property="og:type"][content=website]'

    data = JSON.parse(css_select('script[type="application/ld+json"]').first.text)
    assert_equal 'Event', data['@type']
    assert_equal 'Nairobi Ruby Night', data['name']
    assert_equal 'iHub', data.dig('location', 'name')
    assert_equal({ 'name' => 'Student', 'price' => '500.00', 'priceCurrency' => 'KES',
                   'url' => 'https://tickets.example.com/nrn' },
                 data['offers'].first.slice('name', 'price', 'priceCurrency', 'url'))
  end

  test 'shared event and CFP links get an absolute image URL, image alt and size' do
    @cfp_event.image.attach(io: Rails.root.join('app/assets/images/conference.jpg').open,
                            filename: 'cover.jpg', content_type: 'image/jpeg',
                            metadata: { 'analyzed' => true, 'width' => 1200, 'height' => 630 })

    [event_path(@cfp_event), cfp_path(@cfp_event)].each do |path|
      get path
      image = css_select('meta[property="og:image"]').first['content']
      assert_match %r{\Ahttp://www\.example\.com/rails/active_storage/blobs/}, image, path
      assert_match(/\Ahttp/, css_select('meta[name="twitter:image"]').first['content'])
      assert_select 'meta[property="og:image:alt"][content=?]', 'Nairobi Ruby Night'
      assert_select 'meta[property="og:image:width"][content="1200"]'
      assert_select 'meta[property="og:image:height"][content="630"]'
    end

    get event_path(@cfp_event)
    data = JSON.parse(css_select('script[type="application/ld+json"]').first.text)
    assert_match(/\Ahttp/, data['image'].first)
  end

  test 'event descriptions become clean plain text in link previews' do
    @cfp_event.update!(description: "<h2>Welcome to RubyConf</h2><p>This year&#39;s theme: Tom &amp; Jerry's \"code\"</p>")

    get event_path(@cfp_event)
    expected = %(Welcome to RubyConf This year's theme: Tom & Jerry's "code")
    assert_select 'meta[name=description][content=?]', expected
    assert_select 'meta[property="og:description"][content=?]', expected
    assert_select 'meta[name="twitter:description"][content=?]', expected
    # Escaped exactly once in the HTML
    assert_includes response.body, 'This year&#39;s theme: Tom &amp; Jerry&#39;s &quot;code&quot;'
    assert_not_includes response.body, '&amp;#39;'
  end

  test 'structured data cannot break out of its script tag' do
    @cfp_event.update!(title: 'Ruby </script><script>alert(1)</script>')
    get event_path(@cfp_event)
    assert_no_match '</script><script>alert(1)', response.body
  end

  test 'sitemap lists public pages, published events and CFP pages only' do
    draft = open_cfp_event(title: 'Hidden draft', status: 'draft')

    get sitemap_path
    assert_response :success
    assert_equal 'application/xml', response.media_type
    assert_includes response.body, "<loc>#{event_url(@cfp_event)}</loc>"
    assert_includes response.body, "<loc>#{cfp_url(@cfp_event)}</loc>"
    assert_includes response.body, "<loc>#{cfps_url}</loc>"
    assert_includes response.body, "<loc>#{chapter_url(chapters(:one))}</loc>"
    assert_not_includes response.body, event_url(draft)
  end

  # --- Speakers' status ---

  test 'acceptance email includes share links; other decisions do not' do
    speaker = create_test_user(email: 'share-speaker@example.com')
    proposal = create_proposal(event: @cfp_event, user: speaker, title: 'Ractors 101')

    proposal.decide!('under_review')
    perform_enqueued_jobs
    under_review = ActionMailer::Base.deliveries.last
    assert_no_match 'linkedin.com', under_review.html_part.body.to_s

    proposal.decide!('accepted')
    perform_enqueued_jobs
    accepted = ActionMailer::Base.deliveries.last
    assert_match 'linkedin.com/sharing', accepted.html_part.body.to_s
    assert_match ERB::Util.url_encode(event_url(@cfp_event, host: 'localhost:3000')), accepted.text_part.body.to_s
  end

  test 'accepted speakers can share from My talks' do
    speaker = create_test_user(email: 'share-speaker2@example.com')
    proposal = create_proposal(event: @cfp_event, user: speaker)
    sign_in speaker

    get talk_proposal_path(proposal)
    assert_select '#share-acceptance', count: 0

    proposal.decide!('accepted')
    get talk_proposal_path(proposal)
    assert_select '#share-acceptance #share-speaking input[value=?]', event_url(@cfp_event)
  end
end
