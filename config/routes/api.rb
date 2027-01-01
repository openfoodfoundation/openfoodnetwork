# frozen_string_literal: true

Openfoodnetwork::Application.routes.draw do
  mount Rswag::Ui::Engine => '/api-docs'
  mount Rswag::Api::Engine => '/api-docs'

  namespace :api do
    # Mount DFC API endpoints
    #
    # The DFC prototype is still pointing to the old URL though:
    mount DfcProvider::Engine, at: '/dfc-v1.6/', as: :legacy_dfc_provider_engine
    mount DfcProvider::Engine, at: '/dfc-v1.7/', as: :v1_7_dfc_provider_engine

    # Latest implemented version:
    mount DfcProvider::Engine, at: '/dfc/'

    namespace :v0 do
      resources :products, only: [:show, :create, :update, :destroy] do
        collection do
          get :bulk_products
          get :overridable
        end
        post :clone

        resources :variants, except: [:new, :edit]
      end

      resources :variants, only: [:index]

      resources :orders, only: [:index, :show, :update] do
        member do
          put :capture
          put :ship
        end

        resources :shipments, only: [:create, :update] do
          member do
            put :ready
            put :ship
            put :add
            put :remove
          end
        end
      end

      resources :enterprises, only: [:create, :update] do
        post :update_image, on: :member

        resource :logo, only: [:destroy]
        resource :promo_image, only: [:destroy]
        resource :terms_and_conditions, only: [:destroy]
      end

      resources :shops, only: [:show] do
        collection do
          get :closed_shops
        end
      end

      resources :order_cycles, only: [] do
        get :products, on: :member
        get :taxons, on: :member
        get :properties, on: :member
      end

      resources :exchanges, only: [:show], to: 'exchange_products#index' do
        get :products, to: 'exchange_products#index'
      end

      resource :status, only: [] do
        get :job_queue
      end

      resources :customers, only: [:index, :update]

      resources :enterprise_fees, only: [:destroy]

      post '/product_images/:product_id', to: 'product_images#update_product_image'

      resources :states, only: [:index, :show]

      resources :taxons, except: %i[show new edit]

      get '/reports/:report_type(/:report_subtype)', to: 'reports#show',
                                                     constraints: lambda { |_| OpenFoodNetwork::FeatureToggle.enabled?(:api_reports) }
    end

    namespace :v1 do
      resources :customers, except: [:new, :edit] do
        resources :customer_account_transactions, only: :index,
                                                  controller: "customer_account_transaction"
      end

      # There is no Api::V1::EnterprisesController, so `show` 404s. It's kept
      # only because Api::V1::CustomerSerializer advertises it as the `related`
      # link of the enterprise relationship, and removing the route would make
      # that serializer raise. Either implement the endpoint or drop the link.
      resources :enterprises, only: [:show] do
        resources :customers, only: :index
      end

      resources :customer_account_transaction, only: [:create]
    end
  end
end
