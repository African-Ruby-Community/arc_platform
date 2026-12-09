# frozen_string_literal: true

module EventsHelper
  # "KES 5,000" / "USD 49.50" / "Free"
  def ticket_price(tier)
    return t('events.show.free_event') if tier.free?

    amount = tier.price
    precision = (amount % 1).zero? ? 0 : 2
    "#{tier.currency} #{number_with_delimiter(number_with_precision(amount, precision: precision))}"
  end

  # Lowest paid tier, for "From KES 2,000"
  def lowest_ticket_price(event)
    tier = event.ticket_tiers.min_by(&:price_cents)
    tier && ticket_price(tier)
  end

  # African time zones offered on the event form (IANA names), with UTC offsets
  EVENT_TIME_ZONES = %w[
    Africa/Nairobi Africa/Kampala Africa/Dar_es_Salaam Africa/Addis_Ababa Africa/Kigali
    Africa/Lagos Africa/Accra Africa/Abidjan Africa/Dakar Africa/Kinshasa Africa/Lusaka
    Africa/Harare Africa/Maputo Africa/Johannesburg Africa/Cairo Africa/Khartoum
    Africa/Casablanca Africa/Algiers Africa/Tunis Etc/UTC
  ].freeze

  def event_time_zone_options
    EVENT_TIME_ZONES.map do |name|
      zone = ActiveSupport::TimeZone[name]
      ["#{name.split('/').last.tr('_', ' ')} (UTC#{zone.now.formatted_offset})", name]
    end
  end

  # Whole event image inside a fixed-size (relative, overflow-hidden) box:
  # object-contain over a blurred copy, so nothing is cropped or stretched
  # The image sits on a light backdrop in both themes, not a theme colour:
  # logos and posters with transparent backgrounds (often dark text) are made
  # for light backgrounds and would fade into a dark one.
  def fitted_event_image(event, image_class: '')
    safe_join([
                image_tag(event.image, alt: '', aria: { hidden: true },
                                       class: 'absolute inset-0 w-full h-full object-cover scale-125 blur-3xl'),
                tag.div(class: 'absolute inset-0 event-cover-veil'), # softens the blur, same in light and dark
                image_tag(event.image, alt: event.title, loading: 'lazy',
                                       class: "relative w-full h-full object-contain #{image_class}")
              ])
  end

  # Short plain-text summary for meta descriptions and link previews
  # Plain text summary for meta tags and structured data. Descriptions are
  # stored as HTML: keep a space between blocks ("<h2>A</h2><p>B</p>" is
  # "A B", not "AB") and decode entities, so the meta tag escapes text once.
  def event_summary(event, length: 160)
    text = plain_text(event.description)
    text = t('seo.event_fallback', event: event.title, organizer: event.organizer_name) if text.blank?
    # String#truncate, not the truncate helper: the result is plain text that
    # content_for and the SEO partial escape exactly once
    text.truncate(length, separator: ' ')
  end

  BLOCK_TAGS = %r{</?(?:p|div|h[1-6]|li|ul|ol|br|blockquote|pre|tr|td|th|section|article|figure|figcaption)\b[^>]*>}i

  def plain_text(html)
    CGI.unescapeHTML(strip_tags(html.to_s.gsub(BLOCK_TAGS, ' '))).squish
  end

  # Absolute URL: link previews (WhatsApp, LinkedIn, X...) and search engines
  # ignore image paths without the host
  def event_image_url(event)
    event.image.attached? ? rails_blob_url(event.image) : image_url('conference.jpg')
  end

  # Width and height of the uploaded image, when known, so platforms can lay
  # out the preview before downloading the image
  def event_image_size(event)
    return {} unless event.image.attached?

    event.image.blob.metadata.slice('width', 'height').compact
  end

  # schema.org Event structured data, so search engines can show the event
  # (date, place, tickets) directly in results
  def event_json_ld(event)
    data = event_schema(event)
    offers = event_offers(event)
    data['offers'] = offers if offers.any?
    json_escape(data.compact.to_json).html_safe # rubocop:disable Rails/OutputSafety
  end

  private

  def event_schema(event)
    {
      '@context' => 'https://schema.org', '@type' => 'Event',
      'name' => event.title, 'description' => event_summary(event, length: 500),
      'startDate' => event_local(event, :start_datetime)&.iso8601,
      'endDate' => event_local(event, :end_datetime)&.iso8601,
      'eventStatus' => 'https://schema.org/EventScheduled',
      'eventAttendanceMode' => 'https://schema.org/OfflineEventAttendanceMode',
      'url' => event_url(event), 'image' => [event_image_url(event)],
      'location' => event_place(event),
      'organizer' => { '@type' => 'Organization', 'name' => event.organizer_name, 'url' => root_url }
    }
  end

  def event_place(event)
    address = [event.chapter&.location, event.chapter&.country&.name].compact_blank.join(', ')
    place = { '@type' => 'Place', 'name' => event.location_name.presence || t('events.show.location_tba') }
    place['address'] = address if address.present?
    if event.latitude.present? && event.longitude.present?
      place['geo'] = { '@type' => 'GeoCoordinates', 'latitude' => event.latitude.to_f, 'longitude' => event.longitude.to_f }
    end
    place
  end

  def event_offers(event)
    url = event.ticket_url.presence || event_url(event)
    if event.ticket_tiers.any?
      event.ticket_tiers.map do |tier|
        { '@type' => 'Offer', 'name' => tier.name, 'price' => format('%.2f', tier.price),
          'priceCurrency' => tier.currency, 'url' => url, 'availability' => 'https://schema.org/InStock' }
      end
    elsif event.payment_status != 'paid'
      [{ '@type' => 'Offer', 'price' => '0', 'priceCurrency' => 'USD', 'url' => url,
         'availability' => 'https://schema.org/InStock' }]
    else
      []
    end
  end
end
