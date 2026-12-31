require 'spaceship'
require_relative 'store_listing'

# パイプにつなぐと出力がためられ、止まった理由と順番が入れ替わる。
$stdout.sync = true

module StoreCLI
  APP_IDENTIFIER = 'com.egi-engineer.Liftra'.freeze

  module_function

  def run
    Spaceship::ConnectAPI.token = Spaceship::ConnectAPI::Token.create(
      key_id: ENV.fetch('APP_STORE_CONNECT_KEY_ID'),
      issuer_id: ENV.fetch('APP_STORE_CONNECT_ISSUER_ID'),
      key: ENV.fetch('APP_STORE_CONNECT_API_KEY')
    )
    app = Spaceship::ConnectAPI::App.find(APP_IDENTIFIER) || abort("アプリが見つかりません: #{APP_IDENTIFIER}")
    yield StoreListing.new(app: app, client: Spaceship::ConnectAPI)
  rescue StoreListing::Failed => e
    abort(e.message)
  end
end
