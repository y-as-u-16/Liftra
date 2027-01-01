require 'minitest/autorun'
require 'stringio'
require_relative '../store_submission'

class StoreSubmissionTest < Minitest::Test
  PreRelease = Struct.new(:version, :platform)
  Build = Struct.new(:id, :version, :pre_release_version, :processing_state, :expired, :uses_non_exempt_encryption)
  Item = Struct.new(:app_store_version, :state, :id)
  # 探しているものが 2 ページ目にあっても見つけられるよう、1 件ずつに分ける。
  Page = Struct.new(:items) do
    def all_pages = items.map { |item| Page.new([item]) }
    def to_models = items.take(1)
  end

  Version = Struct.new(:id, :version_string, :app_version_state, :build, :store, :release_type) do
    def select_build(build_id:)
      store.writes << [:select_build, id, build_id]
      found = store.builds.find { |build| build.id == build_id }
      store.versions.find { |version| version.id == id }.build = found unless store.lost.include?(:select_build)
      store.fail_if(:select_build)
    end
  end

  Submission = Struct.new(:id, :state, :items, :store) do
    def add_app_store_version_to_review_items(app_store_version_id:)
      store.writes << [:add_item, id, app_store_version_id]
      store.fail_if(:add_item)
      version = store.versions.find { |v| v.id == app_store_version_id }
      items << Item.new(version, 'READY_FOR_REVIEW', 'added')
      version.app_version_state = 'READY_FOR_REVIEW' unless store.lost.include?(:add_item)
      store.after_add&.call
    end

    def submit_for_review
      store.writes << [:submit, id]
      store.fail_if(:submit_before)
      unless store.lost.include?(:submit)
        store.submissions.find { |submission| submission.id == id }.state = 'WAITING_FOR_REVIEW'
        items.each { |item| item.app_store_version&.app_version_state = 'WAITING_FOR_REVIEW' }
      end
      store.fail_if(:submit)
    end
  end

  # アプリと通信の両方の役をする。書き込みは writes に残す。ここに無い通信を呼ぶと NoMethodError で落ちる。
  class Store
    attr_accessor :versions, :builds, :submissions, :writes, :lost, :errors, :after_add, :on_read, :on_read_submissions

    def initialize
      @versions = []
      @builds = []
      @submissions = []
      @writes = []
      @lost = []
      @errors = {}
    end

    def id = 'app-id'

    def fail_if(step)
      raise errors[step] if errors[step]
    end

    def get_app_store_versions(filter:)
      raise "iOS に絞っていない: #{filter}" unless filter == { platform: 'IOS' }

      on_read&.call
      # 本物と同じく、読むたびに別の物を返す。前に読んだ物は古いまま残る。
      versions.map(&:dup)
    end

    def get_review_submissions(filter:)
      raise "iOS に絞っていない: #{filter}" unless filter == { platform: 'IOS' }

      on_read_submissions&.call
      submissions.map(&:dup)
    end

    def create_review_submission(platform:)
      writes << [:create_submission, platform]
      fail_if(:create_submission)
      Submission.new('new', 'READY_FOR_REVIEW', [], self).tap { |submission| submissions << submission }
    end

    def client = self
    def tunes_request_client = self

    def patch(path, body)
      id = path[%r{\Av1/reviewSubmissionItems/(.+)\z}, 1] || raise("想定外の通信: #{path}")
      raise "想定外の中身: #{body}" unless body == { data: { type: 'reviewSubmissionItems', id: id, attributes: { resolved: true } } }

      writes << [:resolve, id]
      fail_if(:resolve)
      submissions.flat_map(&:items).find { |item| item.id == id }.state = 'READY_FOR_REVIEW' unless lost.include?(:resolve)
    end

    def get_builds(filter:, includes:)
      raise "preReleaseVersion を読んでいない: #{includes}" unless includes == 'preReleaseVersion'
      raise "アプリを絞っていない: #{filter}" unless filter[:app] == id

      Page.new(builds.select { |build| build.version == filter.fetch(:version) })
    end

    def get_review_submission_items(review_submission_id:, includes:)
      raise "appStoreVersion を読んでいない: #{includes}" unless includes == 'appStoreVersion'

      Page.new(submissions.find { |submission| submission.id == review_submission_id }.items.map(&:dup))
    end
  end

  def setup
    @store = Store.new
    @old = build('41', '1.0.0')
    @new = build('46', '1.1.0')
    released = Version.new('v1', '1.0.0', 'READY_FOR_DISTRIBUTION', @old, @store)
    @version = Version.new('v2', '1.1.0', 'PREPARE_FOR_SUBMISSION', nil, @store, 'AFTER_APPROVAL')
    @store.versions = [released, @version]
    @out = StringIO.new
  end

  def build(number, version, platform: 'IOS', state: 'VALID', expired: false, encryption: false, id: "b#{number}")
    Build.new(id, number, PreRelease.new(version, platform), state, expired, encryption).tap { |b| @store.builds << b }
  end

  def item(version, state = 'READY_FOR_REVIEW', id: 'item') = Item.new(version, state, id)

  def add_submission(state, *items, id: 'draft')
    Submission.new(id, state, items, @store).tap { |submission| @store.submissions << submission }
  end

  def target(timeout: 0.05)
    StoreSubmission.new(app: @store, client: @store, out: @out, timeout: timeout, interval: 0)
  end

  def snapshot
    [@store.versions.map { |v| [v.id, v.app_version_state, v.build&.id] }, @store.submissions.map { |s| [s.id, s.state, s.items.size] }]
  end

  def assert_refused(method, message, version: '1.1.0', build: '46')
    before = snapshot
    error = assert_raises(StoreSubmission::Failed) { target.public_send(method, version, build) }
    assert_match message, error.message
    assert_match(/何も変えていません/, error.message)
    assert_empty @store.writes
    assert_equal before, snapshot
  end

  def assert_both_refused(message, **numbers)
    %i[select_build submit].each { |method| assert_refused(method, message, **numbers) }
  end

  def test_selects_the_build_and_logs_before_and_after
    @version.build = @old
    target.select_build('1.1.0', '46')
    assert_equal [[:select_build, 'v2', 'b46']], @store.writes
    assert_equal @new, @version.build
    assert_match(/前: 41.*後: 46/m, @out.string)
  end

  def test_selects_a_build_when_none_is_attached
    target.select_build('1.1.0', '46')
    assert_match(/前: なし.*後: 46/m, @out.string)
  end

  def test_selects_in_every_editable_state
    %w[PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY].each do |state|
      @version.build = nil
      @version.app_version_state = state
      target.select_build('1.1.0', '46')
      assert_equal @new, @version.build
    end
  end

  def test_does_nothing_when_the_build_is_already_attached
    @version.build = @new
    target.select_build('1.1.0', '46')
    assert_empty @store.writes
    assert_match(/もう付いています/, @out.string)
  end

  def test_refuses_malformed_numbers
    @version.build = @new
    [nil, '', ' ', '1', '1.1.0.0', 'v1.1.0', "1.1.0\n", '01.1.0', '1.01.0', '１.１.０'].each do |number|
      assert_both_refused(/バージョンの番号の形/, version: number)
    end
    [nil, '', ' ', '0', '046', '4６', "46\n", '46 ', '-46', '46.1', 'latest'].each do |number|
      assert_both_refused(/ビルドの番号の形/, build: number)
    end
  end

  def test_refuses_when_the_version_is_not_editable
    @version.build = @new
    %w[WAITING_FOR_REVIEW IN_REVIEW ACCEPTED PENDING_DEVELOPER_RELEASE READY_FOR_DISTRIBUTION SOME_NEW_STATE].each do |state|
      @version.app_version_state = state
      assert_both_refused(/1\.1\.0（#{state}）/)
    end
  end

  def test_does_not_select_a_build_while_the_version_is_in_a_draft_submission
    @version.app_version_state = 'READY_FOR_REVIEW'
    assert_refused(:select_build, /READY_FOR_REVIEW.*App Review/)
  end

  def test_refuses_another_version_number
    @version.build = @new
    assert_both_refused(/1\.2\.0/, version: '1.2.0')
    assert_both_refused(/1\.0\.0/, version: '1.0.0', build: '41')
  end

  def test_refuses_when_there_is_no_version
    @store.versions = []
    assert_both_refused(/バージョンがありません/)
  end

  def test_refuses_unusable_builds
    @version.build = @new
    assert_both_refused(/ビルド 99 が見つかりません/, build: '99')
    %w[PROCESSING FAILED INVALID].each do |state|
      @new.processing_state = state
      assert_both_refused(/#{state}/)
    end
    @new.processing_state = 'VALID'
    [true, nil].each do |expired|
      @new.expired = expired
      assert_both_refused(/期限/)
    end
  end

  def test_refuses_a_build_of_another_version_or_platform
    @version.build = @old
    assert_both_refused(/1\.0\.0 のビルド/, build: '41')
    @new.pre_release_version.platform = 'TV_OS'
    assert_both_refused(/ビルド 46 が見つかりません/)
    @new.pre_release_version = nil
    assert_both_refused(/ビルド 46 が見つかりません/)
  end

  # 最初の版は、ストアでは 1.0、アプリでは 1.0.0 になっている。
  def test_compares_version_numbers_as_numbers
    @version.version_string = '1.1'
    target.select_build('1.1', '46')
    target.submit('1.1.0', '46')
    assert_equal 'WAITING_FOR_REVIEW', @version.app_version_state
  end

  def test_picks_the_build_of_the_requested_version_when_numbers_repeat
    build('46', '1.0.0', id: 'other')
    target.select_build('1.1.0', '46')
    assert_equal [[:select_build, 'v2', 'b46']], @store.writes
  end

  def test_fails_when_the_selected_build_does_not_appear
    @store.lost << :select_build
    error = assert_raises(StoreSubmission::Failed) { target.select_build('1.1.0', '46') }
    assert_match(/付いているビルドが なし/, error.message)
    assert_match(/確認だけ/, error.message)
    refute_match(/何も変えていません/, error.message)
  end

  def test_tells_to_check_when_the_select_request_fails
    @store.errors[:select_build] = 'forbidden'
    error = assert_raises(StoreSubmission::Failed) { target.select_build('1.1.0', '46') }
    assert_match(/forbidden/, error.message)
    assert_match(/確認だけ/, error.message)

    @store.errors.clear
    target.select_build('1.1.0', '46')
    assert_match(/もう付いています/, @out.string)
  end

  def test_waits_until_the_selected_build_appears
    @store.lost << :select_build
    reads = 0
    @store.on_read = -> { @version.build = @new if (reads += 1) == 4 }
    target(timeout: 5).select_build('1.1.0', '46')
    assert_equal 4, reads
  end

  def test_finds_the_version_in_any_order
    @store.versions.reverse!
    target.select_build('1.1.0', '46')
    target.submit('1.1.0', '46')
    assert_equal 'WAITING_FOR_REVIEW', @version.app_version_state
  end

  def test_submits_only_the_version
    @version.build = @new
    target.submit('1.1.0', '46')
    assert_equal [[:create_submission, 'IOS'], [:add_item, 'new', 'v2'], [:submit, 'new']], @store.writes
    assert_equal 'WAITING_FOR_REVIEW', @version.app_version_state
    assert_match(/公開方法 AFTER_APPROVAL/, @out.string)
    assert_match(/1\.1\.0（ビルド 46）を審査に提出しました/, @out.string)
  end

  def test_submits_whichever_way_the_encryption_question_was_answered
    @new.uses_non_exempt_encryption = true
    @version.build = @new
    target.submit('1.1.0', '46')
    assert_equal 'WAITING_FOR_REVIEW', @version.app_version_state
  end

  def test_succeeds_when_the_review_starts_right_away
    @version.build = @new
    @store.on_read_submissions = -> { @store.submissions.last.state = 'IN_REVIEW' if @store.writes.last&.first == :submit }
    target.submit('1.1.0', '46')
    assert_match(/提出しました/, @out.string)
  end

  def test_submits_past_completed_submissions
    @version.build = @new
    add_submission('COMPLETE', item(@store.versions.first), id: 'done')
    target.submit('1.1.0', '46')
    assert_equal [:submit, 'new'], @store.writes.last
  end

  def test_reuses_an_empty_draft_instead_of_making_another
    @version.build = @new
    add_submission('READY_FOR_REVIEW')
    target.submit('1.1.0', '46')
    assert_equal [[:add_item, 'draft', 'v2'], [:submit, 'draft']], @store.writes
  end

  def test_refuses_to_submit_with_another_or_no_build
    assert_refused(:submit, /付いているビルドは なし/)
    @version.build = @old
    assert_refused(:submit, /付いているビルドは 41/)
  end

  def test_refuses_to_submit_without_an_export_compliance_answer
    @new.uses_non_exempt_encryption = nil
    @version.build = @new
    assert_refused(:submit, /暗号化/)
  end

  def test_refuses_to_submit_while_another_submission_is_open
    @version.build = @new
    submission = add_submission('WAITING_FOR_REVIEW')
    %w[WAITING_FOR_REVIEW IN_REVIEW CANCELING COMPLETING SOME_NEW_STATE].each do |state|
      submission.state = state
      assert_refused(:submit, /終わっていない提出.*#{state}/)
    end
  end

  def reject_version(item_state = 'REJECTED')
    @version.build = @new
    @version.app_version_state = 'REJECTED'
    add_submission('UNRESOLVED_ISSUES', item(@version, item_state), id: 'returned')
  end

  def test_sends_the_returned_submission_again_instead_of_making_another
    reject_version
    target.submit('1.1.0', '46')
    assert_equal [[:resolve, 'item'], [:submit, 'returned']], @store.writes
    assert_equal ['WAITING_FOR_REVIEW'], @store.submissions.map(&:state)
  end

  def test_continues_a_returned_submission_that_was_already_resolved
    reject_version('READY_FOR_REVIEW')
    target.submit('1.1.0', '46')
    assert_equal [[:submit, 'returned']], @store.writes
  end

  def test_continues_a_resolved_submission_whichever_state_the_version_is_in
    reject_version('READY_FOR_REVIEW')
    @version.app_version_state = 'READY_FOR_REVIEW'
    target.submit('1.1.0', '46')
    assert_equal [[:submit, 'returned']], @store.writes
  end

  def test_fails_when_the_resubmission_does_not_take_effect
    reject_version
    @store.lost << :submit
    error = assert_raises(StoreSubmission::Failed) { target.submit('1.1.0', '46') }
    assert_match(/提出の状態が UNRESOLVED_ISSUES/, error.message)
  end

  def test_continues_after_resolving_or_resubmitting_failed
    %i[resolve submit_before].each do |step|
      setup
      reject_version
      @store.errors[step] = 'timeout'
      assert_raises(StoreSubmission::Failed) { target.submit('1.1.0', '46') }
      @store.errors.clear
      target.submit('1.1.0', '46')
      assert_equal ['WAITING_FOR_REVIEW'], @store.submissions.map(&:state)
    end
  end

  def test_does_not_resubmit_until_the_item_is_resolved
    reject_version
    @store.lost << :resolve
    error = assert_raises(StoreSubmission::Failed) { target.submit('1.1.0', '46') }
    assert_match(/項目が REJECTED/, error.message)
    refute_includes @store.writes.map(&:first), :submit
  end

  def test_refuses_returned_submissions_it_cannot_send_as_they_are
    returned = reject_version
    returned.items.clear
    assert_refused(:submit, /差し戻された提出に 1\.1\.0 が入っていません/)
    returned.items << item(@version, 'REJECTED') << item(nil, 'ACCEPTED')
    assert_refused(:submit, /この版のほかのもの/)
    returned.items.pop
    %w[ACCEPTED APPROVED SOME_NEW_STATE].each do |state|
      returned.items.first.state = state
      assert_refused(:submit, /この版のほかのもの/)
    end
    returned.items.first.state = 'REJECTED'
    add_submission('READY_FOR_REVIEW')
    assert_refused(:submit, /UNRESOLVED_ISSUES, READY_FOR_REVIEW/)
  end

  def test_ignores_items_removed_from_the_submission
    reject_version.items.unshift(item(nil, 'REMOVED', id: 'removed'))
    target.submit('1.1.0', '46')
    assert_equal [:submit, 'returned'], @store.writes.last
  end

  def test_refuses_drafts_with_unknown_contents
    @version.build = @new
    draft = add_submission('READY_FOR_REVIEW', item(nil))
    assert_refused(:submit, /この版のほかのもの/)
    draft.items.replace([item(@version), item(nil)])
    assert_refused(:submit, /この版のほかのもの/)
    draft.items.replace([item(@store.versions.first)])
    assert_refused(:submit, /この版のほかのもの/)
  end

  def test_refuses_when_there_are_several_drafts
    @version.build = @new
    2.times { |index| add_submission('READY_FOR_REVIEW', id: "draft#{index}") }
    assert_refused(:submit, /READY_FOR_REVIEW, READY_FOR_REVIEW/)
  end

  def test_refuses_a_version_waiting_for_submission_without_its_draft
    @version.build = @new
    @version.app_version_state = 'READY_FOR_REVIEW'
    assert_refused(:submit, /READY_FOR_REVIEW/)
    add_submission('READY_FOR_REVIEW')
    assert_refused(:submit, /READY_FOR_REVIEW/)
  end

  def test_continues_from_where_each_step_failed
    { create_submission: 0, add_item: 1, submit_before: 1 }.each do |step, drafts|
      setup
      @version.build = @new
      @store.errors[step] = 'timeout'
      error = assert_raises(StoreSubmission::Failed) { target.submit('1.1.0', '46') }
      assert_match(/timeout/, error.message)
      assert_match(/同じ番号で.*続き.*App Review/, error.message)
      assert_equal drafts, @store.submissions.size

      @store.errors.clear
      target.submit('1.1.0', '46')
      assert_equal ['WAITING_FOR_REVIEW'], @store.submissions.map(&:state)
      assert_equal 1, @store.submissions.first.items.size
    end
  end

  def test_running_again_after_a_lost_response_does_not_submit_twice
    @version.build = @new
    @store.errors[:submit] = 'timeout'
    assert_raises(StoreSubmission::Failed) { target.submit('1.1.0', '46') }
    @store.writes.clear
    assert_refused(:submit, /WAITING_FOR_REVIEW/)
  end

  def test_does_not_submit_when_something_changes_during_preparation
    changes = {
      /ビルドが 41/ => -> { @version.build = @old },
      /見つかりません/ => -> { @store.versions = [] },
      /提出の中身/ => -> { @store.submissions.last.items << item(nil) }
    }
    changes.each do |message, change|
      setup
      @version.build = @new
      @store.after_add = change
      error = assert_raises(StoreSubmission::Failed) { target.submit('1.1.0', '46') }
      assert_match message, error.message
      refute_includes @store.writes.map(&:first), :submit
    end
  end

  def test_does_not_submit_until_the_version_is_ready
    @version.build = @new
    @store.lost << :add_item
    error = assert_raises(StoreSubmission::Failed) { target.submit('1.1.0', '46') }
    assert_match(/PREPARE_FOR_SUBMISSION/, error.message)
    refute_includes @store.writes.map(&:first), :submit
  end

  def test_fails_when_the_submission_does_not_take_effect
    @version.build = @new
    @store.lost << :submit
    error = assert_raises(StoreSubmission::Failed) { target.submit('1.1.0', '46') }
    assert_match(/提出の反映/, error.message)
  end
end
