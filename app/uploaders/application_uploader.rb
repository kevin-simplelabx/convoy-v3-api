# Base uploader: private storage under <model>/<mount>/<id> (local disk, or S3 in production: see the CarrierWave
# initializer), served only through authorised API endpoints (never a public URL).
class ApplicationUploader < CarrierWave::Uploader::Base
  def store_dir
    "#{model.class.name.underscore}/#{mounted_as}/#{model.id}"
  end

  def size_range
    1.byte..10.megabytes
  end

  # The file on local disk, to read or to mount on another record: the file itself (disk storage, or a new upload
  # still in the cache), else a download of the S3 object into a temp file that keeps the original name and extension.
  def local_file
    return File.open(file.path) if file.is_a?(CarrierWave::SanitizedFile)

    name = file.filename
    tmp = Tempfile.new([ File.basename(name, ".*"), File.extname(name) ], binmode: true)
    tmp.write(file.read)
    tmp.rewind
    ActionDispatch::Http::UploadedFile.new(tempfile: tmp, filename: name, type: content_type)
  end
end
