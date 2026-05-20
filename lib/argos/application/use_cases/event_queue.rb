module Argos
  module Application
    module UseCases
      # In-memory event queue + background worker. Owns the queue
      # lifecycle and delegates the actual HTTP work to IngestEvent /
      # IngestBatch use cases.
      class EventQueue
        def initialize(config:, ingest:, batch:, diagnostics:)
          @config = config
          @ingest = ingest
          @batch  = batch
          @diag   = diagnostics
          @queue  = Thread::Queue.new
          @mutex  = Mutex.new
          @thread = nil
          start_worker
        end

        def enqueue(payload, metadata = {})
          @queue.pop(true) if @queue.length >= @config.queue_size
          @queue.push({ payload: payload, metadata: metadata || {} })
        rescue ThreadError
          # queue was unexpectedly empty during a pop — ignore
        end

        def flush
          events = []
          @mutex.synchronize do
            events << @queue.pop(true) until @queue.empty?
          end
          return [] if events.empty?

          if events.length == 1
            ev = events.first
            begin
              @ingest.execute(ev[:payload], ev[:metadata])
              return [ev]
            rescue => e
              @diag.warn("flush ingest failed: #{e.message}")
              return []
            end
          end
          @batch.execute(events.map { |e| e[:payload] }, events.map { |e| e[:metadata] })
        rescue ThreadError
          []
        end

        private

        def start_worker
          @mutex.synchronize do
            return if @thread && @thread.alive?
            @thread = Thread.new do
              loop do
                sleep @config.flush_interval
                flush
              end
            end
          end
        end
      end
    end
  end
end
