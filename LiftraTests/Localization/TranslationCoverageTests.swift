import Foundation
import Testing
@testable import Liftra

private func render(_ resource: LocalizedStringResource, language: String) -> String {
    var resource = resource
    resource.locale = Locale(identifier: language)
    return String(localized: resource)
}

// 文字列カタログのキーがコードとずれると、例外も出ずに英語のまま表示される。
// 日本語の結果が英語と異なることを確かめ、キーのずれを検出する。
struct TranslationCoverageTests {
    private static let workout = Workout.fixture(finished: true)
    private static let logged = Workout.fixture().lastCompletedSet!
    private static let bodyweightLogged = try! Workout.start(name: "W", at: .now).loggingSet(
        SetInput(weightKg: nil, reps: 12, source: .manual), for: .pushUp, languageCode: "ja", at: .now
    ).1

    static let resources: [(String, LocalizedStringResource)] = [
        ("LogSetIntent.title", LogSetIntent.title),
        ("LogCurrentExerciseSetIntent.title", LogCurrentExerciseSetIntent.title),
        ("RepeatLastSetIntent.title", RepeatLastSetIntent.title),
        ("UndoLastSetIntent.title", UndoLastSetIntent.title),
        ("StartWorkoutIntent.title", StartWorkoutIntent.title),
        ("FinishWorkoutIntent.title", FinishWorkoutIntent.title),
        ("SetMessages.logged", SetMessages.logged(logged)),
        ("SetMessages.undone", SetMessages.undone(logged)),
        ("SetMessages.summary", SetMessages.summary(logged.set)),
        ("SetMessages.previous", SetMessages.previous(weightKg: 57.5, reps: 10)),
        ("SetMessages.logged.bodyweight", SetMessages.logged(bodyweightLogged)),
        ("SetMessages.undone.bodyweight", SetMessages.undone(bodyweightLogged)),
        ("SetMessages.summary.bodyweight", SetMessages.summary(bodyweightLogged.set)),
        ("SetMessages.previous.bodyweight", SetMessages.previous(weightKg: nil, reps: 10)),
        ("TrackingType.switchingHint", TrackingType.switchingHint),
        ("Tracking.label", "Tracking"),
        ("Tracking.bodyweightPlaceholder", "Bodyweight"),
        ("Tracking.repsFirst", "Enter the reps first."),
        ("Tracking.repsToRecord", "Enter the reps in the table above to record this set."),
        ("Tracking.weightAndRepsToRecord", "Enter the weight and reps in the table above to record this set."),
        ("SetMessages.planned", SetMessages.planned(logged.set)),
        ("SetMessages.planned.bodyweight", SetMessages.planned(bodyweightLogged.set)),
        ("NextSetPanel.thisSet", "This set"),
        ("RestMessages.progress.done", RestMessages.progress(workout)),
        ("SetMessages.workoutStarted", SetMessages.workoutStarted()),
        ("SetMessages.workoutFinished", SetMessages.workoutFinished(workout)),
        ("SetMessages.workoutCancelled", SetMessages.workoutFinished(try! Workout.start(name: "W", at: .now).finished(at: .now))),
        ("WorkoutFormat.summary", WorkoutFormat.summary(workout)),
        ("ErrorMessages.unexpected", ErrorMessages.unexpected),
        ("ErrorMessages.storeUnavailable", ErrorMessages.storeUnavailable),
        ("ExerciseError.emptyName", ExerciseError.emptyName.localizedStringResource),
        ("ExerciseError.nameTooLong", ExerciseError.nameTooLong.localizedStringResource),
        ("ExerciseError.duplicate", ExerciseError.duplicate(existingName: "ベンチプレス").localizedStringResource),
        ("Health.connect", "Connect to Apple Health"),
        ("Health.connectHint", "Shows your latest weight and body fat from the Health app."),
        ("Health.noData", "No weight or body fat in the Health app yet. If you have recorded them, check that Liftra can read them: in the Health app, open your profile, then Apps under Privacy > Liftra."),
        ("Health.connectFailed", "Couldn't connect to Apple Health. Please try again."),
        ("Health.sectionHeader", "Apple Health"),
        ("Health.exportToggle", "Save Workouts to Apple Health"),
        ("Health.exportFooter", "When on, each finished workout is saved to the Health app as Strength Training."),
        ("Health.exportDenied", "Liftra isn't allowed to save workouts. In the Health app, open your profile, then Apps under Privacy > Liftra, turn on Workouts, and try again."),
        ("Health.exportDeniedAnnouncement", "Couldn't turn on. Liftra isn't allowed to save workouts."),
        ("Health.connectButtonHint", "Asks for access to the Health app"),
        ("Health.measured", "\("72.4 kg"), measured \("2026年12月6日")"),
        ("MuscleEmphasis.high", MuscleEmphasis.high.displayName),
        ("MuscleEmphasis.medium", MuscleEmphasis.medium.displayName),
        ("MuscleEmphasis.low", MuscleEmphasis.low.displayName),
        ("RestoredExerciseNotice.custom", RestoredExerciseNotice(name: "X", isCustom: true).message),
        ("RestoredExerciseNotice.builtIn", RestoredExerciseNotice(name: "X", isCustom: false).message),
        ("BodyRegion.upper", BodyRegion.upper.displayName),
        ("BodyRegion.lower", BodyRegion.lower.displayName),
        ("AdFree.remove", "Remove Ads"),
        ("AdFree.subscribed", "Ads Off: Subscribed"),
        ("AdFree.manageHint", "Opens your App Store subscriptions"),
        ("AdFree.restore", "Restore Purchases"),
        ("AdFree.price", "\("¥300") / month"),
        ("AdFree.headline", "No ads. Just your training."),
        ("AdFree.description", "Removes every ad from Home, Menu, History, Analytics, and the workout screen."),
        ("AdFree.cancelAnytime", "Cancel anytime"),
        ("AdFree.subscribe", "Subscribe for \("¥300") / month"),
        ("AdFree.terms", "\("X") is a monthly auto-renewing subscription. Payment is charged to your Apple Account when you confirm, and it renews every month unless you cancel at least 24 hours before the renewal date. To cancel, open the Settings app, tap your name, then Subscriptions."),
        ("AdFree.unavailable", "The subscription isn't available right now. Check your connection and try again."),
        ("AdFree.termsOfUse", "Terms of Use"),
        ("AdFree.pending.title", AdFreePurchaseOutcome.pending.notice!.title),
        ("AdFree.pending", AdFreePurchaseOutcome.pending.notice!.message),
        ("AdFree.notAllowed.title", AdFreePurchaseOutcome.notAllowed.notice!.title),
        ("AdFree.notAllowed", AdFreePurchaseOutcome.notAllowed.notice!.message),
        ("AdFree.failed.title", AdFreePurchaseOutcome.failed.notice!.title),
        ("AdFree.failed", AdFreePurchaseOutcome.failed.notice!.message),
        ("AdFree.restored.title", AdFreeRestoreOutcome.restored.notice!.title),
        ("AdFree.restored", AdFreeRestoreOutcome.restored.notice!.message),
        ("AdFree.nothingToRestore.title", AdFreeRestoreOutcome.nothingToRestore.notice!.title),
        ("AdFree.nothingToRestore", AdFreeRestoreOutcome.nothingToRestore.notice!.message),
        ("AdFree.restoreFailed.title", AdFreeRestoreOutcome.failed.notice!.title),
        ("AdFree.restoreFailed", AdFreeRestoreOutcome.failed.notice!.message),
        ("Settings.about", "About"),
        ("Settings.privacyPolicy", "Privacy Policy"),
        ("Settings.support", "Support"),
        ("Settings.opensInBrowser", "Opens in your browser"),
        ("Routine.copyLabel", "Copy"),
        ("Routine.duplicate", "Duplicate"),
        ("Workout.keepGoing", "Keep Going"),
        ("Routine.copySplit", "Copy Split"),
        ("Routine.copyMenu", "Copy Menu"),
        ("Routine.splitCopied", "Split copied"),
        ("Routine.menuCopied", "Menu copied"),
        ("Records.assistanceBadge", Set([PersonalRecordKind.leastAssistance]).badgeTitle!),
        ("Analytics.leastAssistance", ProgressMetric.leastAssistance.title),
        ("Analytics.lowestInPeriod", "Lowest in this period"),
        ("Note.today", "Today's Note"),
        ("Note.todayWithText", "Today's Note: \("X")"),
        ("Note.add", "Add Today's Note"),
        ("Note.edit", "Edit Today's Note"),
        ("Note.editHint", "Edits today's note."),
        ("Note.previous", "Last time's note: \("X")"),
        ("Note.placeholder", "Elbows flared, add 2.5 kg next time…"),
        ("Note.exercise", "Exercise Note"),
        ("Note.exerciseWithText", "Exercise Note: \("X")"),
        ("Note.exerciseFooter", "Shown every time you do this exercise. Saved when you close this screen."),
        ("Note.workout", "Workout Note"),
        ("Note.swapTitle", "Swap this exercise?"),
        ("Note.swapMessage", "Today's note will be deleted when you swap."),
        ("Note.lostOnFinish", "Notes on exercises with no completed sets won't be saved."),
        ("Note.lostOnDiscard", "The notes you wrote will also be deleted. This can't be undone."),
        ("Note.lostOnRemove", "Its planned sets and today's note will be removed too."),
        ("Note.lostOnRemoveWithSets", "The sets you logged and today's note will also be deleted."),
        ("Share.button", "Share"),
        ("Share.image", "Share Image"),
        ("Share.imageSize", "Image Size"),
        ("Share.failed", "Couldn't create the image."),
        ("Share.retry", "Try Again"),
        ("Share.topSet", "Top Set"),
        ("Share.record", "PR"),
        ("Share.bodyweight", "Bodyweight × \(12)"),
        ("Share.assist", "Assist \("20 kg × 6")"),
        ("Share.more", "+\(7) more exercises · \(18) sets"),
        ("Share.muscles", "Muscles worked: \("X")"),
        ("Share.post", WorkoutShareFormat.post.title),
        ("Share.story", WorkoutShareFormat.story.title),
        ("Workout.remainingSets", "\(3) sets are left in exercises you started. They won't be saved."),
        ("Workout.chooseExercise", "Choose Exercise"),
        ("Workout.chooseExerciseHint", "Choose from today's exercises"),
        ("Workout.toDo", "To Do"),
        ("Workout.finishedExercises", "Finished Exercises"),
        ("Workout.nextUp", "Next Up"),
        ("Workout.scrollsToExercise", "Scrolls to this exercise"),
        ("Workout.nowCurrent", "\("X") is now the current exercise"),
        ("Workout.setsDoneOfTotal", "\(1) of \(3) sets done"),
        ("RoutineAdditions.title", "Add to Your Menu"),
        ("RoutineAdditions.message", "Not in “\("X")” yet. Add the ones you want to see next time."),
        ("RoutineAdditions.add", "Add"),
        ("RoutineAdditions.addLabel", "Add \("X") to “\("Y")”"),
        ("RoutineAdditions.added", "Added \("X") to “\("Y")”"),
        ("Workout.nothingLogged", "No sets logged yet. This workout won't be saved."),
        ("RoutineAdditions.addedShort", "Added"),
        ("SetTable.previousEstimate", "Previous estimated 1RM \("X")"),
        ("SetTable.higherEstimate", "Higher than last time"),
    ]

