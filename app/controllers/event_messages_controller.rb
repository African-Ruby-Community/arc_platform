# frozen_string_literal: true

# Messages to everyone registered for an event: /events/:event_id/messages.
# Organization admins only.
class EventMessagesController < ApplicationController
  before_action :set_event
  before_action -> { authorize! :message_attendees, @event }

  def index
    @message = EventMessage.new
  end

  def create
    @message = EventMessage.new(message_params.merge(event: @event, sender: current_user))
    return redirect_to(event_messages_path(@event), notice: t('event_messages.sent')) if @message.deliver_to_attendees!

    render :index, status: :unprocessable_content
  end

  private

  def set_event
    @event = Event.find_by!(slug: params[:event_id])
  end

  def message_params
    params.expect(event_message: %i[subject body])
  end
end
