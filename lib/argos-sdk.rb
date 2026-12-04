# Bundler loads the gem by its package name. The library entry point is
# still `argos`, so this shim keeps `gem "argos-sdk"` working without an
# explicit `require:` option.
require_relative "argos"
