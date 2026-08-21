# frozen_string_literal: true

module DSP
  module Check
    module_function

    def positive!(value, name)
      return value if value.positive?

      raise ArgumentError, "#{name} must be positive, got #{value}"
    end

    def non_negative!(value, name)
      return value unless value.negative?

      raise ArgumentError, "#{name} must be non-negative, got #{value}"
    end

    def at_least!(value, minimum, name)
      return value if value >= minimum

      raise ArgumentError, "#{name} must be at least #{minimum}, got #{value}"
    end

    def power_of_two!(value, name)
      return value if value.positive? && (value & (value - 1)).zero?

      raise ArgumentError, "#{name} must be a positive power of two, got #{value}"
    end

    def below!(value, limit, name, limit_name)
      return value if value < limit

      raise ArgumentError, "#{name} must be below #{limit_name}, got #{value} and #{limit}"
    end

    def present!(collection, name)
      return collection unless collection.empty?

      raise ArgumentError, "#{name} must not be empty"
    end
  end
end
