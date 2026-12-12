# frozen_string_literal: true

# /sitemap.xml, built on each request so new events and calls for proposals are
# picked up by search engines without a regeneration step.
class SitemapsController < ApplicationController
  skip_before_action :authenticate_user!

  STATIC_PAGES = %i[root landing_about landing_learn landing_code_of_conduct landing_privacy built_with_ruby
                    chapters events conferences cfps new_user_registration].freeze

  Entry = Struct.new(:loc, :lastmod, :changefreq, :priority)

  def show
    @entries = static_entries + event_entries + cfp_entries + chapter_entries
    expires_in 1.hour, public: true
  end

  private

  def events
    @events ||= Event.published.order(start_datetime: :desc).to_a
  end

  def static_entries
    STATIC_PAGES.map { |page| Entry.new(public_send("#{page}_url"), nil, 'weekly', nil) }
  end

  def event_entries
    events.map do |event|
      upcoming = event.start_datetime&.future?
      Entry.new(event_url(event), event.updated_at, upcoming ? 'weekly' : 'yearly', upcoming ? 0.9 : 0.4)
    end
  end

  def cfp_entries
    events.select(&:cfp_opens_at).map do |event|
      Entry.new(cfp_url(event), event.updated_at, nil, event.cfp_open? ? 0.9 : 0.3)
    end
  end

  def chapter_entries
    Chapter.find_each.map { |chapter| Entry.new(chapter_url(chapter), chapter.updated_at, nil, nil) }
  end
end
