Rails.application.routes.draw do
  root "diagnoses#new"
  resources :diagnoses, only: %i[new create show] do
    member { post :reincarnate }
  end
  get "sources", to: "diagnoses#sources", as: :sources
  get "hello", to: "hello#index"
end
