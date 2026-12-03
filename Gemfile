source "https://rubygems.org"

gemspec

group :test do
  gem "rspec", "~> 3.12"
  gem "rack-test", "~> 2.1"
  gem "webmock", "~> 3.18"

  # Ruby 3.4 ships `erb` as a bundled (not default) gem; rspec-core requires it.
  gem "erb"

  # Local mock gateway used by examples/middleware_demo.rb.
  gem "webrick"
end
