require "sinatra"
require "json"
require "argos"

set :public_folder, File.dirname(__FILE__) + '/public'

# Argos Configuration
api_key = ENV["ARGOS_API_KEY"] || "argus_env_f52569707c0778c53a85203022e59a95"
argos_config = Argos::Config.new
argos_config.api_key = api_key
argos_config.auto_block_on_block = true

client = Argos::Client.new(argos_config)

# Use Argos Rack Middleware
use Argos::Middleware, client: client, mode: :sync, include_body: true

# In-memory storage
TODOS = [
  { "id" => 1, "text" => "Learn Ruby", "completed" => false },
  { "id" => 2, "text" => "Integrate Argos Security", "completed" => true }
]
$next_id = 3

before do
  content_type :json unless request.path_info == "/" || request.path_info.start_with?("/static")
end

get "/" do
  content_type :html
  send_file File.join(settings.public_folder, 'static', 'index.html')
end

get "/api/todos" do
  TODOS.to_json
end

post "/api/todos" do
  begin
    request.body.rewind if request.body.respond_to?(:rewind)
  rescue Exception => e
  end
  body = JSON.parse(request.body.read)
  
  todo = {
    "id" => $next_id,
    "text" => body["text"],
    "completed" => false
  }
  
  TODOS << todo
  $next_id += 1
  
  todo.to_json
end

patch "/api/todos/:id" do
  begin
    request.body.rewind if request.body.respond_to?(:rewind)
  rescue Exception => e
  end
  body = JSON.parse(request.body.read)
  id = params[:id].to_i
  
  todo = TODOS.find { |t| t["id"] == id }
  halt 404, { error: "not found" }.to_json unless todo
  
  todo["completed"] = body["completed"] if body.key?("completed")
  todo.to_json
end

delete "/api/todos/:id" do
  id = params[:id].to_i
  TODOS.reject! { |t| t["id"] == id }
  { success: true }.to_json
end

# ---------- Argos admin helpers (dev only) ----------

# List all blocked IPs/users: GET /api/argos/blocklist
get "/api/argos/blocklist" do
  client.list_blocklist.to_json
end

# Unblock a specific entry by id: DELETE /api/argos/blocklist/:id
delete "/api/argos/blocklist/:id" do
  client.unblock(params[:id])
  { success: true, unblocked: params[:id] }.to_json
rescue => e
  status 500
  { error: e.message }.to_json
end

# Unblock ALL entries (nuclear option for dev): DELETE /api/argos/blocklist
delete "/api/argos/blocklist" do
  entries = client.list_blocklist
  list = entries.is_a?(Array) ? entries : (entries["data"] || entries["entries"] || entries["blocklist"] || [])
  unblocked = []
  list.each do |entry|
    id = entry["id"] || entry["_id"]
    next unless id
    client.unblock(id) rescue nil
    unblocked << id
  end
  { success: true, unblocked_count: unblocked.size, ids: unblocked }.to_json
end

# Spec validator status: GET /api/argos/spec-status
get "/api/argos/spec-status" do
  sv = client.spec_validator
  {
    loaded: sv.loaded?,
    last_fetch: sv.last_fetch&.utc&.iso8601,
    ttl_seconds: 3600,
    path_count: sv.path_count
  }.to_json
end

# Manual spec validation: POST /api/argos/validate
post "/api/argos/validate" do
  begin
    request.body.rewind if request.body.respond_to?(:rewind)
  rescue Exception
  end
  body = JSON.parse(request.body.read) rescue {}
  result = client.spec_validator.validate(
    method: body["method"] || "GET",
    path:   body["path"]   || "/",
    body:   body["body"]
  )
  (result || { skipped: true, reason: "spec not loaded" }).to_json
end
