# frozen_string_literal: true

class Company < ApplicationRecord
  include ValidatesImage

  has_one_attached :logo

  validates :name, presence: true
  validates :country, presence: true
  validates :slug, presence: true, uniqueness: true
  # Any member can submit a company: its links end up on a public page
  validates :website_url, :careers_url, http_url: true, allow_blank: true
  validates_image :logo

  before_validation :generate_slug, if: -> { name.present? && (slug.blank? || name_changed?) }

  scope :published, -> { where(published: true) }
  scope :featured, -> { where(featured: true) }

  def to_param
    slug
  end

  private

  def generate_slug
    base_slug = name.parameterize
    candidate_slug = base_slug
    counter = 1

    while Company.where(slug: candidate_slug).where.not(id: id).exists?
      candidate_slug = "#{base_slug}-#{counter}"
      counter += 1
    end

    self.slug = candidate_slug
  end
end
