# frozen_string_literal: true

# An event's materials, for its attendees with an account, and where the people
# who can edit the event add them: /events/:event_id/materials
class EventMaterialsController < ApplicationController
  before_action :set_event
  before_action -> { authorize! :read_materials, @event }, only: :index
  before_action -> { authorize! :update, @event }, except: :index
  before_action :set_material, only: %i[edit update destroy]

  def index
    @material = EventMaterial.new
  end

  def edit; end

  def create
    @material = EventMaterial.new(material_params.merge(event: @event))
    return redirect_to(event_materials_path(@event), notice: t('event_materials.flash.added')) if @material.save

    render :index, status: :unprocessable_content
  end

  def update
    return redirect_to(event_materials_path(@event), notice: t('event_materials.flash.updated')) if @material.update(material_params)

    render :edit, status: :unprocessable_content
  end

  def destroy
    @material.destroy!
    redirect_to event_materials_path(@event), notice: t('event_materials.flash.removed'), status: :see_other
  end

  # POST /events/:event_id/materials/announce
  def announce
    message = @event.announce_materials! ? { notice: t('event_materials.flash.announced') } : { alert: t('event_materials.flash.not_announced') }
    redirect_to event_materials_path(@event), message
  end

  private

  def set_event
    @event = Event.find_by!(slug: params[:event_id])
  end

  def set_material
    @material = @event.materials.find(params[:id])
  end

  def material_params
    params.expect(event_material: %i[title url notes])
  end
end
