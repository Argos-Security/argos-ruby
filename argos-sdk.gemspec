lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)

Gem::Specification.new do |spec|
  spec.name          = "argos-sdk"
  spec.version       = "1.0.0"
  spec.authors       = ["Mohamed Abdullah Salahi"]
  spec.email         = ["salahi@argossecops.com"]

  spec.summary       = "Argos Security SDK for Ruby."
  spec.description   = "A production-grade Ruby SDK for real-time threat detection and fraud prevention through the Argos API."
  spec.homepage      = "https://www.argossecops.com/docs"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.metadata = {
    "homepage_uri"    => "https://www.argossecops.com/docs",
    "source_code_uri" => "https://github.com/Argos-Security/argos-ruby",
    "changelog_uri"   => "https://github.com/Argos-Security/argos-ruby/blob/main/CHANGELOG.md",
    "rubygems_mfa_required" => "true",
  }

  spec.files         = Dir["lib/**/*", "docs/**/*", "LICENSE", "README.md", "CHANGELOG.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rack", ">= 2.0", "< 4"
  spec.add_dependency "net-http", ">= 0.2"
  spec.add_dependency "json", ">= 2.0"
end
