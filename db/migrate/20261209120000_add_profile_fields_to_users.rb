# frozen_string_literal: true

# Member profiles (/members/:slug): visible to signed-in users only, and only
# when the member opts in. Existing members start private.
class AddProfileFieldsToUsers < ActiveRecord::Migration[8.1]
  class MigrationUser < ApplicationRecord
    self.table_name = 'users'
  end

  def up
    change_table :users, bulk: true do |t|
      t.boolean :profile_public, default: false, null: false
      t.text :bio
      t.string :profile_slug
    end

    backfill_profile_slugs
    change_column_null :users, :profile_slug, false
    add_index :users, :profile_slug, unique: true
  end

  def down
    remove_index :users, :profile_slug
    change_table :users, bulk: true do |t|
      t.remove :profile_public, :bio, :profile_slug
    end
  end

  private

  def backfill_profile_slugs
    taken = Set.new
    MigrationUser.reset_column_information
    MigrationUser.order(:id).find_each do |user|
      base = user.name.to_s.parameterize.presence || 'member'
      slug = base
      counter = 1
      while taken.include?(slug)
        slug = "#{base}-#{counter}"
        counter += 1
      end
      taken << slug
      user.update_columns(profile_slug: slug) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
