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
        ("Routine.copyLabel", "Copy"),
        ("Routine.duplicate", "Duplicate"),
        ("Workout.keepGoing", "Keep Going"),
        ("Workout.remainingSets", "\(3) planned sets aren't done yet and won't be saved."),
        ("Workout.nothingLogged", "No sets logged yet. This workout won't be saved."),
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
