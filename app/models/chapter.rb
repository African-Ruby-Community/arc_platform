# frozen_string_literal: true

# == Schema Information
#
# Table name: chapters
#
#  id          :bigint           not null, primary key
#  description :text
#  location    :string
#  name        :string
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  country_id  :bigint
#
# Indexes
#
#  index_chapters_on_country_id  (country_id)
#  index_chapters_on_name        (name) UNIQUE
#
class Chapter < ApplicationRecord
  # Attachments
  has_one_attached :image

  # Associations
  belongs_to :country
  has_many :projects, dependent: :nullify
  has_many :users_chapters, dependent: :destroy
  has_many :users, through: :users_chapters
  # The people who run the chapter on the ground, listed on its page. Separate
  # from chapter admins (role_admin), who maintain it on the platform.
  has_many :organizer_memberships, -> { organizers }, class_name: 'UsersChapter', inverse_of: :chapter,
                                                      dependent: nil # removed with users_chapters
  has_many :organizers, through: :organizer_memberships, source: :user
  has_many :events, dependent: :destroy

  # Validations
  validates :name, :location, :description, presence: true
  validates :name, uniqueness: true

  ##
  # Image validation not working because of 'no implicit conversion of StringIO into String' error
  # validates :image, attached: true, content_type: %i[jpg png jpeg],
  #           dimension: {
  #             width: 400, height: 225,
  #             message: 'is not given between dimension. It should be 400x225',
  #           }

  # Instance methods
  def upcoming_events
    events.published
          .upcoming
          .order(:start_datetime)
  end

  def past_events
    events.published
          .past
          .order(start_datetime: :desc)
  end

  def member_count
    users.count
  end
end
