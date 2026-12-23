# frozen_string_literal: true

# Import tickets from a CSV file: /events/:event_id/ticket_import/new.
# Organization admins only.
class TicketImportsController < ApplicationController
  before_action :set_event
  before_action -> { authorize! :import_tickets, @event }

  def new
    @import = TicketImport.new(event: @event)
  end

  def create
    @import = TicketImport.new(event: @event, file: params.dig(:ticket_import, :file))
    return redirect_to(event_attendees_path(@event), notice: t('ticket_imports.done', count: @import.added)) if @import.save

    render :new, status: :unprocessable_content
  end

  private

  def set_event
    @event = Event.find_by!(slug: params[:event_id])
  end
end
