# frozen_string_literal: true

# Something shared with an event's attendees: a link (slides, recording, repo),
# notes (setup instructions), or both. Only registered attendees with an
# account and the event's admins see it (Ability: :read_materials).
class EventMaterial < ApplicationRecord
  belongs_to :event

  normalizes :url, with: ->(url) { url.strip.presence }

  validates :title, presence: true, length: { maximum: 120 }
  validates :url, format: { with: %r{\Ahttps?://\S+\z}, allow_blank: true }, length: { maximum: 2000 }
  validates :notes, length: { maximum: 5000 }
  validate :link_or_notes

  private

  def link_or_notes
    errors.add(:base, :link_or_notes) if url.blank? && notes.blank?
  end
end
