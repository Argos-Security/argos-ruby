# Rails — Railtie auto-wiring

The Argos Ruby SDK ships a **Railtie** that auto-injects the middleware
into Rails. You don't need any code — just configure your API key.

## Steps in a real Rails project

```bash
rails new my-app
cd my-app
echo 'gem "argos_sdk", path: "/path/to/sdk/argos-ruby"' >> Gemfile
bundle
```

## `config/initializers/argos.rb`

```ruby
Rails.application.config.argos.api_key = ENV.fetch('ARGOS_API_KEY')
Rails.application.config.argos.mode    = :sync
```

That's it. The Railtie at `argos-ruby/lib/argos/railtie.rb` registers
`Argos::Middleware` first in the Rails middleware stack on app boot.

## To smoke-test

```bash
rails generate scaffold Todo text:string completed:boolean
rails db:migrate
rails server -p 18503
curl http://localhost:18503/todos.json
```
