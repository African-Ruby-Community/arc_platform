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

  # Plain text deadline for sentences, emails and meta tags: "2027-01-30 07:01 EAT"
  def cfp_deadline(event, attribute = :cfp_closes_at)
    event_local(event, attribute)&.strftime(EVENT_TIME_FORMATS[:deadline])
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
