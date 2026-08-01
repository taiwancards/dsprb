# frozen_string_literal: true

require_relative "lib/dsprb/version"

Gem::Specification.new do |spec|
  spec.name = "dsprb"
  spec.version = DSP::VERSION
  spec.authors = ["Den Patin"]
  spec.email = "hi@dpat.in"

  spec.summary = "Speech signal processing and acoustic feature extraction for numeric signals"
  spec.description = <<~DESCRIPTION.tr("\n", " ").strip
    Acoustic analysis of speech in pure Ruby: WAV decoding, radix-2 FFT and power spectra,
    generalized cosine windows, mel filterbanks and MFCC, the YIN fundamental frequency
    estimator, linear predictive coding by the Levinson-Durbin recursion with formant
    extraction from the all-pole envelope, spectral moments, Butterworth biquads,
    windowed-sinc decimation and short-term energy measures. No dependencies, no native
    extensions, deterministic output.
  DESCRIPTION

  spec.homepage = "https://github.com/taiwancards/dsprb"
  spec.license = "WTFPL"
  spec.required_ruby_version = ">= 3.2"

  spec.files = Dir["lib/**/*.rb"] + Dir["sig/**/*.rbs"] + %w[README.md CHANGELOG.md LICENSE]
  spec.require_paths = ["lib"]

  spec.add_development_dependency "rake", "~> 13.4"
  spec.add_development_dependency "rbs", "~> 4.1"
  spec.add_development_dependency "rspec", "~> 3.13"

  spec.metadata = {
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "rubygems_mfa_required" => "true"
  }
end
