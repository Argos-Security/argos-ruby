module Argos
  module Core
    class EventQueue
      def initialize(client, max_size: 1000, flush_interval: 5.0)
        @client = client
        @max_size = max_size
        @flush_interval = flush_interval
        @queue = Queue.new
        @mutex = Mutex.new
        @thread = nil
        start_worker
      end

      def enqueue(payload, metadata = {})
        @queue.pop if @queue.length >= @max_size
        @queue.push({ payload: payload, metadata: metadata })
      end

      def flush
        events = []
        @mutex.synchronize do
          events << @queue.pop(true) until @queue.empty?
        end
        return if events.empty?

        if events.length == 1
          ev = events.first
          @client.ingest(ev[:payload], ev[:metadata]) rescue nil
        else
          payloads = events.map { |e| e[:payload] }
          metadatas = events.map { |e| e[:metadata] }
          @client.ingest_batch(payloads, metadatas) rescue nil
        end
      end

      private

      def start_worker
        @mutex.synchronize do
          return if @thread && @thread.alive?
          @thread = Thread.new do
            loop do
              sleep @flush_interval
              flush
            end
          end
        end
      end
    end
  end
end
