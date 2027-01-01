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
  Version = Struct.new(:version_string, :app_version_state, :copyright, :get_app_store_version_localizations, :release_type, :build)
  Build = Struct.new(:version)

  # 本物と同じく、審査中や公開済みの版は「編集できる版」として返さない。
  App = Struct.new(:info, :versions, :id, :stale_reads) do
    def get_edit_app_store_version(platform:)
      versions.find { |v| [*StoreListing::EDITABLE_STATES, 'WAITING_FOR_REVIEW'].include?(v.app_version_state) }
    end

    def fetch_edit_app_info = get_edit_app_store_version(platform: 'IOS') && info
    def fetch_latest_app_info = info

    def get_app_store_versions(filter:)
      raise "iOS に絞っていない: #{filter}" unless filter == { platform: 'IOS' }
      return versions unless stale_reads&.positive?

      self.stale_reads -= 1
      versions[0..-2]
    end
  end

  # 版を作る通信だけを持つ。ほかの書き込みを呼ぶと NoMethodError で落ちる。
  Client = Struct.new(:app, :posts, :state, :release_type, :lost, :error) do
    def post_app_store_version(app_id:, attributes:)
      posts << { app_id: app_id, **attributes }
      app.versions += [Version.new(attributes.fetch(:versionString), state, '', [], release_type)] unless lost
      raise error if error
    end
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
    @app = App.new(Info.new(infos), [old, @version], 'app-id')
    @client = Client.new(@app, [], 'PREPARE_FOR_SUBMISSION', 'AFTER_APPROVAL', false)
    write_project('1.1.0', '1.1.0', '"1.1.0"')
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
    StoreListing.new(app: @app, client: @client, fastlane_dir: @root, project_file: File.join(@root, 'project.pbxproj'),
                     out: @out, timeout: timeout, interval: 0)
  end

  def write_project(*numbers)
    write('project.pbxproj', numbers.map { |number| "\t\t\t\tMARKETING_VERSION = #{number};\n" }.join)
  end

  def assert_no_version_created(number, message)
    before = @app.versions.map(&:to_a)
    error = assert_raises(StoreListing::Failed) { listing.create_version(number) }
    assert_match message, error.message
    assert_empty @client.posts
    assert_equal before, @app.versions.map(&:to_a)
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
    %w[PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY].each do |state|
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

  def test_report_shows_the_attached_build
    listing.report
    assert_match(/付いているビルド: なし$/, @out.string)
    @version.build = Build.new('41')
    listing.report
    assert_match(/付いているビルド: 41$/, @out.string)
  end

  def test_creates_a_version_without_touching_the_released_one
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    before = @app.versions.map(&:to_a)
    listing.create_version('1.1.0')
    assert_equal [{ app_id: 'app-id', platform: 'IOS', versionString: '1.1.0', releaseType: 'AFTER_APPROVAL' }], @client.posts
    assert_equal before, @app.versions.first(2).map(&:to_a)
    assert_match(/1\.1\.0.*PREPARE_FOR_SUBMISSION/, @out.string)
    refute_match(/::warning::/, @out.string)
  end

  def test_compares_version_numbers_as_numbers
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    @version.version_string = '1.9.0'
    listing.create_version('1.10.0')
    assert_equal '1.10.0', @client.posts.first[:versionString]
  end

  def test_creates_when_older_versions_were_replaced
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    @app.versions.first.app_version_state = 'REPLACED_WITH_NEW_VERSION'
    listing.create_version('1.1.0')
    assert_equal 1, @client.posts.size
  end

  def test_waits_until_the_created_version_appears
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    @app.stale_reads = 0
    @client.define_singleton_method(:post_app_store_version) do |**args|
      super(**args)
      app.stale_reads = 2
    end
    listing(timeout: 5).create_version('1.1.0')
    assert_equal 0, @app.stale_reads
  end

  def test_finds_the_latest_and_unfinished_versions_in_any_order
    @app.versions = %w[1.9.0 1.10.0 1.2.0].map { |number| Version.new(number, 'READY_FOR_DISTRIBUTION') }
    assert_no_version_created('1.9.5', /1\.10\.0 より新しい/)
    @app.versions[1].app_version_state = 'IN_REVIEW'
    assert_no_version_created('1.11.0', /1\.10\.0（IN_REVIEW）/)
  end

  def test_refuses_to_create_from_malformed_numbers
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    [nil, '', ' ', '1.1', '1.1.0.0', 'v1.1.0', '1.1.0 ', "1.1.0\n", "1.1.0\n::error::x", '01.1.0', '1.1.0-beta', '１.１.０'].each do |number|
      assert_no_version_created(number, /番号の形/)
    end
  end

  def test_refuses_to_create_the_latest_number_or_older
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    %w[1.0.0 0.9.5].each { |number| assert_no_version_created(number, /1\.0\.0 より新しい/) }
    @version.version_string = '1.0'
    assert_no_version_created('1.0.0', /1\.0 より新しい/)
  end

  def test_refuses_to_create_while_another_version_is_unfinished
    unfinished = [*StoreListing::EDITABLE_STATES, 'WAITING_FOR_REVIEW', 'IN_REVIEW', 'READY_FOR_REVIEW', 'ACCEPTED',
                  'PENDING_DEVELOPER_RELEASE', 'PENDING_APPLE_RELEASE', 'PROCESSING_FOR_DISTRIBUTION',
                  'WAITING_FOR_EXPORT_COMPLIANCE', 'SOME_NEW_STATE', nil]
    unfinished.each do |state|
      @version.app_version_state = state
      assert_no_version_created('1.1.0', /1\.0\.0（#{state}）/)
    end
  end

  def test_refuses_to_create_when_versions_cannot_be_read
    @app.versions = []
    assert_no_version_created('1.1.0', /バージョンがありません/)
  end

  def test_warns_but_creates_when_the_project_has_another_number
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    write_project('1.0.0', '1.1.0', '1.0.0')
    listing.create_version('1.1.0')
    assert_equal 1, @client.posts.size
    assert_match(/^::warning::.*1\.0\.0, 1\.1\.0/, @out.string)
  end

  def test_fails_when_the_created_version_does_not_appear
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    @client.lost = true
    error = assert_raises(StoreListing::Failed) { listing.create_version('1.1.0') }
    assert_match(/1\.1\.0 が見つからない/, error.message)
    assert_match(/版ができていることがあります/, error.message)
  end

  # 応答だけが届かず、fastlane の再送が重複で断られると、版はできているのに例外になる。
  def test_tells_the_version_may_exist_when_the_request_fails
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    @client.error = 'duplicate version'
    error = assert_raises(StoreListing::Failed) { listing.create_version('1.1.0') }
    assert_match(/duplicate version/, error.message)
    assert_match(/版ができていることがあります/, error.message)
  end

  def test_fails_when_the_created_version_is_not_as_expected
    @version.app_version_state = 'READY_FOR_DISTRIBUTION'
    released = @app.versions
    { state: 'WAITING_FOR_REVIEW', release_type: 'MANUAL' }.each do |field, value|
      @app.versions = released
      @client.state = 'PREPARE_FOR_SUBMISSION'
      @client[field] = value
      error = assert_raises(StoreListing::Failed) { listing.create_version('1.1.0') }
      assert_match(/#{value}/, error.message)
    end
  end

  def test_release_type_matches_the_deliverfile
    deliverfile = File.read(File.expand_path('../../../fastlane/Deliverfile', __dir__), encoding: 'UTF-8')
    assert_match(/^automatic_release\(true\)$/, deliverfile)
    assert_equal 'AFTER_APPROVAL', StoreListing::RELEASE_TYPE
  end
end
