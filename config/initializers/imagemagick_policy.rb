# GHSA-f3w6-w445-fwh9 の応急対策。Rails 8.0.5.2 / 8.1.4.1 以降は同じ制限が組み込まれているため、
# 修正版の Rails に更新したら config/imagemagick とともに削除する。
#
# ImageMagick は検索パス上の policy.xml をすべて適用するので、サーバー側の制限は残る。
policy_directory = Rails.root.join('config/imagemagick').to_s
configured_paths = ENV.fetch('MAGICK_CONFIGURE_PATH', '').split(File::PATH_SEPARATOR) - ['', policy_directory]
ENV['MAGICK_CONFIGURE_PATH'] = [policy_directory, *configured_paths].join(File::PATH_SEPARATOR)