    static let workoutErrors: [WorkoutError] = [
        .invalidWeight, .invalidReps, .exerciseNotFound, .setNotFound, .workoutAlreadyInProgress,
        .noActiveWorkout, .noCurrentExercise, .noSetToUndo, .noPreviousSet, .noRestTimer, .workoutNotFound,
        .invalidRestSeconds, .workoutEnded,
    ]

    @Test(arguments: resources)
    func 日本語の翻訳が存在する(name: String, resource: LocalizedStringResource) {
        #expect(render(resource, language: "ja") != render(resource, language: "en"), "\(name) に日本語訳がありません")
    }

    @Test(arguments: workoutErrors)
    func Domainのエラーすべてに日本語の文言がある(error: WorkoutError) {
        let resource = error.localizedStringResource
        #expect(render(resource, language: "ja") != render(resource, language: "en"), "\(error) に日本語訳がありません")
    }

    @Test(arguments: MuscleGroup.allCases)
    func 部位名すべてに日本語訳がある(group: MuscleGroup) {
        #expect(render(group.displayName, language: "ja") != render(group.displayName, language: "en"))
    }

    @Test(arguments: Muscle.allCases)
    func 細かい部位名すべてに日本語訳がある(muscle: Muscle) {
        #expect(render(muscle.displayName, language: "ja") != render(muscle.displayName, language: "en"))
    }

