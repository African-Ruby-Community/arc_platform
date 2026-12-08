# frozen_string_literal: true

# Marks accounts whose password was generated for them (GitHub sign up), so the
# profile page doesn't ask for a "current password" the user never saw.
class AddGeneratedPasswordToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :generated_password, :boolean, null: false, default: false
  end
end
