lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)

Gem::Specification.new do |spec|
  spec.name          = "argos_sdk"
  spec.version       = "1.0.0"
  spec.authors       = ["Argos Security"]
  spec.email         = ["team@tachyonix.net"]

  spec.summary       = "Argos Security SDK for Ruby."
  spec.description   = "A production-grade Ruby SDK for real-time threat detection and fraud prevention via Argos API."
  spec.homepage      = "https://docs.argos.dev"
  spec.license       = "MIT"

  spec.files         = Dir["lib/**/*", "LICENSE", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rack", ">= 2.0"
  spec.add_dependency "net-http"
  spec.add_dependency "json"
end
