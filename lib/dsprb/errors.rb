# frozen_string_literal: true

module DSP
  Error = Class.new(StandardError)

  FormatError = Class.new(Error)

  UnknownStrategyError = Class.new(Error)
end
