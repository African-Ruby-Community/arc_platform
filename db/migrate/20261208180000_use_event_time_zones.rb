# frozen_string_literal: true

# Event times were entered and shown in UTC (the app's zone) although
# organizers typed local (Kenya, UTC+3) times. Give every event a real time zone
# (IANA name, default Africa/Nairobi) and keep the wall-clock times organizers
# typed: 18:00 stays 18:00, now meaning 18:00 EAT.
class UseEventTimeZones < ActiveRecord::Migration[8.1]
  COLUMNS = %w[start_datetime end_datetime cfp_opens_at cfp_closes_at].freeze
  ZONE = 'Africa/Nairobi'

  def up
    change_column_default :events, :timezone, from: 'UTC', to: ZONE
    shift = COLUMNS.map { |c| "#{c} = (#{c} AT TIME ZONE '#{ZONE}') AT TIME ZONE 'UTC'" }.join(', ')
    execute "UPDATE events SET #{shift}, timezone = '#{ZONE}'"
  end

  def down
    shift = COLUMNS.map { |c| "#{c} = (#{c} AT TIME ZONE 'UTC') AT TIME ZONE '#{ZONE}'" }.join(', ')
    execute "UPDATE events SET #{shift}, timezone = 'UTC'"
    change_column_default :events, :timezone, from: ZONE, to: 'UTC'
  end
end
