# App Store Connect の掲載画像を手元の内容に置き換え、掲載文と画像が手元と同じかを確かめる。新しいバージョンも作る。
class StoreListing
  class Failed < StandardError; end

  LOCALES = %w[ja en-US].freeze
  DISPLAY_TYPE = 'APP_IPHONE_67'.freeze

  # 撮影が途中で失敗すると一部だけ残るため、名前まで一致するかで確かめる。compose-screenshots.swift と揃える。
  EXPECTED_FILES = %w[01-musclemap 02-split 03-workout 04-history 05-analytics 06-siri].map { |n| "#{n}.png" }.freeze
  IMAGE_SIZE = [1320, 2868].freeze
  PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b.freeze
  PNG_COLOR_TYPES_WITH_ALPHA = [4, 6].freeze

  # spaceship の「編集できるバージョン」には審査待ち（WAITING_FOR_REVIEW）も入るため、自分で絞る。
  EDITABLE_STATES = %w[
    PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY
  ].freeze

  # 新しい版を作ってよいのは、既存の版がすべてこの状態のときだけ。知らない状態が増えても止まる側に倒す。
  FINISHED_STATES = %w[READY_FOR_DISTRIBUTION REPLACED_WITH_NEW_VERSION].freeze
  VERSION_FORMAT = /\A(0|[1-9]\d*)(\.(0|[1-9]\d*)){2}\z/
  # 審査後に自動で公開する。Deliverfile の automatic_release と揃える。
  RELEASE_TYPE = 'AFTER_APPROVAL'.freeze

  # fastlane/metadata/<言語>/ のファイル名と、spaceship の属性名の対応。
  VERSION_TEXTS = {
    'description' => :description, 'keywords' => :keywords, 'release_notes' => :whats_new,
    'promotional_text' => :promotional_text, 'support_url' => :support_url, 'marketing_url' => :marketing_url
  }.freeze
  INFO_TEXTS = { 'name' => :name, 'subtitle' => :subtitle, 'privacy_url' => :privacy_policy_url }.freeze

  def initialize(app:, client:, fastlane_dir: File.expand_path('../../fastlane', __dir__),
                 project_file: File.expand_path('../../Liftra.xcodeproj/project.pbxproj', __dir__),
                 out: $stdout, timeout: 120, interval: 5)
    @app = app
    @client = client
    @fastlane_dir = fastlane_dir
    @project_file = project_file
    @out = out
    @timeout = timeout
    @interval = interval
  end

  # 何も変えない。審査中や公開後でも動く。
  def report
    version = current_version
    editable = EDITABLE_STATES.include?(version.app_version_state)
    @out.puts "バージョン: #{version.version_string}（#{version.app_version_state}。#{editable ? '送れる' : '今は送れない'}）"
    print_result('手元の画像', local_image_problems)
    print_result('登録済みの画像', screenshot_differences)
    print_result('登録済みの掲載文', text_differences)
  end

  def ensure_editable!
    version = current_version
    return version if EDITABLE_STATES.include?(version.app_version_state)

    raise Failed, "#{version.version_string} は今は変えられません（状態: #{version.app_version_state}）。"
  end

  # 消してから足りないと分かると、画像が 0 枚のまま残る。先にすべて調べる。
  def replace_screenshots
    problems = local_image_problems
    raise Failed, "#{problems.join("\n")}\n登録済みの画像は変えていません。" unless problems.empty?

    version = ensure_editable!
    localizations(version)
    @out.puts "バージョン: #{version.version_string}"
    delete_all
    wait_for('削除の反映') { registered.reject { |_, shots| shots.empty? }.map { |locale, shots| "#{locale} に残り #{shots.size} 枚" } }
    upload_all
    wait_for('登録の反映') { screenshot_differences }
    @out.puts "画像は手元と同じです（#{EXPECTED_FILES.size} 枚ずつ、並び順も同じ）。"
  end

  # spaceship の ensure_version! は使わない。審査待ちなどの版があると、作らずにその版の番号を書き換えるため。
  def create_version(number)
    ensure_creatable!(number)
    warn_project_mismatch(number)
    post_version(number)
    @out.puts "バージョン #{number} を作りました（PREPARE_FOR_SUBMISSION。審査後に自動公開）。"
  end

  def verify_text!
    wait_for('掲載文の反映') { text_differences }
    @out.puts '掲載文は手元と同じです。'
  end

  def text_differences
    version = current_version
    version_texts = VERSION_TEXTS.reject { |name, _| name == 'release_notes' && first_version? }
    different = differences(localizations(version), version_texts) + differences(info_localizations, INFO_TEXTS)
    different << 'copyright' unless same?(read_text('copyright'), version.copyright)
    different
  end

  def screenshot_differences
    registered.filter_map do |locale, shots|
      names = shots.map(&:file_name)
      next "#{locale} の枚数か並び順が違う（登録済み: #{names.join(', ')}）" unless names == EXPECTED_FILES

      "#{locale} に処理が終わっていない画像がある" unless shots.all?(&:complete?)
    end
  end

  private

  # 審査中や公開済みの版は get_edit_app_store_version では取れないため、全体の最新で補う。
  def current_version
    @app.get_edit_app_store_version(platform: 'IOS') ||
      versions.max_by { |version| Gem::Version.new(version.version_string) } ||
      raise(Failed, 'App Store Connect にバージョンがありません。')
  end

  def versions
    @app.get_app_store_versions(filter: { platform: 'IOS' })
  end

  def ensure_creatable!(number)
    unless VERSION_FORMAT.match?(number.to_s)
      raise Failed, "番号の形が違います: #{number.inspect}（1.1.0 のように、半角の数字 3 つをドットでつなぐ）。何も変えていません。"
    end

    existing = versions
    raise Failed, 'App Store Connect にバージョンがありません。何も変えていません。' if existing.empty?

    unfinished = existing.reject { |version| FINISHED_STATES.include?(version.app_version_state) }
    unless unfinished.empty?
      list = unfinished.map { |version| "#{version.version_string}（#{version.app_version_state}）" }.join(', ')
      raise Failed, "まだ公開が終わっていないバージョンがあります: #{list}。何も変えていません。"
    end

    latest = existing.map(&:version_string).max_by { |string| Gem::Version.new(string) }
    return if Gem::Version.new(number) > Gem::Version.new(latest)

    raise Failed, "#{number} は作れません。今ある #{latest} より新しい番号にしてください。何も変えていません。"
  end

  # ストアの版を先に作ってからアプリの番号を上げることもあるため、止めずに知らせるだけにする。
  def warn_project_mismatch(number)
    numbers = File.read(@project_file, encoding: 'UTF-8').scan(/MARKETING_VERSION = "?([^";]+)"?;/).flatten.uniq.sort
    return if numbers == [number]

    @out.puts "::warning::アプリの MARKETING_VERSION（#{numbers.join(', ')}）が #{number} と違います。配信の前にそろえてください。"
  end

  # 失敗に見えても版はできていることがあるため、通信のエラーもまとめて、次にすることを伝える。
  def post_version(number)
    @client.post_app_store_version(
      app_id: @app.id, attributes: { platform: 'IOS', versionString: number, releaseType: RELEASE_TYPE }
    )
    wait_for('バージョン作成の反映') { creation_problems(number) }
  rescue StandardError => e
    raise Failed, "#{e.message}\n版ができていることがあります。やり直す前に、App Store Connect の画面で #{number} の有無と公開方法を確かめてください。"
  end

  def creation_problems(number)
    created = versions.find { |version| version.version_string == number }
    return ["#{number} が見つからない"] unless created

    problems = []
    problems << "状態が #{created.app_version_state}" unless created.app_version_state == 'PREPARE_FOR_SUBMISSION'
    problems << "公開方法が #{created.release_type}" unless created.release_type == RELEASE_TYPE
    problems
  end

  # 初回のバージョンだけは、deliver がリリースノートを送らない。
  def first_version?
    versions.size == 1
  end

  # 言語が欠けていると、その言語だけ送られないまま成功に見える。
  def by_locale(items)
    found = items.to_h { |item| [item.locale, item] }
    missing = LOCALES - found.keys
    raise Failed, "App Store Connect に言語がありません: #{missing.join(', ')}" unless missing.empty?

    found.slice(*LOCALES)
  end

  def localizations(version = current_version)
    by_locale(version.get_app_store_version_localizations)
  end

  def info_localizations
    info = @app.fetch_edit_app_info || @app.fetch_latest_app_info
    by_locale(info.get_app_info_localizations)
  end

  def screenshot_set(localization)
    localization.get_app_screenshot_sets.find { |set| set.screenshot_display_type == DISPLAY_TYPE }
  end

  def registered(version = current_version)
    localizations(version).transform_values { |localization| screenshot_set(localization)&.app_screenshots || [] }
  end

  def delete_all
    registered(ensure_editable!).each do |locale, shots|
      shots.each(&:delete!)
      @out.puts "  [#{locale}] 削除 #{shots.size} 枚"
    end
  end

  # 入れ替えの途中で審査に提出されても書き込まないよう、1枚ごとに状態を確かめる。
  def upload_all
    localizations(ensure_editable!).each do |locale, localization|
      set = screenshot_set(localization) ||
            localization.create_app_screenshot_set(attributes: { screenshotDisplayType: DISPLAY_TYPE })
      local_images(locale).each do |path|
        ensure_editable!
        set.upload_screenshot(path: path, wait_for_processing: true)
        @out.puts "  [#{locale}] #{File.basename(path)} 登録"
      end
    end
  end

  # 削除も登録もすぐには反映されない。残ったまま送ると二重に登録される。
  def wait_for(label)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + @timeout
    loop do
      problems = yield
      return if problems.empty?
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        raise Failed, "#{label}を #{@timeout} 秒待ちましたが、終わりません: #{problems.join(' / ')}"
      end

      sleep @interval
    end
  end

  def local_images(locale)
    Dir.glob(File.join(@fastlane_dir, 'screenshots', locale, '*.png')).sort
  end

  def local_image_problems
    LOCALES.flat_map do |locale|
      paths = local_images(locale)
      names = paths.map { |path| File.basename(path) }
      next ["#{locale} の画像が揃っていません（今ある画像: #{names.join(', ')}）"] unless names == EXPECTED_FILES

      paths.filter_map { |path| image_problem(path)&.then { |problem| "#{locale}/#{File.basename(path)}: #{problem}" } }
    end
  end

  # App Store Connect は、大きさの違う画像と透明の情報が入った画像を拒否する。
  def image_problem(path)
    header = File.binread(path, 26).to_s
    return 'PNG ではありません' unless header.size == 26 && header.start_with?(PNG_SIGNATURE)

    size = header[16, 8].unpack('N2')
    return "大きさが #{size.join('×')} です（#{IMAGE_SIZE.join('×')} が必要）" unless size == IMAGE_SIZE

    '透明の情報（アルファ）が入っています' if PNG_COLOR_TYPES_WITH_ALPHA.include?(header.getbyte(25))
  end

  def differences(localized, texts)
    localized.flat_map do |locale, item|
      texts.reject { |name, attribute| same?(read_text(locale, name), item.public_send(attribute)) }
           .keys.map { |name| "#{locale} の #{name}" }
    end
  end

  # 空のファイルは deliver が送らないため、比べない。
  def same?(local, remote)
    local.empty? || local == remote.to_s.strip
  end

  def read_text(*names)
    path = "#{File.join(@fastlane_dir, 'metadata', *names)}.txt"
    File.exist?(path) ? File.read(path, encoding: 'UTF-8').strip : ''
  end

  def print_result(label, problems)
    @out.puts "#{label}: #{problems.empty? ? '問題なし' : problems.join(' / ')}"
  end
end
