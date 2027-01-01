# App Store Connect を操作するクラスに共通の部分。@app・@timeout・@interval を使う。
module StoreSupport
  class Failed < StandardError; end

  PLATFORM = 'IOS'.freeze

  # spaceship の「編集できるバージョン」には審査待ち（WAITING_FOR_REVIEW）も入るため、自分で絞る。
  EDITABLE_STATES = %w[
    PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY
  ].freeze

  private

  def versions
    @app.get_app_store_versions(filter: { platform: PLATFORM })
  end

  # 書き込みはすぐには反映されない。反映される前に次へ進むと、二重に登録されたり、確かめたつもりになったりする。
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
end
