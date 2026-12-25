# frozen_string_literal: true

require 'csv'

# Who registered for an event, for the people who can edit it (the chapter's
# admins and organization admins): /events/:event_id/attendees(.csv)
class EventAttendeesController < ApplicationController
  CSV_COLUMNS = %w[name email status registered_at cancelled_at future_events_opt_in member source ticket].freeze

  before_action :set_event
  before_action { authorize! :update, @event }

  # GET /events/:event_id/attendees
  def index
    # Registrations never confirmed by the owner of the address aren't shown,
    # nor counted except as waiting: the details may have been typed by someone else
    @registrations = @event.registrations.visible_to_organizers.with_details.includes(:user, :tickets)
                           .in_order_of(:status, EventRegistration::STATUSES).order(:created_at)
    respond_to do |format|
      format.html { set_counts }
      format.csv do
        send_data attendees_csv, type: 'text/csv; charset=utf-8',
                                 filename: "#{@event.slug}-attendees-#{Date.current.iso8601}.csv"
      end
    end
  end

  private

  def set_event
    @event = Event.find_by!(slug: params[:event_id])
  end

  # Guests whose details were deleted after the event still count
  def set_counts
    @counts = @event.registrations.visible_to_organizers.group(:status).count
                    .merge('pending' => @event.registrations.pending.count)
    @anonymized_count = @event.registrations.anonymized.count
  end

  def attendees_csv
    CSV.generate do |csv|
      csv << CSV_COLUMNS
      @registrations.each do |registration|
        csv << [registration.name, registration.email, registration.status, registration.created_at.iso8601,
                registration.cancelled_at&.iso8601, registration.future_events_opt_in?, registration.user_id.present?,
                registration.source, registration.ticket_tiers.join(', ')]
               .map { |value| spreadsheet_safe(value) }
      end
    end
  end

  # Names are typed by the public: a leading = + - @ would run as a formula in
  # Excel or Sheets, so prefix it with a quote
  def spreadsheet_safe(value)
    value.is_a?(String) && value.start_with?('=', '+', '-', '@', "\t", "\r") ? "'#{value}" : value
  end
end