    @Test(arguments: Equipment.allCases)
    func 器具名すべてに日本語訳がある(equipment: Equipment) {
        #expect(render(equipment.displayName, language: "ja") != render(equipment.displayName, language: "en"))
    }

    @Test(arguments: TrackingType.allCases)
    func 記録方式の名前すべてに日本語訳がある(trackingType: TrackingType) {
        #expect(render(trackingType.displayName, language: "ja") != render(trackingType.displayName, language: "en"))
    }

    /// 英語だけに単複の定義があると、Text は日本語の訳より英語の定義を優先し「9 sets」と出す。
    @Test func 英語に単複の定義がある文言は日本語にも定義がある() throws {
        func pluralKeys(_ language: String) throws -> Set<String> {
            let url = try #require(Bundle.main.url(
                forResource: "Localizable", withExtension: "stringsdict", subdirectory: nil, localization: language
            ))
            let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
            return Set(try #require(plist as? [String: Any]).keys)
        }

        #expect(try pluralKeys("en") == pluralKeys("ja"))
    }
}

/// 重量の無いセットは自重なので、どの文言にも「0 kg」を出さない（Issue #111）。
struct BodyweightMessagesTests {
    private static let date = Date(timeIntervalSince1970: 1_000_000)

    private func bodyweightLogged() throws -> (Workout, LoggedSet) {
        try Workout.start(name: "W", at: Self.date).loggingSet(
            SetInput(weightKg: nil, reps: 12, source: .manual), for: .pushUp, languageCode: "ja", at: Self.date
        )
    }

