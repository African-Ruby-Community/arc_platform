# frozen_string_literal: true

module MembershipsHelper
  # Leaving a chapter you administer also removes your admin rights: say so
  def leave_chapter_confirm(membership)
    key = membership&.role_admin? ? 'memberships.leave_confirm_admin' : 'memberships.leave_confirm'
    t(key, chapter: membership&.chapter&.name)
  end

  # <option>s for a chapter select, grouped by country and sorted by name.
  # Chapters without a country are listed last under "Other".
  def grouped_chapter_options(chapters = Chapter.all, selected: nil)
    groups = chapters.includes(:country).group_by { |chapter| chapter.country&.name }
    sorted = groups.sort_by { |country, _| [country.nil? ? 1 : 0, country.to_s] }

    grouped_options_for_select(
      sorted.map do |country, list|
        [country || t('memberships.other_country'), list.sort_by(&:name).map { |chapter| [chapter.name, chapter.id] }]
      end,
      selected
    )
  end
end
