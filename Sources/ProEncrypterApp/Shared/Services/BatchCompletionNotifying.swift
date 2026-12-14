/// Tells the user a run has finished. Each app supplies its own (sound and notification on the
/// Mac); tests pass a recorder so they stay silent.
@MainActor
protocol BatchCompletionNotifying {
    func batchDidFinish(_ summary: BatchSummary)
}
