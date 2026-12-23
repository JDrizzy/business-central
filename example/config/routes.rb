Rails.application.routes.draw do
  root 'demo#index'
  post '/login', to: 'demo#login', as: :login
  get '/oauth/callback', to: 'demo#callback', as: :oauth_callback
  get '/vendors', to: 'demo#vendors', as: :vendors
  delete '/logout', to: 'demo#logout', as: :logout
end
