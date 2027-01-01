# App Store Connect の版を審査に提出する。審査に通ると自動で公開される。
#
# 動かす前に、毎回オーナーの OK をもらう（#169）。
#
#   op run --env-file=.env.fastlane -- bundle exec ruby tools/appstore/submit_for_review.rb 1.1.0 46
#
# 版と付いているビルドが、渡した番号と両方一致したときだけ提出する。
require_relative 'store_cli'
require_relative 'store_submission'

abort("使い方: #{$PROGRAM_NAME} <バージョン> <ビルド>") unless ARGV.size == 2

StoreCLI.run(StoreSubmission) { |submission| submission.submit(*ARGV) }
