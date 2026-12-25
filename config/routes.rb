Rails.application.routes.draw do
  get "up" => "health#show", as: :rails_health_check
  get "robots.txt" => "seo#robots", format: false
  # A link only bots follow (hidden, and disallowed in robots.txt): see BotGuard.
  get "data/all-sites" => "pages#trap", format: false
  get "sitemap.xml" => "seo#index", as: :sitemap, format: false
  get "sitemaps/pages.xml" => "seo#pages", as: :sitemap_pages, format: false
  get "sitemaps/articles.xml" => "seo#articles", as: :sitemap_articles, format: false
  # Google sends people back to this one address (register it in the Google Cloud console).
  get "auth/google/callback" => "logins#google_callback", as: :google_callback
  get "covers/:file.jpg" => "covers#show", as: :cover, constraints: { file: /[a-z0-9-]+/ }, format: false
  get "sitemaps/sites-:n.xml" => "seo#sites", as: :sitemap_sites, format: false, constraints: { n: /\d+/ }
  # Stripe reports payments here (Billing.connect! registers the address).
  post "stripe/webhook" => "stripe_webhooks#create", as: :stripe_webhook, format: false
  post "crypto/webhook" => "crypto_webhooks#create", as: :crypto_webhook, format: false
  # Outside assistants (Grok) connect here over MCP; they read, and suggest changes for the owner
  # to agree to in the console (AgentTools, AgentChange).
  post "mcp" => "mcp#create", as: :mcp, format: false
  match "mcp" => "mcp#unsupported", via: %i[get delete], format: false
  get ".well-known/oauth-protected-resource/mcp" => "agent_oauth#resource", as: :agent_resource, format: false
  get ".well-known/oauth-protected-resource" => "agent_oauth#resource", format: false
  get ".well-known/oauth-authorization-server" => "agent_oauth#server", format: false
  post "oauth/register" => "agent_oauth#register", as: :agent_register, format: false
  post "oauth/token" => "agent_oauth#token", as: :agent_token, format: false
  get "badge/:id" => "badges#show", as: :badge, constraints: { id: %r{[^/]+} }, format: false

  # 管理后台: React + Ant Design console (app/frontend/admin) and its JSON API.
  namespace :admin do
    namespace :api, defaults: { format: :json } do
      resource :session, only: %i[show create destroy]
      get "meta" => "meta#show"
      get "dashboard" => "dashboard#show"
      post "cache/clear" => "dashboard#clear_cache"
      get "analytics" => "analytics#show"
      resources :sites, only: %i[index show create update] do
        post :recrawl, on: :member
        post :batch, on: :collection
      end
      resources :claims, only: %i[index update destroy]
      resources :users, only: %i[index destroy]
      resources :subscribers, only: %i[index destroy] do
        post :send_monthly, on: :collection
        post :send_test, on: :collection
      end
      resources :ads, only: %i[index create update destroy]
      resources :emails, only: :index
      get "reports/:month/cover" => "report_covers#show", constraints: { month: /\d{4}-\d{2}|latest/ }
      post "reports/:month/cover" => "report_covers#create", constraints: { month: /\d{4}-\d{2}|latest/ }
      resources :articles, only: %i[index show create update destroy] do
        post :preview, on: :collection
        get :covers_due, on: :collection
        post :monthly_draft, on: :collection
        get :cover, on: :member, action: :cover_data
        post :cover, on: :member
      end
      get "social" => "social#show"
      post "social/check" => "social#check"
      post "social/post" => "social#create"
      resources :seo_pages, only: %i[index create update destroy]
      post "settings/mail/test" => "settings#mail_test"
      get "settings/mail/domains" => "settings#mail_domains"
      get "updates" => "updates#show"
      post "updates/run" => "updates#create"
      get "billing" => "billing#show"
      post "billing/connect" => "billing#connect"
      post "billing/crypto-check" => "billing#crypto_check"
      post "billing/crypto-orders/:id/settle" => "billing#settle"
      get "agent" => "agent#show"
      get "agent/pending" => "agent#pending"
      get "agent/authorize" => "agent#request_info"
      post "agent/authorize" => "agent#allow"
      post "agent/keys" => "agent#create_key"
      delete "agent/keys/:id" => "agent#revoke"
      post "agent/changes/:id/approve" => "agent#approve"
      post "agent/changes/:id/undo" => "agent#undo"
      post "agent/changes/:id/reject" => "agent#reject"
      get "settings/:group" => "settings#show"
      patch "settings/:group" => "settings#update"
    end
    root "app#show"
    get "oauth/authorize" => "app#authorize", as: :agent_authorize, format: false
    get "*path" => "app#show", format: false
  end

  scope "(:locale)", locale: /en|zh|ko|ja|ru|es/ do
    root "home#index"
    get "boards" => "boards#index", as: :boards
    get "trending" => "boards#trending", as: :trending
    get "yearly" => "boards#yearly", as: :yearly
    get "new" => "boards#newly_listed", as: :newly_listed
    get "top" => "boards#top", as: :top
    get "monetized" => "boards#monetized", as: :monetized
    get "sites/:id/history.csv" => "sites#history", as: :site_history, constraints: { id: %r{[^/]+} }, format: false, defaults: { format: "csv" }
    get "sites/:id/similar" => "sites#similar", as: :similar_site, constraints: { id: %r{[^/]+} }
    get "sites/:id" => "sites#show", as: :site, constraints: { id: %r{[^/]+} }
    post "sites/:id/recheck" => "sites#recheck", as: :recheck_site, constraints: { id: %r{[^/]+} }
    get "sites/:id/claim" => "claims#new", as: :new_claim, constraints: { id: %r{[^/]+} }
    post "sites/:id/claim" => "claims#create", as: :claims, constraints: { id: %r{[^/]+} }
    get "claims/:key" => "claims#show", as: :claim
    post "claims/:key/verify" => "claims#verify", as: :verify_claim
    patch "claims/:key" => "claims#update", as: :update_claim
    post "claims/:key/feedback" => "claims#feedback", as: :claim_feedback
    get "login" => "logins#new", as: :login
    post "login" => "logins#create"
    get "signup" => "registrations#new", as: :signup
    post "signup" => "registrations#create"
    get "password/forgot" => "password_resets#new", as: :new_password_reset
    post "password/forgot" => "password_resets#create"
    get "password/sent" => "password_resets#sent", as: :password_reset_sent
    get "password/reset/:token" => "password_resets#edit", as: :edit_password_reset, constraints: { token: %r{[^/]+} }
    patch "password/reset/:token" => "password_resets#update", constraints: { token: %r{[^/]+} }
    get "login/google" => "logins#google", as: :login_google
    post "logout" => "logins#destroy", as: :logout
    get "account" => "accounts#show", as: :account
    patch "account/password" => "accounts#password", as: :account_password
    post "account/sign-out-everywhere" => "accounts#sign_out_everywhere", as: :account_sign_out_everywhere
    delete "account" => "accounts#destroy"
    get "membership" => "memberships#show", as: :membership
    post "membership/checkout" => "memberships#checkout", as: :membership_checkout
    get "membership/done" => "memberships#done", as: :membership_done
    post "membership/crypto" => "memberships#crypto", as: :membership_crypto
    get "membership/crypto/done" => "memberships#crypto_done", as: :membership_crypto_done
    post "membership/portal" => "memberships#portal", as: :membership_portal
    get "account/alerts" => "watches#index", as: :watches
    post "account/alerts" => "watches#create"
    get "account/alerts/:id" => "watches#show", as: :watch, constraints: { id: /\d+/ }
    delete "account/alerts/:id" => "watches#destroy", constraints: { id: /\d+/ }
    patch "account/alerts" => "watches#update"
    get "alerts/stop/:token" => "alert_stops#show", as: :alert_stop, constraints: { token: %r{[^/]+} }
    post "alerts/stop/:token" => "alert_stops#create", constraints: { token: %r{[^/]+} }
    get "account/compare" => "watches#versus", as: :watch_versus
    get "account/new-paid-sites" => "paid_starts#index", as: :paid_starts
    patch "account/new-paid-sites" => "paid_starts#update"
    get "subscribe" => "subscriptions#new", as: :subscribe
    post "subscribe" => "subscriptions#create"
    get "subscribe/sent" => "subscriptions#sent", as: :subscribe_sent
    get "subscribe/confirm/:token" => "subscriptions#confirm_page", as: :confirm_subscription, constraints: { token: %r{[^/]+} }
    post "subscribe/confirm/:token" => "subscriptions#confirm", constraints: { token: %r{[^/]+} }
    get "subscribe/done" => "subscriptions#done", as: :subscribe_done
    get "unsubscribe/:token" => "subscriptions#unsubscribe_page", as: :unsubscribe, constraints: { token: %r{[^/]+} }
    post "unsubscribe/:token" => "subscriptions#unsubscribe", constraints: { token: %r{[^/]+} }
    get "unsubscribed" => "subscriptions#unsubscribed", as: :unsubscribe_done
    get "search" => "sites#search", as: :search
    get "compare" => "tools#compare", as: :compare
    get "tld-check" => "tools#tld", as: :tld_check
    get "categories" => "categories#index", as: :categories
    get "countries" => "countries#index", as: :countries
    get "countries/:code" => "countries#show", as: :country, constraints: { code: /[a-zA-Z]{2}/ }
    get "following" => "tools#following", as: :following
    get "categories/:id" => "categories#show", as: :category
    get "methodology" => "pages#methodology", as: :methodology
    get "about" => "pages#about", as: :about
    get "privacy" => "pages#privacy", as: :privacy
    get "terms" => "pages#terms", as: :terms
    get "contact" => "pages#contact", as: :contact
    get "faq" => "pages#faq", as: :faq
    get "advertise" => "pages#advertise", as: :advertise
    get "badges" => "pages#badges", as: :badges
    get "articles" => "articles#index", as: :articles
    get "articles/:slug" => "articles#show", as: :article, constraints: { slug: /[a-zA-Z0-9-]+/ }
    get "monthly" => "reports#index", as: :reports
    get "monthly/:month" => "reports#show", as: :report, constraints: { month: /\d{4}-\d{2}/ }
    get "weekly" => "weekly_reports#index", as: :weekly_reports
    get "weekly/:week" => "weekly_reports#show", as: :weekly_report, constraints: { week: /\d{4}-\d{2}-\d{2}/ }

    # Short addresses: /github.com (or /en/github.com) opens that site's report.
    # File names that bots and browsers ask for (favicon.ico, wp-login.php …) are left to the 404.
    get ":domain", format: false,
      constraints: { domain: /[a-zA-Z0-9][a-zA-Z0-9.-]*\.(?!(?:ico|png|jpe?g|gif|svg|webp|txt|xml|json|js|css|map|php|html?|aspx?|env|webmanifest|zip|gz)(?![a-zA-Z]))[a-zA-Z]{2,24}/ },
      to: redirect { |p, _req| "#{"/#{p[:locale]}" if p[:locale]}/sites/#{p[:domain].downcase}" }
  end

  # Server errors (used by the exceptions app in production).
  match "/500", to: "errors#internal", via: :all
  match "/422", to: "errors#internal", via: :all
  # Anything else is a friendly 404, in the visitor's language.
  match "*path", to: "errors#not_found", via: :all, format: false,
    constraints: ->(req) { !req.path.start_with?("/rails/", "/assets/", "/cable") }
end
