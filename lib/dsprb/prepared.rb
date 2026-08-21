# frozen_string_literal: true

module DSP
  # Shares one instance per parameter set. What a stage precomputes depends on
  # nothing but its own sizes, so framing a signal need not rebuild it per frame.
  module Prepared
    def self.extended(base)
      base.instance_variable_set(:@prepared, {})
      base.instance_variable_set(:@prepared_mutex, Mutex.new)
    end

    def prepared(key)
      found = @prepared[key]
      return found unless found.nil?

      @prepared_mutex.synchronize { @prepared[key] ||= yield }
    end

    def prepared_count = @prepared.size
  end
end
