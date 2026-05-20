require "roda"
require "json"
require "argos"

config = Argos::Config.new
config.api_key = ENV.fetch("ARGOS_API_KEY", "argus_env_f52569707c0778c53a85203022e59a95")
ARGOS = Argos::Client.new(config)

TODOS = [
  { "id" => 1, "text" => "Learn Ruby",       "completed" => false },
  { "id" => 2, "text" => "Integrate Argos",  "completed" => true  }
]
$next_id = 3

class App < Roda
  use Argos::Middleware, client: ARGOS, mode: :sync, check_blocklist: false

  plugin :json
  plugin :json_parser

  route do |r|
    r.root           { { ok: true, framework: "roda" } }
    r.is "api/todos" do
      r.get  { TODOS }
      r.post do
        body = r.params
        todo = { "id" => $next_id, "text" => body["text"].to_s, "completed" => false }
        $next_id += 1
        TODOS << todo
        todo
      end
    end
  end
end
