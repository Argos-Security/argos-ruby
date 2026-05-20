# Hanami — middleware via app config

Hanami doesn't auto-load — wire Argos in your app config:

## `config/app.rb`

```ruby
require 'hanami'
require 'argos'

module MyApp
  class App < Hanami::App
    config.middleware.use(
      Argos::Middleware,
      client: Argos::Client.new(Argos::Config.new.tap { |c|
        c.api_key = ENV.fetch('ARGOS_API_KEY')
      }),
      mode: :sync
    )
  end
end
```

To smoke-test against a real Hanami 2 app:

```bash
gem install hanami
hanami new my-app
cd my-app && bundle add argos_sdk
# add the middleware config above to config/app.rb
bundle exec hanami server -p 18504
```
