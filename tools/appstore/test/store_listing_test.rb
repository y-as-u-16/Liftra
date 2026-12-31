require 'minitest/autorun'
require 'stringio'
require 'tmpdir'
require 'fileutils'
require_relative '../store_listing'

class StoreListingTest < Minitest::Test
  Shot = Struct.new(:set, :file_name, :done, :reads_until_gone) do
    def complete? = done
    def delete! = self.reads_until_gone = set.deletion_lag
  end

  # 本物と同じく、削除は少し遅れて反映される。
  Set = Struct.new(:screenshot_display_type, :shots, :log, :drop_on_upload, :deletion_lag, :on_upload) do
    def app_screenshots
      shots.reject! { |shot| shot.reads_until_gone&.zero? }
      shots.each { |shot| shot.reads_until_gone -= 1 if shot.reads_until_gone }
      shots.dup
    end

    def upload_screenshot(path:, wait_for_processing:)
      raise '古い画像が残ったまま登録した' if shots.any?(&:reads_until_gone)

      on_upload&.call(File.basename(path))
      log << File.basename(path)
      shots << Shot.new(self, File.basename(path), wait_for_processing) unless drop_on_upload
    end
  end

  VersionText = Struct.new(:locale, :sets, :description, :keywords, :whats_new, :promotional_text,
                           :support_url, :marketing_url, keyword_init: true) do
    def get_app_screenshot_sets = sets

    def create_app_screenshot_set(attributes:)
      Set.new(attributes.fetch(:screenshotDisplayType), [], [], false, 0).tap { |set| sets << set }
    end
  end

  InfoText = Struct.new(:locale, :name, :subtitle, :privacy_policy_url, keyword_init: true)
  Info = Struct.new(:get_app_info_localizations)
  Version = Struct.new(:version_string, :app_version_state, :copyright, :get_app_store_version_localizations)

  # 本物と同じく、審査中や公開済みの版は「編集できる版」として返さない。
  App = Struct.new(:info, :versions) do
    def get_edit_app_store_version(platform:)
      versions.find { |v| [*StoreListing::EDITABLE_STATES, 'WAITING_FOR_REVIEW'].include?(v.app_version_state) }
    end

    def fetch_edit_app_info = get_edit_app_store_version(platform: 'IOS') && info
    def fetch_latest_app_info = info
    def get_app_store_versions(filter:) = versions
  end

  def setup
    @root = Dir.mktmpdir
    @log = []
    StoreListing::LOCALES.each do |locale|
      StoreListing::EXPECTED_FILES.each { |name| write_png("screenshots/#{locale}/#{name}") }
      write("metadata/#{locale}/description.txt", "説明 #{locale}\n")
      write("metadata/#{locale}/name.txt", "Liftra\n")
      write("metadata/#{locale}/release_notes.txt", "新機能\n")
      write("metadata/#{locale}/marketing_url.txt", "\n")
    end
    write('metadata/copyright.txt', "2026 Liftra\n")

    @texts = StoreListing::LOCALES.map do |locale|
      set = Set.new(StoreListing::DISPLAY_TYPE, [], @log, false, 2)
      set.shots << Shot.new(set, 'old.png', true)
      VersionText.new(locale: locale, sets: [set], description: "説明 #{locale}\n", whats_new: '新機能',
                      marketing_url: 'https://example.com')
    end
    infos = StoreListing::LOCALES.map { |locale| InfoText.new(locale: locale, name: 'Liftra') }
    @version = Version.new('1.0.0', 'PREPARE_FOR_SUBMISSION', '2026 Liftra', @texts)
    old = Version.new('0.9.0', 'READY_FOR_DISTRIBUTION', '', [])
    @app = App.new(Info.new(infos), [old, @version])
    @out = StringIO.new
  end

  def teardown = FileUtils.remove_entry(@root)

  def write(path, content)
    full = File.join(@root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.binwrite(full, content)
  end

  def write_png(path, width: 1320, height: 2868, color: 2)
    write(path, "\x89PNG\r\n\x1A\n".b + [13].pack('N') + 'IHDR'.b + [width, height, 8, color].pack('NNCC'))
  end

  def listing(timeout: 0.05)
    StoreListing.new(app: @app, fastlane_dir: @root, out: @out, timeout: timeout, interval: 0)
  end

  def registered(locale)
    @texts.find { |text| text.locale == locale }.sets.first.shots.map(&:file_name)
  end

  def assert_nothing_changed(message)
    error = assert_raises(StoreListing::Failed) { listing.replace_screenshots }
    assert_match message, error.message
    StoreListing::LOCALES.each { |locale| assert_equal ['old.png'], registered(locale) }
    assert_empty @log
  end

  def test_replaces_screenshots_in_order
    listing.replace_screenshots
    StoreListing::LOCALES.each { |locale| assert_equal StoreListing::EXPECTED_FILES, registered(locale) }
  end

  def test_creates_missing_screenshot_set
    @texts.first.sets.clear
    listing.replace_screenshots
    assert_equal StoreListing::EXPECTED_FILES, registered('ja')
  end

  def test_leaves_other_devices_alone
    watch = Set.new('APP_WATCH_SERIES_10', [], @log)
    watch.shots << Shot.new(watch, 'watch.png', true)
    @texts.first.sets << watch
    listing.replace_screenshots
    assert_equal ['watch.png'], watch.shots.map(&:file_name)
  end

  def test_refuses_submitted_versions_before_deleting
    %w[WAITING_FOR_REVIEW IN_REVIEW READY_FOR_REVIEW READY_FOR_DISTRIBUTION].each do |state|
      @version.app_version_state = state
      assert_nothing_changed(/#{state}/)
      assert_raises(StoreListing::Failed) { listing.ensure_editable! }
    end
  end

  def test_refuses_when_there_is_no_version
    @app.versions = []
    assert_nothing_changed(/バージョンがありません/)
  end

  def test_refuses_missing_image_before_deleting
    File.delete(File.join(@root, 'screenshots/en-US/03-workout.png'))
    assert_nothing_changed(/en-US/)
  end

  def test_refuses_wrong_size_before_deleting
    write_png('screenshots/ja/01-musclemap.png', width: 1206)
    assert_nothing_changed(/1206×2868/)
  end

  def test_refuses_alpha_before_deleting
    [4, 6].each do |color|
      write_png('screenshots/ja/01-musclemap.png', color: color)
      assert_nothing_changed(/透明/)
    end
  end

  def test_refuses_broken_png_before_deleting
    ['', 'x' * 100].each do |content|
      write('screenshots/ja/01-musclemap.png', content)
      assert_nothing_changed(/PNG ではありません/)
    end
  end

  def test_refuses_missing_locale_before_deleting
    @version.get_app_store_version_localizations = @texts.take(1)
    assert_nothing_changed(/en-US/)
  end

  def test_fails_when_uploaded_images_do_not_appear
    @texts.first.sets.first.drop_on_upload = true
    error = assert_raises(StoreListing::Failed) { listing.replace_screenshots }
    assert_match(/ja/, error.message)
  end

  def test_can_be_run_again_after_a_partial_failure
    @texts.first.sets.first.drop_on_upload = true
    assert_raises(StoreListing::Failed) { listing.replace_screenshots }
    @texts.first.sets.first.drop_on_upload = false
    listing.replace_screenshots
    StoreListing::LOCALES.each { |locale| assert_equal StoreListing::EXPECTED_FILES, registered(locale) }
  end

  def test_can_be_run_again_after_an_upload_error
    @texts.first.sets.first.on_upload = ->(name) { raise 'Error processing screenshot' if name.start_with?('03') }
    assert_raises(RuntimeError) { listing.replace_screenshots }
    @texts.first.sets.first.on_upload = nil
    listing.replace_screenshots
    StoreListing::LOCALES.each { |locale| assert_equal StoreListing::EXPECTED_FILES, registered(locale) }
  end

  def test_replaces_screenshots_in_every_editable_state
    StoreListing::EDITABLE_STATES.each do |state|
      @version.app_version_state = state
      listing.replace_screenshots
      assert_equal StoreListing::EXPECTED_FILES, registered('ja')
    end
  end

  def test_uploads_nothing_when_deletion_never_takes_effect
    @texts.first.sets.first.deletion_lag = Float::INFINITY
    error = assert_raises(StoreListing::Failed) { listing.replace_screenshots }
    assert_match(/削除の反映/, error.message)
    assert_empty @log
  end

  def test_stops_uploading_once_the_version_is_submitted
    @texts.first.sets.first.on_upload = ->(_) { @version.app_version_state = 'WAITING_FOR_REVIEW' }
    error = assert_raises(StoreListing::Failed) { listing.replace_screenshots }
    assert_match(/WAITING_FOR_REVIEW/, error.message)
    assert_equal ['01-musclemap.png'], @log
  end

  def test_reports_wrong_order_and_unfinished_images
    listing.replace_screenshots
    assert_empty listing.screenshot_differences
    ja, en = @texts.map { |text| text.sets.first.shots }
    ja.reverse!
    en.last.done = false
    differences = listing.screenshot_differences
    assert_match(/ja の枚数か並び順/, differences[0])
    assert_match(/en-US に処理が終わっていない/, differences[1])
  end

  def test_text_matches_ignoring_surrounding_blanks_and_empty_files
    assert_empty listing.text_differences
    listing.verify_text!
  end

  def test_reports_text_differences_without_printing_the_text
    @texts.first.description = '古い説明'
    @app.info.get_app_info_localizations.last.name = 'Old'
    @version.copyright = '2025 Liftra'
    assert_equal ['ja の description', 'en-US の name', 'copyright'], listing.text_differences
    assert_raises(StoreListing::Failed) { listing.verify_text! }
  end

  # 初回のバージョンでは、deliver がリリースノートを送らない。
  def test_ignores_release_notes_only_for_the_first_version
    @texts.each { |text| text.whats_new = nil }
    assert_equal ['ja の release_notes', 'en-US の release_notes'], listing.text_differences
    @app.versions = [@version]
    assert_empty listing.text_differences
  end

  def test_report_changes_nothing_even_while_in_review
    @texts.first.description = '古い説明'
    %w[WAITING_FOR_REVIEW IN_REVIEW READY_FOR_DISTRIBUTION].each do |state|
      @version.app_version_state = state
      @out.truncate(0)
      listing.report
      assert_match(/1\.0\.0（#{state}。今は送れない）/, @out.string)
      assert_match(/登録済みの画像: ja の枚数/, @out.string)
      assert_match(/登録済みの掲載文: ja の description$/, @out.string)
    end
    StoreListing::LOCALES.each { |locale| assert_equal ['old.png'], registered(locale) }
    assert_empty @log
  end
end
