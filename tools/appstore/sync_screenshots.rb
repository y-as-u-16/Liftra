# App Store Connect の iPhone の掲載画像を、fastlane/screenshots/ の内容に置き換える。
#
# fastlane の deliver は使わない。overwrite_screenshots がアップロード直後に
# 「反映されていない」と誤判定してリトライし、毎回二重に登録してしまうため。
require_relative 'store_cli'

StoreCLI.run(&:replace_screenshots)
