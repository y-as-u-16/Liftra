import Foundation
import HealthKit

final class HealthKitDataRepository: HealthDataRepository {
    private let store = HKHealthStore()

    private static let workoutType = HKObjectType.workoutType()
    private static let shareTypes: Set<HKSampleType> = [workoutType]
    private static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.bodyMass),
        HKQuantityType(.bodyFatPercentage),
    ]

    func accessStatus() async -> HealthAccessStatus {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        let status = try? await store.statusForAuthorizationRequest(toShare: Self.shareTypes, read: Self.readTypes)
        return status == .unnecessary ? .requested : .notRequested
    }

    func requestAccess() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try await store.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes)
    }

    func canSaveWorkouts() -> Bool {
        HKHealthStore.isHealthDataAvailable() && store.authorizationStatus(for: Self.workoutType) == .sharingAuthorized
    }

    func latestBodyComposition() async throws -> BodyComposition {
        async let weight = latest(.bodyMass, unit: .gramUnit(with: .kilo))
        async let bodyFat = latest(.bodyFatPercentage, unit: .percent())
        return BodyComposition(weightKg: try await weight, bodyFatRatio: try await bodyFat)
    }

    func saveWorkout(_ workout: Workout) async throws {
        guard let interval = workout.healthExportInterval else { return }
        let pauses = workout.healthExportPauses
        let activeDuration = interval.duration - pauses.reduce(0) { $0 + $1.duration }
        let saved = try await savedWorkouts(for: workout)
        let current = saved.first { $0.covers(interval, activeDuration: activeDuration) }
        if current == nil {
            try await save(workout, interval: interval, pauses: pauses)
        }
        // 書けたあとに古い方を消す。先に消すと、書き込みに失敗したときに1件も残らない。
        let outdated = saved.filter { $0.uuid != current?.uuid }
        if !outdated.isEmpty {
            try await store.delete(outdated)
        }
    }

    private func save(_ workout: Workout, interval: DateInterval, pauses: [DateInterval]) async throws {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: interval.start)
        do {
            try await builder.addMetadata([HKMetadataKeyExternalUUID: workout.id.uuidString])
            if !pauses.isEmpty {
                try await builder.addWorkoutEvents(pauses.flatMap { pause in
                    [
                        HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: pause.start, duration: 0), metadata: nil),
                        HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: pause.end, duration: 0), metadata: nil),
                    ]
                })
            }
            try await builder.endCollection(at: interval.end)
            guard try await builder.finishWorkout() != nil else { throw HealthExportError.notSaved }
        } catch {
            builder.discardWorkout()
            throw error
        }
    }

    private func savedWorkouts(for workout: Workout) async throws -> [HKWorkout] {
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeyExternalUUID,
            allowedValues: [workout.id.uuidString]
        )
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: []
        )
        return try await descriptor.result(for: store)
    }

    private func latest(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async throws -> BodyMeasurement? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        guard let sample = try await descriptor.result(for: store).first else { return nil }
        return BodyMeasurement(value: sample.quantity.doubleValue(for: unit), measuredAt: sample.endDate)
    }
}

private extension HKWorkout {
    /// 書き出した時刻がヘルスケア側で丸められても、同じ内容とみなす幅。
    static let timeTolerance: TimeInterval = 1

    func covers(_ interval: DateInterval, activeDuration: TimeInterval) -> Bool {
        abs(startDate.timeIntervalSince(interval.start)) < Self.timeTolerance
            && abs(endDate.timeIntervalSince(interval.end)) < Self.timeTolerance
            && abs(duration - activeDuration) < Self.timeTolerance
    }
}

enum HealthExportError: Error {
    /// finishWorkout が保存せずに nil を返した。
    case notSaved
}

/// ヘルスケアを使わない構成（デモ・テスト・プレビュー）。許可の画面を出さない。
struct UnavailableHealthDataRepository: HealthDataRepository {
    func accessStatus() async -> HealthAccessStatus { .unavailable }
    func requestAccess() async throws {}
    func canSaveWorkouts() -> Bool { false }
    func latestBodyComposition() async throws -> BodyComposition { .empty }
    func saveWorkout(_ workout: Workout) async throws {}
}
