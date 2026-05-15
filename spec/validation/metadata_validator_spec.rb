require "spec_helper"
require "argos"

RSpec.describe Argos::Validation::MetadataValidator do
  def valid_meta
    { "externalID" => "user123", "client_ip" => "1.2.3.4" }
  end

  it "passes with a valid externalID" do
    expect { described_class.validate!(valid_meta) }.not_to raise_error
  end

  it "raises ValidationError when externalID is missing" do
    expect { described_class.validate!({}) }.to raise_error(Argos::ValidationError, /externalID/)
  end

  it "raises ValidationError when externalID is empty" do
    expect { described_class.validate!({ "externalID" => "" }) }.to raise_error(Argos::ValidationError, /externalID/)
  end

  it "raises ValidationError when externalID exceeds 512 chars" do
    meta = valid_meta.merge("externalID" => "x" * 513)
    expect { described_class.validate!(meta) }.to raise_error(Argos::ValidationError, /externalID/)
  end

  it "raises ValidationError for invalid env_id (not UUID)" do
    meta = valid_meta.merge("env_id" => "not-a-uuid")
    expect { described_class.validate!(meta) }.to raise_error(Argos::ValidationError, /env_id/)
  end

  it "accepts a valid UUID env_id" do
    meta = valid_meta.merge("env_id" => "550e8400-e29b-41d4-a716-446655440000")
    expect { described_class.validate!(meta) }.not_to raise_error
  end

  it "raises ValidationError for invalid client_ip" do
    meta = valid_meta.merge("client_ip" => "999.999.999.999")
    expect { described_class.validate!(meta) }.to raise_error(Argos::ValidationError, /client_ip/)
  end

  it "accepts a valid IPv6 client_ip" do
    meta = valid_meta.merge("client_ip" => "::1")
    expect { described_class.validate!(meta) }.not_to raise_error
  end

  it "raises ValidationError for invalid RFC3339 timestamp" do
    meta = valid_meta.merge("timestamp" => "2024-13-45 99:99:99")
    expect { described_class.validate!(meta) }.to raise_error(Argos::ValidationError, /timestamp/)
  end

  it "accepts a valid RFC3339 timestamp" do
    meta = valid_meta.merge("timestamp" => "2024-05-15T10:30:00Z")
    expect { described_class.validate!(meta) }.not_to raise_error
  end

  it "raises ValidationError when userAgent exceeds 1024 chars" do
    meta = valid_meta.merge("userAgent" => "x" * 1025)
    expect { described_class.validate!(meta) }.to raise_error(Argos::ValidationError, /userAgent/)
  end

  it "raises ValidationError when sessionID exceeds 256 chars" do
    meta = valid_meta.merge("sessionID" => "x" * 257)
    expect { described_class.validate!(meta) }.to raise_error(Argos::ValidationError, /sessionID/)
  end
end
