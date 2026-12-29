//
//  PreviewStyleTests.swift
//  TapCap
//
//  Created on 12/29/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// What the Style Editor compares changes with once a preview has run, and what it locks during a take.
@MainActor
struct PreviewStyleTests {

    /// Previewing isn't deciding on a style, so however many previews run, what's been changed stays marked.
    @Test func changesStayMarkedThroughEveryPreview() {
        let editor = StyleEditorViewModel()
        let before = editor.style

        editor.previewBegan()
        #expect(!editor.differences.isDifferent)
        #expect(!editor.isComparedWithTake)

        editor.setColor(hex: "#123456")
        #expect(editor.differences.colorDiffers)

        editor.previewBegan()
        editor.style.touchSize += 10
        #expect(editor.differences.colorDiffers)
        #expect(editor.differences.sizeDiffers)

        editor.resetStyle()
        #expect(editor.style == before)
    }

    /// A preview deselects the take, but it's still the one that's compared with.
    @Test func thePreviewedTakesStyleIsStillCompared() {
        let editor = StyleEditorViewModel()
        let take = editor.style
        editor.takeStyle = {
            return take
        }

        editor.setColor(hex: "#123456")
        editor.previewBegan()
        editor.takeStyle = {
            return nil
        }

        #expect(editor.isComparedWithTake)
        #expect(editor.differences.colorDiffers)

        editor.resetStyle()
        #expect(editor.style == take)
    }

    /// Selecting a take, or recording one, which selects it, makes that take the comparison.
    @Test func selectingATakeEndsTheComparison() {
        let editor = StyleEditorViewModel()
        editor.previewBegan()
        editor.setColor(hex: "#123456")
        editor.forgetHeldStyle()
        #expect(!editor.differences.isDifferent)
    }

    /// Flows in a project share its style, so picking another keeps the comparison. Another project's doesn't.
    @Test func onlyAnotherProjectForgetsThePreview() throws {
        let project = try TestProject()
        let login = try project.addFlow(path: "login.yaml")
        let checkout = try project.addFlow(path: "checkout.yaml")
        let other = try TestProject()
        try other.addFlow(path: "login.yaml")
        let app = AppViewModel()
        try self.open(project: project, app: app)

        app.document.open(flow: login)
        app.styleEditor.previewBegan()
        app.styleEditor.setColor(hex: "#123456")
        app.document.open(flow: checkout)
        #expect(app.styleEditor.differences.colorDiffers)

        try self.open(project: other, app: app)
        #expect(app.styleEditor.heldStyle == nil)
    }

    private func open(project: TestProject, app: AppViewModel) throws {
        app.document.newProject(url: project.url)
        try #require(app.document.projectSettings).save()
    }
}
