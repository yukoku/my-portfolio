Rails.application.routes.draw do
  root 'static_pages#home'
  devise_for :users, :controllers => {
    registrations: 'users/registrations',
    invitations: 'users/invitations'
  }

  get '/about', to: 'static_pages#about'
  resource :dashboard, only: :show
  resource :ticket_search, only: :show
  resources :users, only: %i[index show destroy], controller: 'users/users'
  resources :projects do
    resource :board, only: :show
    resources :members, only: %i[new create edit update destroy], controller: 'project_members'
    resources :ticket_metadata_options, only: %i[index create update destroy], path: 'ticket_options' do
      patch 'move', on: :member
    end
    resources :ticket_drafts, only: %i[new create show update destroy]
    resources :tickets, except: :index do
      delete 'destroy_attached_file', on: :member
      resource :status, only: :update, controller: 'ticket_statuses'
      resources :comments, only: %i[create destroy]
    end
  end
  get '/users/:id/tickets', to: 'tickets#index', as: 'tickets'

  if Rails.env.development?
    mount LetterOpenerWeb::Engine, at: "/letter_opener"
  end
end
