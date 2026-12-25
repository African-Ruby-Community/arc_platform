# frozen_string_literal: true

Rails.application.routes.draw do
  # Kamal only switches to a new version once this answers
  get 'up', to: 'rails/health#show', as: :rails_health_check

  # Our other addresses lead to the main one
  constraints(host: /\A(www\.rubycommunity\.africa|(www\.)?nairuby\.org)\z/) do
    match '(*path)', via: :all, to: redirect { |_params, request| "https://rubycommunity.africa#{request.fullpath}" }
  end

  authenticate :user do
    # Not until two-step sign-in is done: see TwoFactorGate
    constraints(->(request) { TwoFactorSession.new(request.env['warden']).passed? }) do
      mount Motor::Admin => '/admin'
    end
    get '/admin(/*path)', to: redirect('/two_factor_challenge', status: 302)
  end
  # Content security policy reports from browsers
  resources :csp_reports, only: %i[create]
  resources :projects, only: %i[index show]
  resources :chapters, only: %i[index show] do
    # The chapter's team: organizers and admins, chosen from its members
    resources :team, controller: :chapter_team, as: :team_members, only: %i[index update]
  end
  resources :countries, only: %i[index show]
  resources :learning_materials, only: %i[index]
  resources :events do
    # Publish, unpublish or archive from the event page
    resource :status, controller: :event_statuses, only: %i[update]
    # Attendee registration: the public form, and the organizers' list (+ .csv)
    get 'register', to: 'event_registrations#new', as: :register
    post 'register', to: 'event_registrations#create'
    resources :attendees, controller: :event_attendees, only: %i[index]
    # Organization admins add tickets from the ticketing site's CSV file
    resource :ticket_import, only: %i[new create]
    # Organization admins email everyone registered
    resources :messages, controller: :event_messages, only: %i[index create]
    # For attendees with an account; organizers add them and announce them once
    resources :materials, controller: :event_materials, only: %i[index create edit update destroy] do
      post :announce, on: :collection
    end
    resources :talk_proposals, only: %i[new create]
    # Reviewers: /events/:event_id/proposals
    resources :reviews, controller: :proposal_reviews, path: 'proposals', only: %i[index show update]
  end
  # The ticketing site tells us about tickets sold
  post 'webhooks/ticketing', to: 'ticketing_webhooks#create', as: :ticketing_webhook
  # Events the signed-in member is registered for
  resources :my_registrations, only: %i[index]
  # View or cancel a registration from the confirmation email (no sign-in)
  resources :registrations, controller: :manage_registrations, as: :attendee_registrations, param: :token, only: %i[show] do
    member do
      patch :confirm
      patch :cancel
    end
  end

  # Reviewers: every event with proposals to review
  get 'proposals', to: 'review_inbox#index', as: :review_inbox

  # Two-step sign-in: set it up, and the code asked when signing in
  resource :two_factor, only: %i[show new create destroy] do
    post :backup_codes
  end
  resource :two_factor_challenge, only: %i[show create]

  # Member profiles: signed-in users only, public or private by member choice
  resources :members, only: %i[show], param: :slug do
    resource :two_factor_reset, only: %i[create]
  end

  # "My talks": the speaker's own proposals
  resources :talk_proposals, only: %i[index show edit update] do
    member { patch :withdraw }
    # Accepted speakers: high-resolution photo, uploaded straight to storage
    resource :speaker_photo, only: %i[edit update]
    resources :speaker_photo_uploads, only: %i[create]
  end
  resources :conferences, only: %i[index]
  # Public calls for proposals: /cfp lists them, /cfp/:id is the page to share
  get 'cfp', to: 'calls_for_proposals#index', as: :cfps
  get 'cfp/:id', to: 'calls_for_proposals#show', as: :cfp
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
  get "privacy", to: "landing#privacy", as: :landing_privacy
  get "learn", to: "landing#learn", as: :landing_learn
  get "/built-with-ruby", to: "companies#index", as: :built_with_ruby
  # Always up to date: lists published events and calls for proposals
  get 'sitemap.xml', to: 'sitemaps#show', as: :sitemap, defaults: { format: :xml }
  resources :companies, only: [:new, :create]
end
