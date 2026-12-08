# frozen_string_literal: true

# Remember the GitHub account a user signed up with, so "Continue with GitHub"
# finds them again even when GitHub doesn't share an email address.
class AddGithubIdentityToUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.string :provider
      t.string :uid
    end
    add_index :users, %i[provider uid], unique: true
  end
end
