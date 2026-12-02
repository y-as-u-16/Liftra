enum ExerciseError: Error, Equatable, Sendable {
    case emptyName
    case nameTooLong
    case duplicate(existingName: String)
}
