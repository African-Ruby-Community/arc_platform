# frozen_string_literal: true

# Type and size checks for uploaded images. Only checked when a new file is
# attached, so records with an older image can still be edited.
module ValidatesImage
  extend ActiveSupport::Concern

  # No SVG: it can contain scripts
  IMAGE_CONTENT_TYPES = %w[image/jpeg image/png image/webp].freeze
  IMAGE_MAX_SIZE = 10.megabytes

  class_methods do
    def validates_image(name)
      validates name, content_type: IMAGE_CONTENT_TYPES, size: { less_than_or_equal_to: IMAGE_MAX_SIZE },
                      if: -> { attachment_changes.key?(name.to_s) }
    end
  end
end
