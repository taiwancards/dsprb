# frozen_string_literal: true

require "etc"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

require_relative "../lib/dsprb"

module DSPBenchmark
  SEED = 20_261_213

  ROUNDS = Integer(ENV.fetch("ROUNDS", "21"))

  BATCH_SECONDS = 0.05

  WARMUP_SECONDS = 0.5

  FFT_SIZES = [512, 1024, 4096].freeze

  YIN_RATE = 22_050

  YIN_SECONDS = 2.0

  YIN_HOP = 0.008

  YIN_MINIMUM = 70.0

  YIN_MAXIMUM = 500.0

  LIBROSA_FRAME = 1024

  PYTHON = [
    "uv",
    "run",
    "--no-project",
    "--python",
    "3.14",
    "--with",
    "numpy==2.5.5",
    "--with",
    "scipy==1.18.1",
    "--with",
    "python_speech_features==0.6",
    "--with",
    "librosa==1.0.1",
    "python",
    "-I",
    File.join(__dir__, "python_worker.py")
  ].freeze

  RUBY_WORKERS = {"dsprb" => ["--disable-yjit"], "dsprb YJIT" => ["--yjit"]}.freeze

  module_function

  def clock = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC)

  def median(values)
    sorted = values.sort
    middle = sorted.length / 2
    sorted.length.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2.0
  end

  def load_average
    text = File.exist?("/proc/loadavg") ? File.read("/proc/loadavg") : IO.popen(%w[sysctl -n vm.loadavg], &:read)
    Float(text.scan(/\d+\.\d+/).first)
  end

  def pcm(values) = values.map { |value| (value * 32_768.0).round.clamp(-32_768, 32_767) / 32_768.0 }

  def glide(seconds) = 120.0 + (60.0 * seconds / YIN_SECONDS)

  def harmonic_signal(random, rate:, seconds:, ceiling:)
    count = (rate * seconds).round
    phase = 0.0
    Array.new(count) do |index|
      frequency = glide(index.to_f / rate)
      phase += 2.0 * Math::PI * frequency / rate
      harmonics = (ceiling / frequency).floor
      value = (1..harmonics).sum { |order| Math.sin(order * phase) / order }
      (0.3 * value) + (0.003 * random.rand(-1.0..1.0))
    end
  end

  def loudest_frame(samples, length)
    hop = length / 5
    starts = (0..(samples.length - length)).step(hop)
    start = starts.max_by { |position| samples[position, length].sum { |value| value * value } }
    samples[start, length]
  end

  def cases
    random = Random.new(SEED)
    list = FFT_SIZES.map do |size|
      {
        "name" => "fft",
        "label" => "real FFT, n = #{size}",
        "size" => size,
        "samples" => Array.new(size) { random.rand(-1.0..1.0) },
        "tools" => ["dsprb", "dsprb YJIT", "numpy", "scipy"]
      }
    end

    list <<
      {
        "name" => "mfcc",
        "label" => "MFCC, 3 s at 16 kHz",
        "rate" => 16_000,
        "samples" => pcm(harmonic_signal(random, rate: 16_000, seconds: 3.0, ceiling: 7000.0)),
        "tools" => ["dsprb", "dsprb YJIT", "python_speech_features", "librosa"]
      }
    list <<
      {
        "name" => "decimate",
        "label" => "decimation by 4, 3 s at 22050 Hz",
        "rate" => 22_050,
        "factor" => 4,
        "samples" => pcm(harmonic_signal(random, rate: 22_050, seconds: 3.0, ceiling: 10_000.0)),
        "tools" => ["dsprb", "dsprb YJIT", "scipy"]
      }
    recording = DSP.read(File.join(__dir__, "..", "spec", "fixtures", "speech", "cns_female_a.wav"))
    list <<
      {
        "name" => "formants",
        "label" => "LPC formants, 25 ms at 22050 Hz",
        "rate" => recording.sample_rate,
        "samples" => loudest_frame(recording.samples, recording.seconds_to_samples(0.025)),
        "tools" => ["dsprb", "dsprb YJIT", "scipy", "librosa"]
      }
    list <<
      {
        "name" => "yin",
        "label" => "YIN, 2 s at 22050 Hz",
        "rate" => YIN_RATE,
        "samples" => pcm(harmonic_signal(random, rate: YIN_RATE, seconds: YIN_SECONDS, ceiling: 4000.0)),
        "hop" => (YIN_RATE * YIN_HOP).round,
        "minimum" => YIN_MINIMUM,
        "maximum" => YIN_MAXIMUM,
        "frame" => LIBROSA_FRAME,
        "tools" => ["dsprb", "dsprb YJIT", "librosa"]
      }
    list
  end

  class Task
    def initialize(example)
      @example = example
      @waveform = example["rate"] && DSP::Waveform.new(samples: example["samples"], sample_rate: example["rate"])
      @fourier = example["size"] && DSP::Fourier::Real.new(example["size"])
    end

    def call
      case @example["name"]
      when "fft"
        @fourier.call(@example["samples"])
      when "mfcc"
        DSP.mfcc(@waveform)
      when "decimate"
        DSP.decimate(@waveform, @example["factor"]).samples
      when "formants"
        DSP.formants(@waveform)
      when "yin"
        pitch
      end
    end

    private

    def pitch
      track = DSP.pitch(@waveform, minimum_frequency: @example["minimum"], maximum_frequency: @example["maximum"])
      reduced = @waveform.sample_rate / DSP::Decimator.factor_for(@waveform.sample_rate, DSP::Yin::DEFAULT_WORKING_RATE)
      window = (reduced / @example["minimum"]).ceil * 2
      centers = track.times.zip(track.f0).map do |time, frequency|
        lag = frequency.positive? ? reduced / frequency : 0.0
        time + ((window + lag) / reduced / 2.0)
      end

      {"f0" => track.f0, "centers" => centers}
    end
  end

  def worker(cases_path)
    tasks = JSON.parse(File.read(cases_path)).map { |example| Task.new(example) }
    $stdout.sync = true
    yjit = defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled? ? true : false
    puts(JSON.generate({"ruby" => RUBY_VERSION, "yjit" => yjit, "dsprb" => DSP::VERSION}))
    $stdin.each_line do |line|
      request = JSON.parse(line)
      break if request["quit"]

      task = tasks[request["case"]]
      result = nil
      started = clock
      request["iterations"].times { result = task.call }
      reply = {"seconds" => clock - started}
      reply["result"] = result if request["result"]
      puts(JSON.generate(reply))
    end
  end

  class Worker
    attr_reader :versions

    def initialize(command)
      @input, @output, @thread = Open3.popen2(*command)
      @versions = JSON.parse(@output.gets)
    end

    def call(index, iterations, tool:, result: false)
      @input.puts(JSON.generate({"case" => index, "tool" => tool, "iterations" => iterations, "result" => result}))
      JSON.parse(@output.gets)
    end

    def close
      @input.puts(JSON.generate({"quit" => true}))
      @input.close
      @thread.value
    end
  end

  def run
    examples = cases
    Dir.mktmpdir do |directory|
      cases_path = File.join(directory, "cases.json")
      File.write(cases_path, JSON.generate(examples))
      workers = RUBY_WORKERS.to_h do |name, flags|
        [name, Worker.new([RbConfig.ruby, *flags, __FILE__, "--worker", cases_path])]
      end

      python = Worker.new([*PYTHON, cases_path])
      begin
        measure(examples, workers, python)
      ensure
        workers.each_value(&:close)
        python.close
      end
    end
  end

  def measure(examples, workers, python)
    invoke = lambda do |tool, index, iterations, result = false|
      (workers[tool] || python).call(index, iterations, tool: tool, result: result)
    end

    results = {}
    iterations = {}
    examples.each_with_index do |example, index|
      example["tools"].each do |tool|
        results[[tool, index]] = invoke.call(tool, index, 1, true)["result"]
        spent = 0.0
        calls = 0
        while spent < WARMUP_SECONDS
          spent += invoke.call(tool, index, 1)["seconds"]
          calls += 1
        end

        iterations[[tool, index]] = [(BATCH_SECONDS / (spent / calls)).ceil, 1].max
      end
    end

    timings = Hash.new { |hash, key| hash[key] = [] }
    loads = [load_average]
    ROUNDS.times do |round|
      examples.each_with_index do |example, index|
        example["tools"].rotate(round % example["tools"].length).each do |tool|
          count = iterations[[tool, index]]
          timings[[tool, index]] << (invoke.call(tool, index, count)["seconds"] / count)
        end
      end

      loads << load_average
    end

    report(examples, results, timings, loads, workers, python.versions)
  end

  def spectrum_error(ours, theirs)
    scale = theirs[0].zip(theirs[1]).map { |real, imaginary| Math.hypot(real, imaginary) }.max
    errors = ours[0].each_index.map do |bin|
      Math.hypot(ours[0][bin] - theirs[0][bin], ours[1][bin] - theirs[1][bin])
    end

    errors.max / scale
  end

  def largest_difference(ours, theirs) = ours.flatten.zip(theirs.flatten).map { |left, right| (left - right).abs }.max

  def cents(estimate, truth) = 1200.0 * Math.log2(estimate / truth)

  def pitch_summary(track)
    voiced = track["f0"].zip(track["centers"]).select { |frequency, _| frequency.positive? }
    errors = voiced.map { |frequency, center| cents(frequency, glide(center)).abs }
    format("%.2f cents median error, %d of %d frames voiced", median(errors), voiced.length, track["f0"].length)
  end

  def agreement(example, tool, ours, theirs)
    case example["name"]
    when "fft"
      format("max error %.1e of max |X|", spectrum_error(ours, theirs))
    when "mfcc"
      return "other filterbank and log scale" if tool == "librosa"

      format("max difference %.1e, %d frames", largest_difference(ours, theirs.first(ours.length)), ours.length)
    when "decimate"
      format("max difference %.1e", largest_difference(ours, theirs))
    when "formants"
      shared = [ours.length, theirs.length].min
      differences = (0...shared).map { |index| format("%.1e", (ours[index] - theirs[index]).abs) }
      "|ΔF1…F#{shared}| = #{differences.join(", ")} Hz"
    when "yin"
      pitch_summary(theirs)
    end
  end

  def format_time(seconds)
    if seconds >= 1e-3
      format("%.2f ms", seconds * 1e3)
    else
      format("%.1f µs", seconds * 1e6)
    end
  end

  def describe(tool, example, results, index)
    return agreement(example, tool, results[["dsprb", index]], results[[tool, index]]) unless tool.start_with?("dsprb")
    return pitch_summary(results[[tool, index]]) if example["name"] == "yin"
    return "formants #{results[[tool, index]].map(&:round).join(" / ")} Hz" if example["name"] == "formants"

    "reference"
  end

  def report(examples, results, timings, loads, workers, versions)
    workers.each do |name, worker|
      found = worker.versions
      puts("#{name}: Ruby #{found["ruby"]}, YJIT #{found["yjit"] ? "on" : "off"}, dsprb #{found["dsprb"]}")
    end

    puts("Python #{versions["python"]}, #{versions["packages"].map { |name, value| "#{name} #{value}" }.join(", ")}")
    puts(
      "#{Etc.nprocessors} logical CPUs, #{ROUNDS} interleaved rounds, batches of at least #{(BATCH_SECONDS * 1e3).round} ms"
    )
    puts(format("1-minute load average: min %.2f, median %.2f, max %.2f", loads.min, median(loads), loads.max))
    puts
    puts("| Operation | Implementation | Median | dsprb YJIT / this | Agreement |")
    puts("| --- | --- | --- | --- | --- |")
    examples.each_with_index do |example, index|
      reference = median(timings[["dsprb YJIT", index]])
      example["tools"].each do |tool|
        time = median(timings[[tool, index]])
        cells = [
          example["label"],
          tool,
          format_time(time),
          format("%.1f×", reference / time),
          describe(tool, example, results, index)
        ]
        puts("| #{cells.join(" | ")} |")
      end
    end
  end
end

if ARGV.first == "--worker"
  DSPBenchmark.worker(ARGV.fetch(1))
else
  DSPBenchmark.run
end
