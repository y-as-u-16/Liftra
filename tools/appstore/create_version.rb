# App Store Connect に、編集できる新しいバージョンを作る。
#
#   op run --env-file=.env.fastlane -- bundle exec ruby tools/appstore/create_version.rb 1.1.0
#
# 公開が終わっていない版があるとき・番号がおかしいときは、何も変えずに失敗する。
require_relative 'store_cli'

abort("使い方: #{$PROGRAM_NAME} <番号>") unless ARGV.size == 1

StoreCLI.run { |listing| listing.create_version(ARGV.first) }
