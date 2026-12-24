class AttachmentDecorator < ApplicationDecorator
  def photo_info = file_info(:file, versions: [ :thumb ])
end
