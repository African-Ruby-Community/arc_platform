# frozen_string_literal: true

# Event times are stored in UTC. They are shown in the event's own time zone
# (Event#time_zone), converted explicitly here, and visitors in another zone
# also get their local time from the browser (local_time_controller.js).
module EventTimesHelper
  EVENT_TIME_FORMATS = {
    date: '%B %d, %Y', long_date: '%A, %B %-d, %Y', time: '%I:%M %p', zone: '%Z',
    time_zone: '%I:%M %p %Z', day: '%-d', month: '%b', deadline: '%Y-%m-%d %H:%M %Z',
    day_time: '%b %-d, %I:%M %p', day_time_zone: '%b %-d, %I:%M %p %Z'
  }.freeze

  # The attribute as a time in the event's zone (nil if blank)
  def event_local(event, attribute)
    event.public_send(attribute)&.in_time_zone(event.time_zone)
  end

  # <time datetime="2027-05-21T08:00:00+03:00">May 21, 2027</time>
  def event_time(event, attribute, format = :date)
    time = event_local(event, attribute)
    return '' unless time

    tag.time(time.strftime(EVENT_TIME_FORMATS.fetch(format)), datetime: time.iso8601)
  end

  # "08:00 AM – 09:00 AM EAT", or with dates when the event spans several days:
  # "May 21, 08:00 AM – May 22, 05:00 PM EAT"
  def event_time_range(event)
    start = event_local(event, :start_datetime)
    finish = event_local(event, :end_datetime)
    return event_time(event, :start_datetime, :time_zone) unless start && finish

    if start.to_date == finish.to_date
      safe_join([event_time(event, :start_datetime, :time), ' – ', event_time(event, :end_datetime, :time_zone)])
    else
      safe_join([event_time(event, :start_datetime, :day_time), ' – ', event_time(event, :end_datetime, :day_time_zone)])
    end
  end

  # The event's dates, all of them for multi-day events (in the event's zone):
  #   :short  "May 21, 2027" · "May 21 – 22, 2027" · "May 30 – June 1, 2027"
  #   :long   "Friday, May 21, 2027" · "Friday, May 21 – Saturday, May 22, 2027"
  # Different years give the full date on both sides.
  DATE_RANGE_FORMATS = {
    short: { single: :date, month: ['%B %-d', '%-d, %Y'], year: ['%B %-d', '%B %-d, %Y'] },
    long: { single: :long_date, month: ['%A, %B %-d', '%A, %B %-d, %Y'], year: ['%A, %B %-d', '%A, %B %-d, %Y'] }
  }.freeze

  def event_date_range(event, style = :short)
    formats = DATE_RANGE_FORMATS.fetch(style)
    start = event_local(event, :start_datetime)
    finish = event_local(event, :end_datetime)
    return '' unless start
    return event_time(event, :start_datetime, formats[:single]) if finish.nil? || start.to_date == finish.to_date

    first, last = date_range_formats(formats, start, finish)
    safe_join([tag.time(start.strftime(first), datetime: start.iso8601), ' – ',
               tag.time(finish.strftime(last), datetime: finish.iso8601)])
  end

  # Date badge on event cards: "21" / "MAY", or "21–22" / "MAY" for a
  # multi-day event, "30–1" / "MAY–JUN" across months
  def event_badge_day(event)
    event_badge_dates(event).map { |date| date.strftime('%-d') }.join('–')
  end

  def event_badge_month(event)
    months = event_badge_dates(event).map { |date| date.strftime('%b') }
    months.uniq.join('–')
  end

  # Plain text deadline for sentences, emails and meta tags: "2027-01-30 07:01 EAT"
  def cfp_deadline(event, attribute = :cfp_closes_at)
    event_local(event, attribute)&.strftime(EVENT_TIME_FORMATS[:deadline])
  end

  def date_range_formats(formats, start, finish)
    return [formats[:single], formats[:single]].map { |key| EVENT_TIME_FORMATS.fetch(key) } if start.year != finish.year

    start.month == finish.month ? formats[:month] : formats[:year]
  end

  def event_badge_dates(event)
    start = event_local(event, :start_datetime)
    finish = event_local(event, :end_datetime) || start
    return [] unless start

    start.to_date == finish.to_date ? [start] : [start, finish]
  end

  # Hidden placeholder the browser fills with the visitor's own time, only when
  # their zone differs from the event's ("Your time: Fri, May 21, 3:00 – 4:00 PM AEST")
  def viewer_time_hint(event, attribute, end_attribute = nil, css: 'text-xs arc-text-faint')
    time = event_local(event, attribute)
    return '' unless time

    finish = end_attribute && event_local(event, end_attribute)
    tag.span('', hidden: true, class: css,
                 data: { controller: 'local-time', local_time_at_value: time.iso8601,
                         local_time_end_value: finish&.iso8601,
                         local_time_zone_value: event.time_zone.tzinfo.identifier,
                         local_time_label_value: t('events.time.your_time') })
  end
end
