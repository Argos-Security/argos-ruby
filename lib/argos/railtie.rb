module Argos
  class Railtie < ::Rails::Railtie
    config.argos = ActiveSupport::OrderedOptions.new

    initializer "argos.middleware" do |app|
      # Only add middleware if config is present
      if config.argos.api_key
        argos_config = Argos::Config.new
        argos_config.api_key = config.argos.api_key
        
        # Override defaults with Rails config if present
        argos_config.base_url = config.argos.base_url if config.argos.key?(:base_url)
        argos_config.environment_id = config.argos.environment_id if config.argos.key?(:environment_id)
        argos_config.timeout = config.argos.timeout if config.argos.key?(:timeout)
        argos_config.max_retries = config.argos.max_retries if config.argos.key?(:max_retries)
        argos_config.auto_block_on_block = config.argos.auto_block_on_block if config.argos.key?(:auto_block_on_block)
        argos_config.blocklist_cache_ttl = config.argos.blocklist_cache_ttl if config.argos.key?(:blocklist_cache_ttl)

        client = Argos::Client.new(argos_config)
        
        mode = config.argos.mode || :async
        
        # Insert Argos middleware high in the stack, typically after ActionDispatch::RequestId
        app.middleware.insert_after ActionDispatch::RequestId, Argos::Middleware, client: client, mode: mode
      end
    end
  end
end