    @Test func 自重のセットの記録と取り消しの応答は回数だけを伝える() throws {
        let (_, logged) = try bodyweightLogged()

        #expect(render(SetMessages.logged(logged), language: "ja") == "腕立て伏せ 12回を記録しました。")
        #expect(render(SetMessages.logged(logged), language: "en") == "Logged 腕立て伏せ: 12 reps.")
        #expect(render(SetMessages.undone(logged), language: "ja") == "腕立て伏せ 12回を取り消しました。")
        #expect(render(SetMessages.summary(logged.set), language: "ja") == "12 回")
        #expect(render(SetMessages.planned(logged.set), language: "ja") == "自重 × 12回")
    }

    @Test func 前回が自重なら前回の文言も回数だけ() {
        #expect(render(SetMessages.previous(weightKg: nil, reps: 10), language: "ja") == "前回 10回")
        #expect(render(SetMessages.previous(weightKg: nil, reps: 10), language: "en") == "Last time: 10 reps")
        #expect(render(SetMessages.previous(weightKg: 10, reps: 10), language: "ja") == "前回 10kg × 10回")
    }

    @Test func 次のセットと前回の案内も自重なら回数だけ() throws {
        var (workout, logged) = try bodyweightLogged()
        workout = try workout.applying(.addSet(workoutExerciseID: logged.workoutExerciseID), at: Self.date)

        let next = render(RestMessages.next(workout.nextSet), language: "ja")
        let record = try #require(PreviousRecord(workout: workout, exerciseID: Exercise.pushUp.id))
        let previous = render(RestMessages.previous(record, exerciseName: "腕立て伏せ"), language: "en")

        #expect(next == "次は腕立て伏せ 12回")
        #expect(!previous.contains("kg"))
        #expect(!previous.contains("0 ×"))
    }
}

