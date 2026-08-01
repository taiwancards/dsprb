# frozen_string_literal: true

module DSP
  module Resolver
    module_function

    def call(value, registry, kind)
      return value if value.respond_to?(:call)

      registry.fetch(value) do
        raise(
          UnknownStrategyError,
          "unknown #{kind} #{value.inspect}: expected one of #{registry.keys.join(", ")} " \
            "or an object responding to #call"
        )
      end
    end
  end
end
