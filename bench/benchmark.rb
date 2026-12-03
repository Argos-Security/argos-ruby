# Micro-benchmarks behind the performance claims in the README.
#
#   bundle exec ruby -Ilib bench/benchmark.rb
#
# In-process only; no network. See docs/benchmarks.md for the recorded run.

require "argos"

ITERATIONS = 100_000

def measure(label, iterations = ITERATIONS)
  # Warm-up
  2_000.times { yield }
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  iterations.times { yield }
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  ns = elapsed * 1_000_000_000 / iterations
  puts format("%-34s %10.1f ns/op  (%6.1f M ops/s)", label, ns, 1_000 / ns)
end

puts "Argos Ruby SDK — in-process micro-benchmarks"
puts "ruby #{RUBY_VERSION}\n\n"

cache = Argos::Domain::Caching::BlocklistCache.new(ttl: 60)
cache.set("ip:203.0.113.7", true, "bench")
measure("blocklist cache hit") { cache.get("ip:203.0.113.7") }

builder = Argos::Utils::PayloadBuilder.new
measure("payload builder (middleware)") do
  builder.build_packet(
    method: "POST", path: "/api/todos", query: { "page" => "1" },
    user_id: "user-1", client_ip: "203.0.113.7", user_agent: "bench/1.0",
    source: "bench", environment_id: "00000000-0000-0000-0000-000000000000",
    body: '{"text":"buy milk"}', headers: { "Content-Type" => "application/json" },
  )
end

flat = { "event_type" => "login", "user_id" => "user-1", "ip" => "203.0.113.7" }
meta = {}
measure("normalize_payload (flat→v2)") do
  Argos::Domain::Events::EventNormalizer.normalize_payload(flat, meta)
end

retry_calc = Argos::Domain::Resilience::RetryCalculator.new
measure("retry delay calculation") { retry_calc.calculate_delay(3) }
