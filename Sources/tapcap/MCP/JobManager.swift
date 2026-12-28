//
//  JobManager.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Foundation

/// Runs one job at a time: two takes at once would compete for the Mac, and usually for the same device.
actor JobManager {

    /// The job that's running or, until the next one starts, the last one to end.
    private var job: Job?

    /// The folders of the takes recorded since the server started: the only ones an agent can move to the Trash. Paths,
    /// because two URLs of the same folder differ if only one ends in a slash.
    private var recordedTakes: Set<String> = []

    /// Checked before a tool changes or stops anything for a job it's about to start.
    func checkFree() throws {
        if let job = self.job, job.result == nil {
            throw JobError.busy(job.title)
        }
    }

    /// Starts a job and returns it, still running.
    func start(title: String, stop: (@Sendable () -> Void)? = nil, interrupt: (@Sendable () -> Void)? = nil,
               work: @escaping @Sendable (Job) async throws -> String) throws -> Job {
        try self.checkFree()
        let job = Job(title: title, stop: stop, interrupt: interrupt)
        self.job = job

        Task.detached {
            do {
                job.end(result: .success(try await work(job)))
            } catch {
                job.end(result: .failure(error))
            }
        }

        return job
    }

    /// The job that's running, or the last one to end.
    func latest() throws -> Job {
        guard let job = self.job else {
            throw JobError.nothingRunning
        }

        return job
    }

    /// Stops the take that's running, and returns it.
    func stop() throws -> Job {
        guard let job = self.job, job.result == nil else {
            throw JobError.nothingRunning
        }

        guard let stop = job.stop else {
            throw JobError.cannotStop(job.title)
        }

        stop()
        return job
    }

    /// The person clicked Stop in the app.
    func interrupt() {
        if let job = self.job, job.result == nil {
            job.interrupt?()
        }
    }

    func recorded(take folder: URL) {
        self.recordedTakes.insert(folder.standardizedFileURL.path)
    }

    /// Throws unless all of these takes were recorded since the server started.
    func checkRecorded(takes folders: [URL]) throws {
        for folder in folders where !self.recordedTakes.contains(folder.standardizedFileURL.path) {
            throw JobError.notRecordedHere(folder)
        }
    }

    /// Stops a take that's running and waits for whatever is running to end, before the server exits.
    func finish() async {
        guard let job = self.job else {
            return
        }

        job.stop?()

        while job.result == nil {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
}
