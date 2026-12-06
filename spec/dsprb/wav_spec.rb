# frozen_string_literal: true

RSpec.describe DSP::Wav do
  let(:samples) { [0.0, 0.5, -0.5, 0.25, -0.25, 0.75] }

  describe ".decode" do
    it "recovers 16 bit samples" do
      decoded = described_class.decode(wav_bytes(samples: samples, bits: 16))

      decoded.samples.each_with_index { |value, index| expect(value).to(be_within(1e-4).of(samples[index])) }
    end

    it "recovers 24 bit samples" do
      decoded = described_class.decode(wav_bytes(samples: samples, bits: 24))

      decoded.samples.each_with_index { |value, index| expect(value).to(be_within(1e-6).of(samples[index])) }
    end

    it "recovers 32 bit samples" do
      decoded = described_class.decode(wav_bytes(samples: samples, bits: 32))

      decoded.samples.each_with_index { |value, index| expect(value).to(be_within(1e-9).of(samples[index])) }
    end

    it "recovers 8 bit samples within their coarse quantization" do
      decoded = described_class.decode(wav_bytes(samples: samples, bits: 8))

      decoded.samples.each_with_index { |value, index| expect(value).to(be_within(0.02).of(samples[index])) }
    end

    it "recovers 32 bit floating point samples" do
      decoded = described_class.decode(wav_bytes(samples: samples, bits: 32, format: DSP::Wav::IEEE_FLOAT))

      decoded.samples.each_with_index { |value, index| expect(value).to(be_within(1e-7).of(samples[index])) }
    end

    it "recovers 64 bit floating point samples" do
      decoded = described_class.decode(wav_bytes(samples: samples, bits: 64, format: DSP::Wav::IEEE_FLOAT))

      expect(decoded.samples).to(eq(samples))
    end

    it "drops a trailing partial 24 bit sample" do
      header = [DSP::Wav::PCM, 1, 16_000, 48_000, 3, 24].pack("vvVVvv")
      truncated = described_class.decode(
        riff(chunk("fmt ", header) + chunk("data", pack_24(quantize(samples, 23)) + "\x01\x02".b))
      )

      expect(truncated.length).to(eq(samples.length))
    end

    it "reads the sample rate" do
      expect(described_class.decode(wav_bytes(samples: samples, sample_rate: 44_100)).sample_rate).to(eq(44_100.0))
    end

    it "averages the channels of a stereo stream" do
      interleaved = [1.0, 0.0, 0.5, -0.5, 0.25, 0.75]
      decoded = described_class.decode(wav_bytes(samples: interleaved, bits: 32, channels: 2))

      expect(decoded.length).to(eq(3))
      expect(decoded.samples.first).to(be_within(1e-6).of(0.5))
      expect(decoded.samples[1]).to(be_within(1e-6).of(0.0))
      expect(decoded.samples[2]).to(be_within(1e-6).of(0.5))
    end

    it "reads the effective format out of an extensible header" do
      guid = [DSP::Wav::PCM].pack("v") + ("\x00" * 14).b
      header = [DSP::Wav::EXTENSIBLE, 1, 16_000, 32_000, 2, 16].pack("vvVVvv") +
        [22, 16, 3].pack("vvV") +
        guid
      body = chunk("fmt ", header) + chunk("data", quantize(samples, 15).pack("s<*"))

      decoded = described_class.decode(riff(body))

      expect(decoded.length).to(eq(samples.length))
      expect(decoded.samples.last).to(be_within(1e-4).of(0.75))
    end

    it "skips chunks it does not recognize" do
      body = chunk("LIST", "info".b) +
        chunk("fmt ", [DSP::Wav::PCM, 1, 16_000, 32_000, 2, 16].pack("vvVVvv")) +
        chunk("data", quantize(samples, 15).pack("s<*"))

      expect(described_class.decode(riff(body)).length).to(eq(samples.length))
    end

    it "tolerates the pad byte after an odd-sized chunk" do
      body = chunk("note", "odd".b) +
        chunk("fmt ", [DSP::Wav::PCM, 1, 16_000, 32_000, 2, 16].pack("vvVVvv")) +
        chunk("data", quantize(samples, 15).pack("s<*"))

      expect(described_class.decode(riff(body)).length).to(eq(samples.length))
    end

    it "rejects a stream without a RIFF header" do
      expect { described_class.decode("not audio at all".b) }.to(raise_error(DSP::FormatError, /RIFF/))
    end

    it "rejects a stream without a format chunk" do
      expect { described_class.decode(riff(chunk("data", "\x00\x00".b))) }
        .to(raise_error(DSP::FormatError, /fmt/))
    end

    it "rejects a stream without a data chunk" do
      body = chunk("fmt ", [DSP::Wav::PCM, 1, 16_000, 32_000, 2, 16].pack("vvVVvv"))

      expect { described_class.decode(riff(body)) }.to(raise_error(DSP::FormatError, /data/))
    end

    it "rejects an unsupported bit depth" do
      body = chunk("fmt ", [DSP::Wav::PCM, 1, 16_000, 32_000, 2, 12].pack("vvVVvv")) + chunk("data", "\x00\x00".b)

      expect { described_class.decode(riff(body)) }.to(raise_error(DSP::FormatError, /unsupported/))
    end
  end

  describe ".read" do
    it "decodes a file from disk" do
      path = File.join(Dir.tmpdir, "dsprb-#{Process.pid}.wav")
      File.binwrite(path, wav_bytes(samples: samples, bits: 16))

      begin
        expect(described_class.read(path).length).to(eq(samples.length))
      ensure
        File.delete(path)
      end
    end
  end
end
