require_relative 'store_support'

# App Store Connect の版にビルドを付け、審査に提出する。どちらも、番号がストアと一致したときだけ書き込む。
class StoreSubmission
  include StoreSupport

  # ストアの版は 1.0、アプリは 1.0.0 のように桁が違うことがあるため、2 桁も受け付けて数として比べる。
  VERSION_FORMAT = /\A(0|[1-9]\d*)(\.(0|[1-9]\d*)){1,2}\z/
  BUILD_FORMAT = /\A[1-9]\d*\z/

  # 版が提出に入っていて、まだ送られていない状態。提出と、その中の項目も同じ名前の状態を持つ。
  READY_STATE = 'READY_FOR_REVIEW'.freeze
  RETURNED_STATE = 'UNRESOLVED_ISSUES'.freeze
  READY_HINT = '提出に入っている版（READY_FOR_REVIEW）は、説明文・画像・ビルドを変えられません。直すときは App Store Connect の「App Review」で、' \
               '作りかけの提出なら消してから直し、差し戻された提出なら版を外さずに画面で直して再提出してください。'.freeze
  SUBMITTED_STATES = %w[WAITING_FOR_REVIEW IN_REVIEW].freeze

  def initialize(app:, client:, out: $stdout, timeout: 180, interval: 5)
    @app = app
    @client = client
    @out = out
    @timeout = timeout
    @interval = interval
  end

  def select_build(number, build_number)
    version, build = find_targets(number, build_number, EDITABLE_STATES)
    if version.build&.id == build.id
      @out.puts "#{version.version_string} には、ビルド #{build_number} がもう付いています。何も変えていません。"
      return
    end

    @out.puts "#{version.version_string} に付いているビルド 前: #{build_label(version)}"
    attach(version, build)
    @out.puts "#{version.version_string} に付いているビルド 後: #{build_number}"
  end

  def submit(number, build_number)
    version, build = find_targets(number, build_number, [*EDITABLE_STATES, READY_STATE])
    ensure_build_ready!(version, build)
    submission = find_open_submission(version)
    @out.puts "#{version.version_string}（ビルド #{build_number}、公開方法 #{version.release_type}）を審査に提出します。"
    send_to_review(version, build, submission)
    @out.puts "#{version.version_string}（ビルド #{build_number}）を審査に提出しました。"
  end

  private

  def find_targets(number, build_number, states)
    refuse("バージョンの番号の形が違います: #{number.inspect}（例 1.1.0）") unless VERSION_FORMAT.match?(number.to_s)
    refuse("ビルドの番号の形が違います: #{build_number.inspect}（例 46）") unless BUILD_FORMAT.match?(build_number.to_s)

    [find_version(number, states), find_build(number, build_number)]
  end

  def find_version(number, states)
    existing = versions
    refuse('App Store Connect にバージョンがありません') if existing.empty?

    found = existing.find { |version| same_number?(version.version_string, number) && states.include?(version.app_version_state) }
    return found if found

    list = existing.map { |version| "#{version.version_string}（#{version.app_version_state}）" }.join(', ')
    hint = existing.any? { |version| version.app_version_state == READY_STATE } ? "。#{READY_HINT.chomp('。')}" : ''
    refuse("#{number} は、今は変えられる版ではありません。今ある版: #{list}#{hint}")
  end

  def find_build(number, build_number)
    found = @client.get_builds(filter: { app: @app.id, version: build_number }, includes: 'preReleaseVersion')
                   .all_pages.flat_map(&:to_models)
                   .select { |build| build.pre_release_version&.platform == PLATFORM }
    refuse("ビルド #{build_number} が見つかりません") if found.empty?

    build = found.find { |candidate| same_number?(candidate.pre_release_version.version, number) }
    unless build
      owners = found.map { |candidate| candidate.pre_release_version.version }.join(', ')
      refuse("ビルド #{build_number} は #{owners} のビルドです。#{number} には使えません")
    end
    refuse("ビルド #{build_number} は使えません（状態: #{build.processing_state}）") unless build.processing_state == 'VALID'
    refuse("ビルド #{build_number} は期限切れか、期限を確かめられません") unless build.expired == false
    build
  end

  def ensure_build_ready!(version, build)
    unless version.build&.id == build.id
      refuse("#{version.version_string} に付いているビルドは #{build_label(version)} で、#{build.version} ではありません")
    end
    return unless build.uses_non_exempt_encryption.nil?

    refuse("ビルド #{build.version} の暗号化の質問に答えていません。TestFlight の画面で答えてください")
  end

  # 二重に提出しないよう、残っている提出があればそれを使う。空の下書きは、API から消せないことがある。
  def find_open_submission(version)
    open = @app.get_review_submissions(filter: { platform: PLATFORM }).reject { |submission| submission.state == 'COMPLETE' }
    unless open.empty? || (open.one? && [READY_STATE, RETURNED_STATE].include?(open.first.state))
      refuse("まだ終わっていない提出があります（#{open.map(&:state).join(', ')}）。App Store Connect の「App Review」で確かめてください")
    end

    submission = open.first
    items = submission ? items_in(submission) : []
    ensure_only_this_version!(submission, items, version)
    submission
  end

  def ensure_only_this_version!(submission, items, version)
    unless items.empty? || only_this_version?(items, version)
      refuse('残っている提出に、この版のほかのものか、送れない状態の項目が入っています。App Store Connect の「App Review」で中身を確かめて提出してください')
    end
    return unless items.empty?

    refuse("差し戻された提出に #{version.version_string} が入っていません。App Store Connect の「App Review」で確かめてください") if submission&.state == RETURNED_STATE
    return unless version.app_version_state == READY_STATE

    refuse("#{version.version_string} は READY_FOR_REVIEW ですが、入っている提出が見つかりません")
  end

  def only_this_version?(items, version)
    items.map { |item| item.app_store_version&.id } == [version.id] && %w[READY_FOR_REVIEW REJECTED].include?(items.first.state)
  end

  def items_in(submission)
    @client.get_review_submission_items(review_submission_id: submission.id, includes: 'appStoreVersion')
           .all_pages.flat_map(&:to_models).reject { |item| item.state == 'REMOVED' }
  end

  # 失敗に見えても付いていることがあるため、通信のエラーもまとめて、次にすることを伝える。
  def attach(version, build)
    version.select_build(build_id: build.id)
    wait_for('ビルドの差し替えの反映') { build_problems(reload(version), build) }
  rescue StandardError => e
    raise Failed, "#{e.message}\nビルドが替わっていることがあります。「確認だけ」で、付いているビルドを確かめてください。"
  end

  def send_to_review(version, build, submission)
    submission ||= @app.create_review_submission(platform: PLATFORM)
    put_in(submission, version)
    wait_for('提出の準備') { preparation_problems(version, build, submission) }
    submission.submit_for_review
    wait_for('提出の反映') { submitted_problems(submission) }
  rescue StandardError => e
    raise Failed, "#{e.message}\n作りかけの提出が残っているか、提出できていることがあります。「確認だけ」で版の状態を確かめ、" \
                  '審査待ちか審査中になっていなければ、同じ番号でもう一度動かすと続きから提出します。' \
                  "同じエラーが続くときは、中身を直してください。#{READY_HINT}"
  end

  def put_in(submission, version)
    items = items_in(submission)
    return submission.add_app_store_version_to_review_items(app_store_version_id: version.id) if items.empty?

    items.select { |item| item.state == 'REJECTED' }.each { |item| resolve(item) }
  end

  # 差し戻された項目を「解決済み」にして同じ提出を送り直す手順は、Apple の文書に無い。
  # 成功の報告: https://github.com/rorkai/App-Store-Connect-CLI/pull/4041
  def resolve(item)
    body = { data: { type: 'reviewSubmissionItems', id: item.id, attributes: { resolved: true } } }
    @client.client.tunes_request_client.patch("v1/reviewSubmissionItems/#{item.id}", body)
  end

  def preparation_problems(version, build, submission)
    latest = reload(version)
    items = items_in(submission)
    problems = build_problems(latest, build)
    problems << '提出の中身がこの版だけではない' unless only_this_version?(items, version)
    problems << "提出の中の項目が #{items.map(&:state).join(', ')}" unless items.all? { |item| item.state == READY_STATE }
    # 差し戻しのあとに版の状態がどう変わるかは分かっていないため、新しい提出のときだけ待つ。
    unless submission.state == RETURNED_STATE || latest.app_version_state == READY_STATE
      problems << "版の状態が #{latest.app_version_state}"
    end
    problems
  end

  def submitted_problems(submission)
    latest = @app.get_review_submissions(filter: { platform: PLATFORM }).find { |candidate| candidate.id == submission.id }
    SUBMITTED_STATES.include?(latest&.state) ? [] : ["提出の状態が #{latest&.state || '不明'}"]
  end

  def build_problems(version, build)
    version.build&.id == build.id ? [] : ["付いているビルドが #{build_label(version)}"]
  end

  def reload(version)
    versions.find { |candidate| candidate.id == version.id } || raise(Failed, "#{version.version_string} が見つかりません。")
  end

  def build_label(version)
    version.build&.version || 'なし'
  end

  def same_number?(left, right)
    Gem::Version.new(left) == Gem::Version.new(right)
  end

  def refuse(reason)
    raise Failed, "#{reason}。何も変えていません。"
  end
end
