require "sinatra"
require "json"
require "argos"

set :show_exceptions, false
set :raise_errors, false

config = Argos::Config.new
config.api_key = ENV.fetch("ARGOS_API_KEY", "demo-key")
config.base_url = ENV["ARGOS_BASE_URL"] if ENV["ARGOS_BASE_URL"]
config.environment_id = ENV["ARGOS_ENVIRONMENT_ID"] if ENV["ARGOS_ENVIRONMENT_ID"]
client = Argos::Client.new(config)

use Argos::Middleware, client: client, mode: :sync, check_blocklist: false

TODOS = [
  { "id" => 1, "text" => "Learn Ruby",       "completed" => false },
  { "id" => 2, "text" => "Integrate Argos",  "completed" => true  }
]
$next_id = 3

before { content_type :json }

get  "/"          do { ok: true, framework: "sinatra" }.to_json end
get  "/api/todos" do TODOS.to_json end

post "/api/todos" do
  body = JSON.parse(request.body.read) rescue {}
  todo = { "id" => $next_id, "text" => body["text"].to_s, "completed" => false }
  $next_id += 1
  TODOS << todo
  todo.to_json
end
