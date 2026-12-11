# frozen_string_literal: true

# Publish, unpublish or archive an event from its page, without opening the
# edit form. Same permission as editing the event.
class EventStatusesController < ApplicationController
  # PATCH /events/:event_id/status  (status=draft|published|archived)
  def update
    @event = Event.find_by!(slug: params[:event_id])
    authorize! :update, @event

    status = params[:status].to_s
    return redirect_to(@event, alert: t('event_management.flash.unknown_status')) unless Event::STATUSES.include?(status)

    if @event.update(status: status)
      redirect_to @event, notice: t("event_management.flash.#{status}")
    else
      redirect_to @event, alert: t('event_management.flash.invalid', errors: @event.errors.full_messages.to_sentence)
    end
  end
end
