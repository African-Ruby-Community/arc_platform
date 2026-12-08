# frozen_string_literal: true

Rails.application.routes.draw do
  authenticate :user do
    mount Motor::Admin => '/admin'
  end
  resources :projects, only: %i[index show]
  resources :chapters, only: %i[index show]
  resources :countries, only: %i[index show]
  resources :learning_materials, only: %i[index]
  resources :events do
    resources :talk_proposals, only: %i[new create]
    # Reviewers: /events/:event_id/proposals
    resources :reviews, controller: :proposal_reviews, path: 'proposals', only: %i[index show update]
  end
  # "My talks": the speaker's own proposals
  resources :talk_proposals, only: %i[index show edit update] do
    member { patch :withdraw }
  end
  resources :conferences, only: %i[index]
  devise_for :users, controllers: {
    registrations: 'users/registrations', # Override devise registration controller
    sessions: 'users/sessions',
    passwords: 'users/passwords',
    omniauth_callbacks: 'users/omniauth_callbacks'
  }
  # "My chapters" in the profile: /profile/chapters
  scope :profile do
    resources :chapters, controller: :memberships, as: :memberships, only: %i[index create update destroy]
  end
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Defines the root path route ("/")
  root 'landing#index'

  get "about_us", to: "landing#about", as: :landing_about
  get "code_of_conduct", to: "landing#code_of_conduct", as: :landing_code_of_conduct
  get "learn", to: "landing#learn", as: :landing_learn
  get "/built-with-ruby", to: "companies#index", as: :built_with_ruby
  resources :companies, only: [:new, :create]
end
