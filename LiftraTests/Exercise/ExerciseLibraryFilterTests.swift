import Testing
@testable import Liftra

struct ExerciseLibraryFilterTests {
    private func section(_ group: MuscleGroup) -> ExerciseSection {
        ExerciseSection(group: group, exercises: [])
    }

    @Test func 体幹を含む上半身の部位と下半身の部位に分ける() {
        let upper = MuscleGroup.allCases.filter { $0.bodyRegion == .upper }
        let lower = MuscleGroup.allCases.filter { $0.bodyRegion == .lower }

        #expect(upper == [.chest, .back, .shoulders, .biceps, .triceps, .forearms, .core])
        #expect(lower == [.quadriceps, .hamstrings, .glutes, .adductors, .calves])
        #expect(MuscleGroup.fullBody.bodyRegion == nil)
        #expect(MuscleGroup.other.bodyRegion == nil)
    }

    @Test func 上半身を選ぶと上半身の部位だけが残る() {
        let sections = [section(.chest), section(.core), section(.quadriceps), section(.other)]

        let kept = sections.filter(ExerciseLibraryFilter.region(.upper).includes)

        #expect(kept.map(\.group) == [.chest, .core])
    }

    @Test func 上半身と下半身が混ざるときは部位の前に両方を出す() {
        let sections = [section(.chest), section(.quadriceps)]

        let options = ExerciseLibraryFilter.options(for: sections)

        #expect(options == [.region(.upper), .region(.lower), .group(.chest), .group(.quadriceps)])
    }

    @Test func すべてと同じになる上半身や空になる下半身は出さない() {
        let sections = [section(.chest), section(.back)]

        let options = ExerciseLibraryFilter.options(for: sections)

        #expect(options == [.group(.chest), .group(.back)])
    }

    @Test func どちらでもない部位が混ざると上半身だけの一覧でも上半身を出す() {
        let sections = [section(.chest), section(.other)]

        let options = ExerciseLibraryFilter.options(for: sections)

        #expect(options == [.region(.upper), .group(.chest), .group(.other)])
    }

    @Test func 下半身と全身なら全身は上半身にも下半身にも入れず下半身を出す() {
        let options = ExerciseLibraryFilter.options(forGroups: [.quadriceps, .fullBody])

        #expect(options == [.region(.lower), .group(.quadriceps), .group(.fullBody)])
        #expect(!ExerciseLibraryFilter.region(.upper).includes(.fullBody))
        #expect(!ExerciseLibraryFilter.region(.lower).includes(.fullBody))
    }

    @Test func 部位が無ければチップも無い() {
        #expect(ExerciseLibraryFilter.options(forGroups: []).isEmpty)
    }

    @Test func 部位は渡した順のまま並べる() {
        let options = ExerciseLibraryFilter.options(forGroups: [.calves, .back])

        #expect(options == [.region(.upper), .region(.lower), .group(.calves), .group(.back)])
    }
}
