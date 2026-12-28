require 'rails_helper'

RSpec.describe "ImageMagick policy" do
  def convert(*args)
    MiniMagick::Tool::Convert.new { |command| command.merge!(args) }
  end

  around do |example|
    Dir.mktmpdir do |dir|
      @dir = dir
      example.run
    end
  end

  let(:png_path) { File.join(@dir, 'source.png') }

  before { convert('-size', '200x200', 'xc:red', png_path) }

  it "rejects MSL scripts that write files" do
    written = File.join(@dir, 'written.png')
    script = File.join(@dir, 'script.msl')
    File.write(script, <<~MSL)
      <?xml version="1.0" encoding="UTF-8"?>
      <image><read filename="#{png_path}"/><write filename="#{written}"/></image>
    MSL

    expect { convert("msl:#{script}", File.join(@dir, 'out.png')) }.to raise_error(MiniMagick::Error, /security policy/)
    expect(File.exist?(written)).to eq(false)
  end

  it "still generates thumbnails from PNG files" do
    blob = File.open(png_path) do |file|
      ActiveStorage::Blob.create_and_upload!(io: file, filename: 'test.png', content_type: 'image/png')
    end

    thumbnail = MiniMagick::Image.read(blob.variant(resize_to_limit: [100, 100]).processed.download)
    expect(thumbnail.dimensions).to eq([100, 100])
  end
end
