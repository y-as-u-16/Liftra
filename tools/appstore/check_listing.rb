# App Store Connect の掲載内容を調べる。何も変えない。
#
#   （引数なし）   版の状態・付いているビルド・手元との違いを表示する
#   --editable     送れる状態でなければ失敗する
#   --text         掲載文が手元と違えば失敗する
require_relative 'store_cli'

ACTIONS = { nil => :report, '--editable' => :ensure_editable!, '--text' => :verify_text! }.freeze

action = ACTIONS[ARGV.first]
abort("使い方: #{$PROGRAM_NAME} [--editable|--text]") if action.nil? || ARGV.size > 1

StoreCLI.run(&action)
