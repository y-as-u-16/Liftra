# App Store Connect の編集できる版に、TestFlight へ上げ済みのビルドを付ける。
#
#   op run --env-file=.env.fastlane -- bundle exec ruby tools/appstore/select_build.rb 1.1.0 46
#
# 番号がストアと合わないとき・使えないビルドのときは、何も変えずに失敗する。
require_relative 'store_cli'
require_relative 'store_submission'

abort("使い方: #{$PROGRAM_NAME} <バージョン> <ビルド>") unless ARGV.size == 2

StoreCLI.run(StoreSubmission) { |submission| submission.select_build(*ARGV) }
