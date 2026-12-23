# frozen_string_literal: true

# "My registrations": the events a member is registered for
class MyRegistrationsController < ApplicationController
  # GET /my_registrations
  def index
    @registrations = current_user.event_registrations.active.joins(:event).merge(Event.where.not(status: 'draft'))
                                 .includes(:event).order('events.start_datetime DESC')
    @events_with_materials = EventMaterial.where(event_id: @registrations.map(&:event_id)).distinct.pluck(:event_id)
  end
end
