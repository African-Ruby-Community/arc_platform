# frozen_string_literal: true

# Materials for an event's attendees, and the one email about them. Organizers
# send it when they're ready, so adding five links doesn't send five emails.
module EventMaterialsSharing
  extend ActiveSupport::Concern

  included do
    has_many :materials, -> { order(:created_at) }, class_name: 'EventMaterial', dependent: :destroy, inverse_of: :event
  end

  def materials_announceable?
    status == 'published' && materials_announced_at.nil? && materials.exists?
  end

  # Guests who already had their one invite, so announcing won't email them
  def guests_not_told_about_materials
    registrations.active.guests.already_invited.where.not(email: User.where.not(confirmed_at: nil).select(:email))
  end

  # Once per event. False if it was already done, or there's nothing to share.
  def announce_materials!
    with_lock do
      next false unless materials_announceable?

      update_columns(materials_announced_at: Time.current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations -- an old event that's no longer valid can still share
      AnnounceEventMaterialsJob.perform_later(self)
      true
    end
  end
end
