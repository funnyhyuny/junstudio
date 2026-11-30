import Testing
@testable import JunStudioCore

@Suite struct InstallPlanTests {
    let target = InstallPlan.target

    @Test func installedCopyNeedsNoMove() {
        #expect(!InstallPlan.needsMove(running: target))
        #expect(InstallPlan.needsMove(running: "/Users/a/Downloads/JunStudio.app"))
        #expect(InstallPlan.needsMove(running: "/private/var/folders/x/T/AppTranslocation/ABC/d/JunStudio.app"))
    }

    @Test func trashesOlderAndSameBuildCopiesElsewhere() {
        let others: [InstallPlan.Copy] = [
            .init(path: "/Users/a/Downloads/JunStudio.app", build: 4),
            .init(path: "/Users/a/Desktop/JunStudio 2.app", build: 7),
            .init(path: "/Users/a/Downloads/new/JunStudio.app", build: 9),
        ]
        #expect(InstallPlan.duplicates(running: target, build: 7, others: others)
                == ["/Users/a/Downloads/JunStudio.app", "/Users/a/Desktop/JunStudio 2.app"])
    }

    @Test func neverTrashesItselfTranslocatedOrDevBuilds() {
        let others: [InstallPlan.Copy] = [
            .init(path: target, build: 7),
            .init(path: "/private/var/folders/x/T/AppTranslocation/ABC/d/JunStudio.app", build: 3),
            .init(path: "/Users/a/proj/build/Build/Products/Debug/JunStudio.app", build: 1),
            .init(path: "/Users/a/Library/Developer/Xcode/DerivedData/J/Build/Products/Release/JunStudio.app", build: 1),
        ]
        #expect(InstallPlan.duplicates(running: target, build: 7, others: others).isEmpty)
    }

    @Test func moveReplacesOnlyOlderOrSameInstalledCopy() {
        #expect(InstallPlan.moveAction(runningBuild: 7, installedBuild: nil) == .install)
        #expect(InstallPlan.moveAction(runningBuild: 7, installedBuild: 5) == .replace)
        #expect(InstallPlan.moveAction(runningBuild: 7, installedBuild: 7) == .replace)
        #expect(InstallPlan.moveAction(runningBuild: 7, installedBuild: 9) == .openInstalled)
    }
}
