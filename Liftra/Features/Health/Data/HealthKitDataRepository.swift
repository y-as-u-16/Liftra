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
        guard try await !hasSaved(workout) else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: interval.start)
        do {
            try await builder.addMetadata([HKMetadataKeyExternalUUID: workout.id.uuidString])
            try await builder.endCollection(at: interval.end)
            guard try await builder.finishWorkout() != nil else { throw HealthExportError.notSaved }
        } catch {
            builder.discardWorkout()
            throw error
        }
    }

    private func hasSaved(_ workout: Workout) async throws -> Bool {
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeyExternalUUID,
            allowedValues: [workout.id.uuidString]
        )
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [],
            limit: 1
        )
        return try await !descriptor.result(for: store).isEmpty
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
