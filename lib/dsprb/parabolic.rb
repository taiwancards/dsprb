# frozen_string_literal: true

module DSP
  module Parabolic
    FLAT_TOLERANCE = 1e-12

    module_function

    # Offset in samples of the vertex of the parabola through three equally
    # spaced points, used to refine a discrete extremum to sub-sample accuracy.
    def vertex_offset(previous, current, following)
      curvature = (2.0 * current) - previous - following
      return 0.0 if curvature.abs < FLAT_TOLERANCE

      0.5 * (following - previous) / curvature
    end
  end
end