struct MessagesTests {
    @Test func 記録の応答が日本語と英語で組み立てられる() throws {
        let logged = try #require(Workout.fixture(plan: [(.benchPress, [(72.5, 4)])]).lastCompletedSet)

        #expect(render(SetMessages.logged(logged), language: "ja") == "ベンチプレス 72.5kg × 4回を記録しました。")
        #expect(render(SetMessages.logged(logged), language: "en") == "Logged ベンチプレス: 72.5 kg × 4 reps.")
    }

    @Test func 一覧の要約はセット数だけで所要時間を含まない() {
        let finished = Workout.fixture(plan: [(.benchPress, [(75, 4), (75, 4)])], finished: true)

        #expect(render(WorkoutFormat.summary(finished), language: "ja") == "2 セット")
        #expect(render(WorkoutFormat.summary(finished), language: "en") == "2 sets")
    }

    @Test func 一覧の行には記録した種目を先頭の2つと残りの数で出す() throws {
        let three = Workout.fixture(plan: [(.benchPress, [(75, 4)]), (.squat, [(100, 5)]), (.deadlift, [(140, 3)])], finished: true)
        let two = Workout.fixture(plan: [(.benchPress, [(75, 4)]), (.squat, [(100, 5)])], finished: true)
        let one = Workout.fixture(plan: [(.benchPress, [(75, 4)])], finished: true)

        #expect(render(try #require(WorkoutFormat.exerciseNames(three)), language: "ja") == "ベンチプレス、スクワット ほか1種目")
        #expect(render(try #require(WorkoutFormat.exerciseNames(three)), language: "en") == "ベンチプレス, スクワット +1 more")
        #expect(render(try #require(WorkoutFormat.exerciseNames(two)), language: "ja") == "ベンチプレス、スクワット")
        #expect(render(try #require(WorkoutFormat.exerciseNames(one)), language: "ja") == "ベンチプレス")
        #expect(WorkoutFormat.exerciseNames(Workout.start(name: "W", at: .now)) == nil)
    }

    @Test func 終了の応答はセット数を伝え中止なら履歴に残らないことを伝える() throws {
        let finished = Workout.fixture(plan: [(.benchPress, [(75, 4), (75, 4)])], finished: true)
        let cancelled = try Workout.start(name: "W", at: .now).finished(at: .now)

        #expect(render(SetMessages.workoutFinished(finished), language: "ja") == "トレーニングを終了しました。合計 2 セットです。")
        #expect(render(SetMessages.workoutFinished(cancelled), language: "ja") == "セットが無かったため、記録せずに終了しました。")
    }

    @Test func 整数の重量は小数点を付けない() {
        #expect(SetMessages.weightText(75) == "75")
        #expect(SetMessages.weightText(1000) == "1000")
    }

    @Test func 想定外のエラーは内部の文言を出さない() {
        struct InternalError: Error {}

        #expect(ErrorMessages.message(for: InternalError()).key == ErrorMessages.unexpected.key)
    }
}

struct RoutineTranslationTests {
    @Test(arguments: [RoutineError.emptyName, .nameTooLong, .invalidSetCount, .invalidTargetReps, .invalidRestSeconds, .routineNotFound])
    func ルーティンのエラーすべてに日本語の文言がある(error: RoutineError) {
        let resource = error.localizedStringResource
        #expect(render(resource, language: "ja") != render(resource, language: "en"), "\(error) に日本語訳がありません")
    }

    @Test(arguments: SplitTemplate.all.map(\.id))
    func ひな形の名前と日の名前に日本語訳がある(templateID: String) throws {
        let template = try #require(SplitTemplate.all.first { $0.id == templateID })
        #expect(render(template.name, language: "ja") != render(template.name, language: "en"))
        #expect(render(template.recommendation, language: "ja") != render(template.recommendation, language: "en"))
        for day in template.days {
            #expect(render(day.name, language: "ja") != render(day.name, language: "en"))
        }
    }
}
