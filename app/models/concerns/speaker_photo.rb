# frozen_string_literal: true

# High-resolution speaker photo on a talk proposal, asked for once the talk is
# accepted. Uploaded by the browser straight to storage; pages show the
# :display variant, made once in the background.
module SpeakerPhoto
  extend ActiveSupport::Concern

  PHOTO_CONTENT_TYPES = %w[image/jpeg image/png image/webp].freeze
  PHOTO_MAX_SIZE = 10.megabytes

  included do
    has_one_attached :speaker_photo do |attachable|
      attachable.variant :display, resize_to_limit: [600, 600], format: :webp, preprocessed: true
    end

    validates :speaker_photo, content_type: PHOTO_CONTENT_TYPES, size: { less_than_or_equal_to: PHOTO_MAX_SIZE }
  end

  # Accepted speakers add or replace their photo until the event ends
  def photo_editable?
    accepted? && event.end_datetime > Time.current
  end

  # Still to do after acceptance
  def photo_missing?
    accepted? && !speaker_photo.attached?
  end

  # The resized copy for pages, or the original if this server can't make
  # variants (libvips not installed): a big image beats a broken one
  def speaker_photo_for_display
    return unless speaker_photo.attached?

    ActiveStorage.variant_transformer ? speaker_photo.variant(:display) : speaker_photo
  end
end
